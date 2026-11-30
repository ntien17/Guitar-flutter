import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/features/auth/domain/auth_links.dart';
import 'package:guitar_learning/features/auth/domain/auth_guard.dart';
import 'package:guitar_learning/features/auth/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/fake_auth_service.dart';

void main() {
  test(
      'Web redirect URL removes query, tokens and fragment without empty delimiters',
      () {
    expect(
        authWebBase(Uri.parse('http://localhost:7357/?code=private#/login'))
            .toString(),
        'http://localhost:7357/');
  });
  late FakeAuthService service;
  late MemoryRecoveryStore store;
  late AuthController controller;
  Future<void> start({Uri? initial}) async {
    controller = AuthController(service,
        store: store,
        initialUri: initial,
        redirectUrl: 'http://localhost:7357/');
    addTearDown(controller.dispose);
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() {
    service = FakeAuthService();
    store = MemoryRecoveryStore();
    addTearDown(service.dispose);
  });

  test(
      'Login success prepares only the signed-in own profile; logout clears session',
      () async {
    await start();
    expect(await controller.login('test@example.invalid', 'password'), isTrue);
    expect(controller.state.status, AuthStatus.signedIn);
    expect(service.profiles, 1);
    expect(await controller.logout(), isTrue);
    expect(controller.state.status, AuthStatus.signedOut);
    expect(store.userId, isNull);
  });
  test('Login failure is safe and does not create a session/profile', () async {
    await start();
    service.failure =
        const AuthException('sensitive-token', code: 'invalid_credentials');
    expect(await controller.login('test@example.invalid', 'bad'), isFalse);
    expect(controller.state.status, AuthStatus.signedOut);
    expect(controller.state.error, 'Email hoặc mật khẩu không đúng.');
    expect(service.profiles, 0);
    expect(controller.state.error, isNot(contains('sensitive-token')));
  });
  test('Register with confirmation does not fabricate a session', () async {
    await start();
    expect(
        await controller.register('test@example.invalid', 'password'), isTrue);
    expect(controller.state.status, AuthStatus.signedOut);
    expect(controller.state.message, contains('kiểm tra hộp thư'));
    expect(service.profiles, 0);
    await controller.resend('test@example.invalid');
    expect(service.resends, 1);
  });
  test(
      'Register with immediate session and missing-profile error preserves auth',
      () async {
    service.confirmation = false;
    service.profileFailure =
        const PostgrestException(message: 'raw-rls-secret', code: '42501');
    await start();
    expect(
        await controller.register('test@example.invalid', 'password'), isTrue);
    expect(controller.state.status, AuthStatus.signedIn);
    expect(controller.state.profileProblem, isTrue);
    expect(controller.state.error, isNull);
    service.emit(AuthChangeEvent.tokenRefreshed, testSession());
    expect(controller.state.profileProblem, isTrue);
    service.profileFailure = null;
    await controller.ensureProfile();
    expect(controller.state.profileProblem, isFalse);
  });
  test('Recovery request is neutral and does not enter recovery mode',
      () async {
    await start();
    await controller.recover('test@example.invalid');
    expect(service.recoveries, 1);
    expect(controller.state.status, AuthStatus.signedOut);
    expect(controller.state.message, contains('Nếu email'));
  });
  test(
      'PKCE recovery comes from SDK result, persists across reload, updates then signs out',
      () async {
    service.recoveryExchange = true;
    await start(initial: Uri.parse('http://localhost:7357/?code=test-code'));
    expect(controller.state.status, AuthStatus.recovery);
    expect(store.userId, service.session!.user.id);
    final reloaded = AuthController(service,
        store: store, redirectUrl: 'http://localhost:7357/');
    addTearDown(reloaded.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(reloaded.state.status, AuthStatus.recovery);
    expect(await reloaded.setPassword('new-password'), isTrue);
    expect(service.passwordUpdates, 1);
    expect(reloaded.state.status, AuthStatus.signedOut);
    expect(store.userId, isNull);
  });
  test('Ordinary signed-in user cannot use password-recovery action', () async {
    service.session = testSession();
    await start();
    expect(await controller.setPassword('new-password'), isFalse);
    expect(service.passwordUpdates, 0);
  });
  test('Existing session restores and expired session refreshes', () async {
    service.session = testSession(seconds: -60);
    await start();
    expect(controller.state.status, AuthStatus.signedIn);
    expect(service.currentSession!.isExpired, isFalse);
  });
  test('Revoked/expired session cannot access protected content', () async {
    service.session = testSession();
    await start();
    service.emit(AuthChangeEvent.signedOut, null);
    expect(controller.state.status, AuthStatus.signedOut);
    expect(authRedirect(controller.state, '/favorites', null),
        '/login?next=%2Ffavorites');
  });
  test('Refresh token event does not change recovery mode', () async {
    service.session = testSession();
    store.userId = service.session!.user.id;
    await start();
    service.emit(AuthChangeEvent.tokenRefreshed, testSession());
    expect(controller.state.status, AuthStatus.recovery);
  });
  test('Callback failure/expired code is sanitized', () async {
    service.failure = const AuthException('raw-code-and-token');
    await start(initial: Uri.parse('http://localhost:7357/?code=expired'));
    expect(controller.state.status, AuthStatus.callbackError);
    expect(controller.state.error, isNot(contains('raw-code-and-token')));
  });
  test('Wrong-origin callback and server error are not exchanged', () async {
    await start(initial: Uri.parse('https://evil.invalid/?code=bad'));
    expect(service.exchanges, 0);
    expect(controller.state.status, AuthStatus.callbackError);
    await controller.handleCallback(Uri.parse(
        'http://localhost:7357/?error=access_denied&error_description=secret'));
    expect(service.exchanges, 0);
    expect(controller.state.error, isNot(contains('secret')));
  });
  test(
      'Callback replay ignored and URL recovery hint cannot elevate normal flow',
      () async {
    await start(
        initial: Uri.parse('http://localhost:7357/?code=valid&type=recovery'));
    expect(controller.state.status, AuthStatus.signedIn);
    await controller
        .handleCallback(Uri.parse('http://localhost:7357/?code=valid'));
    expect(service.exchanges, 1);
  });
  test('Safe destinations reject external, encoded, nested and auth redirects',
      () {
    for (final value in [
      'https://evil.invalid',
      '//evil.invalid',
      '/%2F%2Fevil.invalid',
      '/login?next=/favorites',
      '/favorites?next=https://evil.invalid',
      '/auth/callback',
      '/reset-password',
      '/unknown'
    ]) {
      expect(safeAuthDestination(value), '/profile');
    }
    expect(safeAuthDestination('/favorites'), '/favorites');
  });
  test(
      'Callback parser rejects implicit tokens, empty/error links and handles hash route',
      () {
    expect(AuthCallbackData.parse(Uri.parse('http://localhost/?code='))!.error,
        isTrue);
    expect(
        AuthCallbackData.parse(
                Uri.parse('http://localhost/#access_token=secret'))!
            .error,
        isTrue);
    expect(
        AuthCallbackData.parse(
                Uri.parse('http://localhost/#/auth/callback?code=ok'))!
            .code,
        'ok');
    expect(AuthCallbackData.parse(Uri.parse('http://localhost/#/explore')),
        isNull);
  });
  test(
      'Guard has no loops, leaves public content open and forces recovery screen',
      () {
    const guest = AuthViewState(status: AuthStatus.signedOut);
    const signedIn = AuthViewState(status: AuthStatus.signedIn);
    const recovery = AuthViewState(status: AuthStatus.recovery);
    for (final path in [
      '/',
      '/explore',
      '/lessons',
      '/chords',
      '/songs',
      '/tuner',
      '/metronome',
      '/profile',
      '/login'
    ]) {
      expect(authRedirect(guest, path, null), isNull);
    }
    expect(authRedirect(signedIn, '/login', '/favorites'), '/favorites');
    expect(authRedirect(signedIn, '/favorites', null), isNull);
    expect(authRedirect(recovery, '/', null), '/reset-password');
    expect(authRedirect(recovery, '/reset-password', null), isNull);
  });
  test('Unknown auth errors never expose raw text', () {
    expect(authErrorMessage(StateError('token=private')),
        isNot(contains('private')));
    expect(
        authErrorMessage(
            const AuthException('secret', code: 'email_not_confirmed')),
        contains('xác nhận email'));
  });

  test(
      'Actual expiry without an SDK signedOut event closes the local auth gate',
      () async {
    await start();
    service.emit(AuthChangeEvent.signedIn, testSession(seconds: 1));
    expect(controller.state.signedIn, isTrue);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(controller.state.signedIn, isFalse);
    expect(controller.state.error, contains('hết hạn'));
  });

  test('Expired refresh failure is signed out and sanitized', () async {
    service.session = testSession(seconds: -60);
    service.failure = const AuthException('private-refresh-token');
    await start();
    expect(controller.state.status, AuthStatus.signedOut);
    expect(controller.state.error, isNot(contains('private-refresh-token')));
  });
}

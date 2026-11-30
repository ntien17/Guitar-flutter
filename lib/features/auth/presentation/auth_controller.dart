import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/supabase_bootstrap.dart';
import '../data/auth_browser.dart';
import '../data/recovery_store.dart';
import '../domain/auth_links.dart';
import '../services/auth_service.dart';
import '../../profile/services/profile_service.dart';
import '../../reminders/services/reminder_coordinator.dart';

enum AuthStatus {
  unavailable,
  loading,
  signedOut,
  signedIn,
  recovery,
  callbackError
}

class AuthViewState {
  const AuthViewState(
      {required this.status,
      this.userId,
      this.email,
      this.busy = false,
      this.error,
      this.message,
      this.profileProblem = false});
  final AuthStatus status;
  final String? userId;
  final String? email;
  final bool busy;
  final String? error;
  final String? message;
  final bool profileProblem;
  bool get signedIn =>
      status == AuthStatus.signedIn || status == AuthStatus.recovery;
  AuthViewState feedback(
          {bool busy = false,
          String? error,
          String? message,
          bool? profileProblem}) =>
      AuthViewState(
          status: status,
          userId: userId,
          email: email,
          busy: busy,
          error: error,
          message: message,
          profileProblem: profileProblem ?? this.profileProblem);
}

final authEntryProvider = Provider<Uri?>((ref) => null);
final recoveryStoreProvider =
    Provider<RecoveryStore>((ref) => PreferencesRecoveryStore());
final authNativeLinksProvider = Provider<Stream<Uri>>(
    (ref) => kIsWeb ? const Stream.empty() : AppLinks().uriLinkStream);
final authRedirectProvider = Provider<String>((ref) {
  const configured = String.fromEnvironment('AUTH_REDIRECT_URL');
  if (configured.isNotEmpty) return configured;
  return kIsWeb
      ? authWebBase(Uri.base).toString()
      : 'guitarlearning://auth/callback';
});
final authServiceProvider = Provider<AuthService?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? null
      : SupabaseAuthService(client,
          profiles: ref.watch(profileServiceProvider),
          redirectUrl: ref.watch(authRedirectProvider));
});
final authControllerProvider =
    StateNotifierProvider<AuthController, AuthViewState>((ref) {
  final controller = AuthController(ref.watch(authServiceProvider),
      store: ref.watch(recoveryStoreProvider),
      initialUri: ref.watch(authEntryProvider),
      beforeSignOut: () =>
          ref.read(reminderCoordinatorProvider).switchUser(null, force: true),
      onProfileReady: (id) => ref.invalidate(ownProfileProvider(id)),
      redirectUrl: ref.watch(authRedirectProvider));
  if (!kIsWeb && ref.read(authServiceProvider) != null) {
    final subscription = ref.watch(authNativeLinksProvider).listen(
        (uri) => unawaited(controller.handleCallback(uri)),
        onError: (_) => controller.linkError());
    ref.onDispose(() => unawaited(subscription.cancel()));
  }
  return controller;
});

class AuthController extends StateNotifier<AuthViewState> {
  AuthController(this.service,
      {required this.store,
      this.initialUri,
      required this.redirectUrl,
      this.onProfileReady,
      this.beforeSignOut})
      : super(AuthViewState(
            status: service == null
                ? AuthStatus.unavailable
                : AuthStatus.loading)) {
    if (service == null) return;
    _subscription = service!.changes.listen(_onEvent, onError: (Object error) {
      if (!mounted || _initializing) return;
      _readSession(service!.currentSession, error: authErrorMessage(error));
    });
    unawaited(_initialize());
  }
  final AuthService? service;
  final RecoveryStore store;
  final Uri? initialUri;
  final String redirectUrl;
  final Future<void> Function()? beforeSignOut;
  final void Function(String userId)? onProfileReady;
  StreamSubscription<AuthState>? _subscription;
  Timer? _expiry;
  bool _initializing = true;
  bool _handlingCallback = false;
  bool _operationInFlight = false;
  String? _lastCode;
  String? _recoveryUser;

  Future<void> _initialize() async {
    try {
      _recoveryUser = await store.read();
      if (!mounted) return;
      if (initialUri != null && AuthCallbackData.parse(initialUri!) != null) {
        await handleCallback(initialUri!);
      } else {
        var session = service!.currentSession;
        if (session != null && session.isExpired) {
          session = await service!.refresh();
        }
        if (!mounted) return;
        _readSession(session);
        if (state.signedIn) await ensureProfile();
      }
    } catch (error) {
      if (mounted) {
        state = AuthViewState(
            status: AuthStatus.signedOut, error: authErrorMessage(error));
      }
    } finally {
      _initializing = false;
    }
  }

  void _onEvent(AuthState event) {
    if (!mounted || _initializing || _handlingCallback || _operationInFlight) {
      return;
    }
    if (event.event == AuthChangeEvent.passwordRecovery &&
        event.session != null) {
      _recoveryUser = event.session!.user.id;
      unawaited(store.write(_recoveryUser).catchError((_) {
        linkError();
      }));
    }
    final ended = event.event == AuthChangeEvent.signedOut && state.signedIn;
    _readSession(event.session,
        error: ended
            ? 'Phiên đăng nhập đã kết thúc. Vui lòng đăng nhập lại.'
            : null);
  }

  void _readSession(Session? session, {String? error}) {
    if (!mounted) return;
    _expiry?.cancel();
    if (session == null || _expired(session)) {
      state = AuthViewState(
          status: AuthStatus.signedOut, error: error, busy: _operationInFlight);
      return;
    }
    state = AuthViewState(
        status: _recoveryUser == session.user.id
            ? AuthStatus.recovery
            : AuthStatus.signedIn,
        userId: session.user.id,
        email: session.user.email,
        error: error,
        busy: _operationInFlight,
        profileProblem:
            state.userId == session.user.id && state.profileProblem);
    final expiresAt = session.expiresAt;
    if (expiresAt != null) {
      final remaining = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000)
          .difference(DateTime.now());
      _expiry = Timer(remaining, () {
        if (mounted) {
          _readSession(service!.currentSession,
              error: 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.');
        }
      });
    }
  }

  Future<bool> _run(Future<void> Function() operation,
      {String? message}) async {
    if (service == null || _operationInFlight) return false;
    _operationInFlight = true;
    state = state.feedback(busy: true);
    try {
      await operation();
      if (!mounted) return false;
      state = state.feedback(message: message ?? state.message);
      return true;
    } catch (error) {
      if (mounted) state = state.feedback(error: authErrorMessage(error));
      return false;
    } finally {
      _operationInFlight = false;
    }
  }

  Future<bool> login(String email, String password) => _run(() async {
        final session = await service!.signIn(email, password);
        await store.write(null);
        _recoveryUser = null;
        _readSession(session);
        await ensureProfile();
      });

  Future<bool> register(String email, String password) => _run(() async {
        final confirmation = await service!.signUp(email, password);
        if (confirmation) {
          state = state.feedback(
              message:
                  'Nếu địa chỉ email hợp lệ, hãy kiểm tra hộp thư để xác nhận tài khoản.');
        } else {
          _readSession(service!.currentSession);
          await ensureProfile();
        }
      });

  Future<bool> resend(String email) =>
      _run(() => service!.resendConfirmation(email),
          message: 'Nếu tài khoản đủ điều kiện, email xác nhận đã được gửi.');
  Future<bool> recover(String email) => _run(() => service!.sendRecovery(email),
      message:
          'Nếu email có tài khoản, bạn sẽ nhận được liên kết đặt lại mật khẩu. Hãy mở bằng cùng trình duyệt đã gửi yêu cầu.');

  Future<bool> setPassword(String password) => _run(() async {
        if (state.status != AuthStatus.recovery ||
            service!.currentSession == null ||
            _expired(service!.currentSession!)) {
          throw const AuthException('Recovery session missing');
        }
        await service!.updatePassword(password);
        await beforeSignOut?.call();
        await service!.signOut();
        await store.write(null);
        _recoveryUser = null;
        _readSession(null);
      },
          message:
              'Mật khẩu đã được cập nhật. Vui lòng đăng nhập bằng mật khẩu mới.');

  Future<bool> logout() => _run(() async {
        await beforeSignOut?.call();
        await service!.signOut();
        await store.write(null);
        _recoveryUser = null;
        _readSession(null);
      });

  Future<void> ensureProfile() async {
    final userId = state.userId;
    if (userId == null) return;
    try {
      await service!.ensureOwnProfile();
      if (mounted && state.userId == userId) {
        onProfileReady?.call(userId);
        state = state.feedback(profileProblem: false, busy: _operationInFlight);
      }
    } catch (_) {
      if (mounted && state.userId == userId) {
        state = state.feedback(profileProblem: true, busy: _operationInFlight);
      }
    }
  }

  void linkError() {
    if (mounted) {
      state = const AuthViewState(
          status: AuthStatus.callbackError,
          error:
              'Liên kết không hợp lệ, đã hết hạn hoặc không thuộc phiên trình duyệt này. Vui lòng yêu cầu email mới.');
    }
  }

  void dismissCallback() => _readSession(service?.currentSession);

  bool _expired(Session session) {
    final expires = session.expiresAt;
    return expires != null &&
        expires * 1000 <= DateTime.now().millisecondsSinceEpoch;
  }

  Future<void> handleCallback(Uri uri) async {
    if (service == null || _handlingCallback) return;
    final callback = AuthCallbackData.parse(uri);
    if (callback == null) return;
    final expected = Uri.tryParse(redirectUrl);
    if (expected == null ||
        uri.scheme != expected.scheme ||
        uri.host != expected.host ||
        uri.port != expected.port ||
        uri.path != expected.path ||
        callback.error) {
      clearAuthBrowserUrl();
      linkError();
      return;
    }
    if (_lastCode == callback.code) return;
    _lastCode = callback.code;
    _handlingCallback = true;
    if (mounted) state = const AuthViewState(status: AuthStatus.loading);
    clearAuthBrowserUrl();
    try {
      final response = await service!.exchange(callback.code!);
      final recovery =
          response.redirectType == AuthChangeEvent.passwordRecovery.name ||
              response.redirectType == 'recovery';
      _recoveryUser = recovery ? response.session.user.id : null;
      await store.write(_recoveryUser);
      if (!mounted) return;
      _readSession(response.session);
      if (!state.signedIn) {
        linkError();
        return;
      }
      if (!recovery) await ensureProfile();
    } catch (_) {
      linkError();
    } finally {
      _handlingCallback = false;
    }
  }

  @override
  void dispose() {
    _expiry?.cancel();
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}

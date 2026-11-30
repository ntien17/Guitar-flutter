import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:guitar_learning/features/auth/services/auth_service.dart';
import 'package:guitar_learning/features/auth/data/recovery_store.dart';

// Test-only fixtures. Never used by application providers.
Session testSession(
    {String id = '11111111-1111-4111-8111-111111111111', int seconds = 3600}) {
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + seconds;
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'exp': exp})))
      .replaceAll('=', '');
  return Session(
      accessToken: 'e30.$payload.test',
      refreshToken: 'test-refresh',
      tokenType: 'bearer',
      user: User(
          id: id,
          email: 'test@example.invalid',
          appMetadata: const {},
          userMetadata: const {},
          aud: 'authenticated',
          createdAt: '2026-11-10T00:00:00Z'));
}

class MemoryRecoveryStore implements RecoveryStore {
  String? userId;
  @override
  Future<String?> read() async => userId;
  @override
  Future<void> write(String? value) async {
    userId = value;
  }
}

class FakeAuthService implements AuthService {
  Session? session;
  Object? failure;
  Object? profileFailure;
  int logins = 0;
  int registrations = 0;
  int recoveries = 0;
  int resends = 0;
  int exchanges = 0;
  int profiles = 0;
  int passwordUpdates = 0;
  bool confirmation = true;
  bool recoveryExchange = false;
  final _events = StreamController<AuthState>.broadcast(sync: true);
  @override
  Session? get currentSession => session;
  @override
  Stream<AuthState> get changes => _events.stream;
  void emit(AuthChangeEvent event, Session? value) {
    session = value;
    _events.add(AuthState(event, value));
  }

  void check() {
    if (failure != null) throw failure!;
  }

  @override
  Future<Session?> refresh() async {
    check();
    session = testSession();
    return session;
  }

  @override
  Future<Session> signIn(String email, String password) async {
    logins++;
    check();
    emit(AuthChangeEvent.signedIn, testSession());
    return session!;
  }

  @override
  Future<bool> signUp(String email, String password) async {
    registrations++;
    check();
    if (!confirmation) emit(AuthChangeEvent.signedIn, testSession());
    return confirmation;
  }

  @override
  Future<void> sendRecovery(String email) async {
    recoveries++;
    check();
  }

  @override
  Future<void> resendConfirmation(String email) async {
    resends++;
    check();
  }

  @override
  Future<AuthSessionUrlResponse> exchange(String code) async {
    exchanges++;
    check();
    final value = testSession();
    emit(
        recoveryExchange
            ? AuthChangeEvent.passwordRecovery
            : AuthChangeEvent.signedIn,
        value);
    return AuthSessionUrlResponse(
        session: value,
        redirectType: recoveryExchange ? 'passwordRecovery' : 'signedIn');
  }

  @override
  Future<void> updatePassword(String password) async {
    passwordUpdates++;
    check();
  }

  @override
  Future<void> signOut() async {
    check();
    emit(AuthChangeEvent.signedOut, null);
  }

  @override
  Future<void> ensureOwnProfile() async {
    profiles++;
    if (profileFailure != null) throw profileFailure!;
  }

  Future<void> dispose() => _events.close();
}

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../profile/services/profile_service.dart';
import '../../../core/network/api_client.dart';

abstract interface class AuthService {
  Session? get currentSession;
  Stream<AuthState> get changes;
  Future<Session?> refresh();
  Future<Session> signIn(String email, String password);
  Future<bool> signUp(String email, String password);
  Future<void> resendConfirmation(String email);
  Future<void> sendRecovery(String email);
  Future<AuthSessionUrlResponse> exchange(String code);
  Future<void> updatePassword(String password);
  Future<void> signOut();
  Future<void> ensureOwnProfile();
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this.client,
      {required this.redirectUrl, required this.profiles});
  final SupabaseClient client;
  final String redirectUrl;
  final ProfileService profiles;

  @override
  Session? get currentSession => client.auth.currentSession;
  @override
  Stream<AuthState> get changes => client.auth.onAuthStateChange;
  @override
  Future<Session?> refresh() async =>
      (await client.auth.refreshSession()).session;
  @override
  Future<Session> signIn(String email, String password) async {
    final response = await client.auth
        .signInWithPassword(email: email.trim(), password: password);
    if (response.session == null) throw const AuthException('Missing session');
    try {
      await profiles.api.request('GET', '/api/v1/auth/me',
          expectedUserId: response.session!.user.id);
    } catch (_) {
      // Auth credentials alone do not grant application access. Preserve the
      // original backend error, and remove only this rejected SDK session.
      try {
        await client.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
      rethrow;
    }
    return response.session!;
  }

  @override
  Future<bool> signUp(String email, String password) async {
    final response = await client.auth.signUp(
        email: email.trim(), password: password, emailRedirectTo: redirectUrl);
    return response.session == null;
  }

  @override
  Future<void> resendConfirmation(String email) async {
    await client.auth.resend(
        type: OtpType.signup,
        email: email.trim(),
        emailRedirectTo: redirectUrl);
  }

  @override
  Future<void> sendRecovery(String email) =>
      client.auth.resetPasswordForEmail(email.trim(), redirectTo: redirectUrl);
  @override
  Future<AuthSessionUrlResponse> exchange(String code) =>
      client.auth.exchangeCodeForSession(code);
  @override
  Future<void> updatePassword(String password) async {
    await client.auth.updateUser(UserAttributes(password: password));
  }

  @override
  Future<void> signOut() => client.auth.signOut(scope: SignOutScope.local);

  @override
  Future<void> ensureOwnProfile() async {
    if (client.auth.currentUser == null) {
      throw const AuthException('Missing user');
    }
    await profiles.ensure(userId: client.auth.currentUser!.id);
  }
}

String authErrorMessage(Object error) {
  if (error is ApiException) return apiErrorMessage(error);
  if (error is AuthException) {
    switch (error.code) {
      case 'invalid_credentials':
        return 'Email hoặc mật khẩu không đúng.';
      case 'email_not_confirmed':
        return 'Vui lòng xác nhận email trước khi đăng nhập.';
      case 'weak_password':
        return 'Mật khẩu chưa đáp ứng chính sách bảo mật của hệ thống.';
      case 'same_password':
        return 'Hãy chọn mật khẩu khác mật khẩu cũ.';
      case 'over_request_rate_limit':
      case 'over_email_send_rate_limit':
        return 'Bạn thao tác quá nhanh. Vui lòng thử lại sau.';
      case 'signup_disabled':
        return 'Đăng ký đang tạm tắt. Vui lòng thử lại sau.';
      case 'captcha_failed':
        return 'Dự án đang yêu cầu xác minh bổ sung. Vui lòng liên hệ quản trị.';
    }
    if (error.statusCode == '429') {
      return 'Bạn thao tác quá nhanh. Vui lòng thử lại sau.';
    }
  }
  return 'Không thể hoàn tất yêu cầu. Vui lòng kiểm tra kết nối và thử lại.';
}

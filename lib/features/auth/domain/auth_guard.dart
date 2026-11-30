import '../presentation/auth_controller.dart';
import 'auth_links.dart';

String? authRedirect(AuthViewState auth, String path, String? next) {
  const forms = {'/login', '/register', '/forgot-password', '/auth/callback'};
  if (auth.status == AuthStatus.recovery) {
    return path == '/reset-password' ? null : '/reset-password';
  }
  if (path == '/reset-password') return auth.signedIn ? '/profile' : '/login';
  if (auth.status == AuthStatus.callbackError && !forms.contains(path)) {
    return '/auth/callback';
  }
  if (auth.signedIn && forms.contains(path)) return safeAuthDestination(next);
  if (requiresAuthentication(path) && !auth.signedIn) {
    return Uri(
        path: '/login',
        queryParameters: {'next': safeAuthDestination(path)}).toString();
  }
  return null;
}

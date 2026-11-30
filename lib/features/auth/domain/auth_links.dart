import '../../../core/constants/feature_catalog.dart';

Uri authWebBase(Uri uri) => Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path);

String safeAuthDestination(String? value) {
  final allowed = {
    '/',
    '/explore',
    '/favorites',
    '/profile',
    ...featureDestinations.map((feature) => feature.path)
  };
  // Exact allowlist: no scheme, encoding, query, fragment or nested redirects.
  return allowed.contains(value) ? value! : '/profile';
}

bool requiresAuthentication(String path) => const {
        '/profile/edit',
      '/favorites',
      '/practice',
      '/statistics',
      '/reminders',
    }.contains(path);

class AuthCallbackData {
  const AuthCallbackData({this.code, this.error = false});
  final String? code;
  final bool error;

  static AuthCallbackData? parse(Uri uri) {
    try {
      final fragment = uri.fragment.startsWith('/')
          ? Uri.parse(uri.fragment).queryParameters
          : Uri.splitQueryString(uri.fragment);
      final query = uri.queryParameters;
      const keys = {
        'code',
        'error',
        'error_code',
        'error_description',
        'access_token',
        'refresh_token'
      };
      if (!keys
          .any((key) => query.containsKey(key) || fragment.containsKey(key))) {
        return null;
      }
      final parameters = {...fragment, ...query};
      final code = parameters['code'];
      final conflict = query.containsKey('code') &&
          fragment.containsKey('code') &&
          query['code'] != fragment['code'];
      final error = conflict ||
          parameters.containsKey('error') ||
          parameters.containsKey('error_code') ||
          parameters.containsKey('error_description') ||
          parameters.containsKey('access_token') ||
          parameters.containsKey('refresh_token') ||
          code == null ||
          code.isEmpty ||
          code.length > 4096;
      return AuthCallbackData(code: error ? null : code, error: error);
    } on FormatException {
      return const AuthCallbackData(error: true);
    }
  }
}

import 'dart:convert';

/// Public client configuration only. No file or .env loading.
class SupabaseConfig {
  const SupabaseConfig({
    required this.url,
    this.publishableKey = '',
    this.anonKey = '',
  });

  factory SupabaseConfig.fromEnvironment() => const SupabaseConfig(
        url: String.fromEnvironment('SUPABASE_URL'),
        publishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
        anonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
      );

  final String url;
  final String publishableKey;
  final String anonKey;

  String get clientKey =>
      publishableKey.trim().isNotEmpty ? publishableKey.trim() : anonKey.trim();

  bool get isMissing => url.trim().isEmpty || clientKey.isEmpty;

  /// Validates configuration shape, not key authenticity or backend access.
  /// Messages never include the supplied URL/key or JWT payload.
  String? get validationError {
    if (isMissing) return 'Thiếu URL hoặc khóa công khai Supabase.';
    if (publishableKey.trim().isNotEmpty && anonKey.trim().isNotEmpty) {
      return 'Chỉ cung cấp một khóa công khai Supabase.';
    }
    final uri = Uri.tryParse(url.trim());
    final isLocal = uri != null &&
        const ['localhost', '127.0.0.1', '[::1]', '::1'].contains(uri.host);
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && isLocal)) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return 'URL Supabase phải là HTTPS hợp lệ (HTTP chỉ dành cho localhost).';
    }
    if (RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(clientKey)) {
      return null;
    }
    if (clientKey.startsWith('sb_secret_')) {
      return 'Không được sử dụng khóa secret hoặc service_role trong ứng dụng.';
    }
    // Legacy Supabase API keys are JWTs. Decode only to reject privileged keys;
    // this is NOT signature validation, which remains the backend's job.
    try {
      final parts = clientKey.split('.');
      if (parts.length == 3 && parts.every((part) => part.isNotEmpty)) {
        final payload = jsonDecode(utf8.decode(base64Url.decode(
          base64Url.normalize(parts[1]),
        )));
        if (payload is Map<String, dynamic>) {
          if (payload['role'] == 'anon') return null;
          if (payload['role'] == 'service_role') {
            return 'Không được sử dụng khóa secret hoặc service_role trong ứng dụng.';
          }
        }
      }
    } on FormatException {
      // Do not expose malformed input in a diagnostic.
    }
    return 'Khóa không phải publishable key hoặc anon JWT được hỗ trợ.';
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';

enum SupabaseStartupStatus {
  missingConfiguration,
  invalidConfiguration,
  initializationFailed,
  initialized,
}

class SupabaseStartupResult {
  const SupabaseStartupResult.unavailable(this.status, this.message)
      : client = null;

  const SupabaseStartupResult.initialized(SupabaseClient this.client)
      : status = SupabaseStartupStatus.initialized,
        message = 'Dịch vụ tài khoản đã sẵn sàng để đăng nhập.';

  final SupabaseStartupStatus status;
  final String message;
  final SupabaseClient? client;
}

/// Overridden by main after bootstrap. Building widgets alone never starts
/// networking or accesses an uninitialized Supabase.instance singleton.
final supabaseStartupProvider = Provider<SupabaseStartupResult>((ref) {
  return const SupabaseStartupResult.unavailable(
    SupabaseStartupStatus.missingConfiguration,
    'Dịch vụ tài khoản chưa được cấu hình. Nội dung công khai vẫn truy cập được.',
  );
});

final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  return ref.watch(supabaseStartupProvider).client;
});

typedef SupabaseInitializer = Future<SupabaseClient> Function(
    SupabaseConfig config);

class SupabaseBootstrap {
  const SupabaseBootstrap();

  Future<SupabaseStartupResult> initialize(
    SupabaseConfig config, {
    SupabaseInitializer? initializer,
  }) async {
    final error = config.validationError;
    if (error != null) {
      return SupabaseStartupResult.unavailable(
        config.isMissing
            ? SupabaseStartupStatus.missingConfiguration
            : SupabaseStartupStatus.invalidConfiguration,
        config.isMissing
            ? 'Dịch vụ tài khoản chưa được cấu hình. Nội dung công khai vẫn truy cập được.'
            : 'Cấu hình dịch vụ tài khoản không hợp lệ. $error',
      );
    }
    try {
      final client = await (initializer ?? _initializeSdk)(config);
      return SupabaseStartupResult.initialized(client);
    } catch (_) {
      // Raw SDK exceptions can contain URLs/tokens. Never surface them in UI.
      return const SupabaseStartupResult.unavailable(
        SupabaseStartupStatus.initializationFailed,
        'Không thể khởi tạo dịch vụ tài khoản. Hãy kiểm tra kết nối và thiết lập ứng dụng rồi tải lại.',
      );
    }
  }

  static Future<SupabaseClient> _initializeSdk(SupabaseConfig config) async {
    final instance = await Supabase.initialize(
      url: config.url.trim(),
      publishableKey: config.clientKey,
      debug: false,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        persistSession: true,
        // AuthController owns callback exchange on all platforms. Do not also
        // enable SDK URI consumption: that could exchange the same code twice.
        detectSessionInUri: false,
      ),
    );
    return instance.client;
  }
}

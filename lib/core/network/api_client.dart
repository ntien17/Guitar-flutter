import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_bootstrap.dart';

class ApiException implements Exception {
  const ApiException(this.code, {this.status});
  final String code;
  final int? status;
  @override
  String toString() => 'ApiException($code)';
}

String apiErrorMessage(Object error) {
  if (error is ApiException) {
    if(error.code=='LIBRARY_SCHEMA_UNAVAILABLE')return 'Thư viện bài hát/voicing Stage 7 đang chờ phê duyệt schema Development. Không có dữ liệu giả thay thế.';
    if(error.code=='SONG_NOT_FOUND')return 'Bài hát chưa xuất bản hoặc không còn khả dụng.';
    if (error.status == 401 || error.code == 'SESSION_CHANGED') {
      return 'Phiên đăng nhập đã thay đổi hoặc hết hạn. Vui lòng thử lại.';
    }
    if (error.code == 'ACCOUNT_BLOCKED') {
      return 'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.';
    }
    if (error.status == 403) return 'Chưa có quyền truy cập dữ liệu này.';
    if (error.status == 413) return 'Ảnh không được vượt quá 10 MiB.';
    if (error.status == 415) return 'Chỉ hỗ trợ ảnh JPEG, PNG hoặc WebP.';
    if (error.code == 'MEDIA_NOT_FOUND' ||
        (error.code == 'MEDIA_UNAVAILABLE' && error.status == 404)) {
      return 'Không tìm thấy ảnh hoặc ảnh chưa được phép hiển thị.';
    }
    if (error.status == 422) return 'Thông tin chưa hợp lệ. Hãy kiểm tra lại.';
    if (error.code == 'PROGRESS_SCHEMA_UNAVAILABLE') {
      return 'Dịch vụ lưu tiến độ đang chờ phê duyệt schema. Dữ liệu đã lưu cục bộ sẽ được thử đồng bộ lại.';
    }
    if (error.code == 'PROGRESS_CONFLICT') {
      return 'Thao tác đồng bộ bị xung đột. Hãy tải lại bài học và kiểm tra; dữ liệu chờ chưa bị xóa.';
    }
    if (error.code == 'API_NOT_CONFIGURED') return 'Chưa cấu hình kết nối API.';
    if (error.code == 'STAGE3_DISABLED' ||
        error.code == 'STAGE3_SCHEMA_UNAVAILABLE' ||
        error.code == 'MVP_SCHEMA_UNAVAILABLE') {
      return 'Bài học đang chờ cấu hình và phê duyệt dịch vụ. Vui lòng thử lại sau.';
    }
    if (error.code == 'PROFILE_REQUIRED') {
      return 'Hãy chuẩn bị hồ sơ trước khi lưu nhắc nhở.';
    }
    if ([
      'ROLE_SOURCE_UNAVAILABLE',
      'ACCESS_SOURCE_UNAVAILABLE',
      'ACCESS_NOT_READY'
    ].contains(error.code)) {
      return 'Nguồn quyền truy cập Development chưa sẵn sàng. Quản trị viên cần hoàn tất cấu hình tài khoản.';
    }
    if (error.status == 503) {
      return 'Dịch vụ đang chưa sẵn sàng. Vui lòng thử lại sau.';
    }
    if (error.code == 'TIMEOUT') {
      return 'Kết nối quá thời gian chờ. Vui lòng thử lại.';
    }
    if (error.code == 'NETWORK_ERROR') {
      return 'Không kết nối được máy chủ. Hãy kiểm tra mạng và thử lại.';
    }
  }
  return 'Không thể tải hoặc lưu dữ liệu. Hãy kiểm tra kết nối và thử lại.';
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final supabase = ref.watch(supabaseClientProvider);
  return ApiClient(
    baseUrl: const String.fromEnvironment('API_BASE_URL'),
    session: () => supabase?.auth.currentSession,
    transport: client,
  );
});

class ApiClient {
  ApiClient(
      {required this.baseUrl,
      required this.session,
      required this.transport,
      this.timeout = const Duration(seconds: 12)});
  final String baseUrl;
  final Session? Function() session;
  final http.Client transport;
  final Duration timeout;

  Future<Uint8List> image(String id, {required String expectedUserId}) async {
    final base = Uri.tryParse(baseUrl.trim());
    if (base == null ||
        base.host.isEmpty ||
        !['https', if (!kReleaseMode) 'http'].contains(base.scheme) ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        (base.path.isNotEmpty && base.path != '/')) {
      throw const ApiException('API_NOT_CONFIGURED');
    }
    final current = session();
    if (current == null || current.isExpired) {
      throw const ApiException('UNAUTHENTICATED', status: 401);
    }
    if (current.user.id != expectedUserId) {
      throw const ApiException('SESSION_CHANGED');
    }
    final target =
        base.resolve('/api/v1/media/${Uri.encodeComponent(id)}/content');
    final request = http.Request('GET', target)
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer ${current.accessToken}';
    try {
      final response = await (() async =>
              http.Response.fromStream(await transport.send(request)))()
          .timeout(timeout);
      if (session()?.user.id != current.user.id ||
          session()?.accessToken != current.accessToken) {
        throw const ApiException('SESSION_CHANGED');
      }
      if (response.statusCode != 200) {
        var code = 'MEDIA_UNAVAILABLE';
        try {
          final body = jsonDecode(response.body);
          if (body is Map &&
              body['error'] is Map &&
              body['error']['code'] is String) {
            code = body['error']['code'] as String;
          }
        } catch (_) {
          // Non-JSON upstream responses keep the safe generic code.
        }
        throw ApiException(code, status: response.statusCode);
      }
      final type = response.headers['content-type']?.split(';').first.trim();
      if (!['image/jpeg', 'image/png', 'image/webp'].contains(type) ||
          response.bodyBytes.length > 10 * 1024 * 1024) {
        throw const ApiException('INVALID_IMAGE');
      }
      return response.bodyBytes;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('TIMEOUT');
    } catch (_) {
      throw const ApiException('NETWORK_ERROR');
    }
  }

  Future<Map<String, dynamic>> request(String method, String path,
      {Map<String, dynamic>? body, String? expectedUserId}) async {
    final base = Uri.tryParse(baseUrl.trim());
    if (base == null ||
        base.host.isEmpty ||
        !['https', if (!kReleaseMode) 'http'].contains(base.scheme) ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        (base.path.isNotEmpty && base.path != '/')) {
      throw const ApiException('API_NOT_CONFIGURED');
    }
    final current = session();
    if (current == null || current.isExpired) {
      throw const ApiException('UNAUTHENTICATED', status: 401);
    }
    if (expectedUserId != null && current.user.id != expectedUserId) {
      throw const ApiException('SESSION_CHANGED');
    }
    final target = base.resolve(path);
    if (!path.startsWith('/api/v1/') || target.origin != base.origin) {
      throw const ApiException('INVALID_ENDPOINT');
    }
    final request = http.Request(method, target)
      ..followRedirects = false
      ..headers.addAll({
        'Authorization': 'Bearer ${current.accessToken}',
        'Accept': 'application/json',
        'Content-Type': 'application/json'
      });
    if (body != null) request.body = jsonEncode(body);
    try {
      final response = await (() async =>
              http.Response.fromStream(await transport.send(request)))()
          .timeout(timeout);
      if (session()?.user.id != current.user.id ||
          session()?.accessToken != current.accessToken) {
        throw const ApiException('SESSION_CHANGED');
      }
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (value is! Map<String, dynamic>) {
        throw const ApiException('INVALID_RESPONSE');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = value['error'];
        throw ApiException(
            error is Map && error['code'] is String
                ? error['code'] as String
                : 'REQUEST_FAILED',
            status: response.statusCode);
      }
      return value;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('TIMEOUT');
    } catch (_) {
      throw const ApiException('NETWORK_ERROR');
    }
  }
}

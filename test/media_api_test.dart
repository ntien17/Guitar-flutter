// Mock HTTP boundary tests, not live Supabase/JWT integration.
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'support/fake_auth_service.dart';

void main() {
  test(
      'Private cover uses JWT in header and accepts supported image MIME types',
      () async {
    final session = testSession();
    for (final type in ['image/jpeg', 'image/png', 'image/webp']) {
      final transport = MockClient((request) async {
        expect(
            request.headers['Authorization'], 'Bearer ${session.accessToken}');
        expect(request.url.path, '/api/v1/media/cover-id/content');
        expect(request.url.query, isEmpty);
        expect(request.followRedirects, isFalse);
        return http.Response.bytes([1, 2, 3], 200,
            headers: {'content-type': type});
      });
      addTearDown(transport.close);
      final api = ApiClient(
          baseUrl: 'https://api.example.test',
          session: () => session,
          transport: transport);
      expect(await api.image('cover-id', expectedUserId: session.user.id),
          [1, 2, 3]);
    }
  });

  test(
      'Private cover rejects oversized content and preserves safe 403/404/413/415 errors',
      () async {
    final session = testSession();
    for (final entry in {
      403: 'MEDIA_ACCESS_DENIED',
      404: 'MEDIA_NOT_FOUND',
      413: 'IMAGE_TOO_LARGE',
      415: 'UNSUPPORTED_IMAGE_TYPE'
    }.entries) {
      final transport = MockClient((_) async => http.Response(
          jsonEncode({
            'error': {'code': entry.value, 'message': 'PRIVATE'}
          }),
          entry.key));
      addTearDown(transport.close);
      final api = ApiClient(
          baseUrl: 'https://api.example.test',
          session: () => session,
          transport: transport);
      await expectLater(
          api.image('cover', expectedUserId: session.user.id),
          throwsA(isA<ApiException>()
              .having((e) => e.code, 'code', entry.value)
              .having((e) => e.status, 'status', entry.key)));
      expect(apiErrorMessage(ApiException(entry.value, status: entry.key)),
          isNot(contains('PRIVATE')));
    }
    final transport = MockClient((_) async => http.Response.bytes(
        Uint8List(10 * 1024 * 1024 + 1), 200,
        headers: {'content-type': 'image/png'}));
    addTearDown(transport.close);
    final api = ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => session,
        transport: transport);
    await expectLater(
        api.image('cover', expectedUserId: session.user.id),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'INVALID_IMAGE')));
  });
}

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/features/auth/services/auth_service.dart';
import 'package:guitar_learning/features/profile/services/profile_service.dart';
import 'support/fake_auth_service.dart';

void main() {
  for (final status in [200, 403, 503]) {
    test('Supabase password session requires Backend access response $status', () async {
      final client = SupabaseClient('https://example.invalid', 'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/token')) {
            return http.Response(jsonEncode(testSession().toJson()), 200,
              headers: {'content-type': 'application/json'});
          }
          return http.Response('{}', 200);
        }));
      addTearDown(client.dispose);
      var checked = false;
      final transport = MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/me');
        expect(request.headers['Authorization'], isNotEmpty);
        checked = true;
        return http.Response(jsonEncode(status == 200 ? {'data': {}} : {
          'error': {'code': status == 403 ? 'ACCOUNT_BLOCKED' : 'ACCESS_SOURCE_UNAVAILABLE'}
        }), status);
      });
      addTearDown(transport.close);
      final service = SupabaseAuthService(client, redirectUrl: 'http://localhost:8080/',
        profiles: ProfileService(ApiClient(baseUrl: 'http://localhost:3000',
          session: () => client.auth.currentSession, transport: transport)));
      if (status == 200) {
        await service.signIn('test@example.invalid', 'test-password');
        expect(client.auth.currentSession, isNotNull);
      } else {
        await expectLater(service.signIn('test@example.invalid', 'test-password'),
          throwsA(isA<ApiException>()));
        expect(client.auth.currentSession, isNull);
      }
      expect(checked, isTrue);
    });
  }
}

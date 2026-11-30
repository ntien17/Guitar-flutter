import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/features/auth/services/auth_service.dart';
import 'package:guitar_learning/features/profile/models/user_profile_model.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/fake_auth_service.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/features/profile/services/profile_service.dart';

void main() {
  test('Maps full_name and nullable fields without display_name or updated_at',
      () {
    final profile = UserProfileModel.fromJson({
      'id': 'owner',
      'full_name': 'Người chơi Guitar',
      'avatar_url': null,
      'level': null,
      'created_at': null,
    });
    expect(profile.fullName, 'Người chơi Guitar');
    expect(profile.avatarUrl, isNull);
    expect(profile.level, isNull);
    expect(profile.createdAt, isNull);
    expect(profile.updatedAt, isNull);
  });

  test('Maps all existing fields and optional updated_at timestamp', () {
    final profile = UserProfileModel.fromJson({
      'id': 'owner',
      'full_name': 'An',
      'avatar_url': 'https://example.invalid/avatar.png',
      'level': 'basic',
      'created_at': '2026-11-01T07:00:00+07:00',
      'updated_at': '2026-11-12T00:00:00Z',
    });
    expect(profile.id, 'owner');
    expect(profile.fullName, 'An');
    expect(profile.avatarUrl, 'https://example.invalid/avatar.png');
    expect(profile.level, 'basic');
    expect(profile.createdAt, DateTime.utc(2026, 11, 1));
    expect(profile.updatedAt, DateTime.utc(2026, 11, 12));
  });

  test('ensureOwnProfile uses REST and sends no identity or protected columns',
      () async {
    final session = testSession();
    final supabase = SupabaseClient('https://example.invalid', 'unit-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(
            (_) async => throw StateError('No direct Supabase data calls')));
    addTearDown(supabase.dispose);
    await supabase.auth.setInitialSession(jsonEncode(session.toJson()));
    final transport = MockClient((request) async {
      expect(request.url.path, '/api/v1/me/profile/ensure');
      expect(request.method, 'POST');
      expect(request.body, isEmpty);
      expect(request.headers['Authorization'], 'Bearer ${session.accessToken}');
      return http.Response(
          jsonEncode({
            'data': {'id': session.user.id, 'full_name': 'Default learner'}
          }),
          200);
    });
    addTearDown(transport.close);
    final api = ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => supabase.auth.currentSession,
        transport: transport);
    final service = SupabaseAuthService(supabase,
        redirectUrl: 'http://localhost/', profiles: ProfileService(api));
    await service.ensureOwnProfile();
  });

  test('ensure API permission failures reach caller without database details',
      () async {
    final session = testSession();
    final transport = MockClient((_) async => http.Response(
        jsonEncode({
          'error': {'code': 'DATA_ACCESS_DENIED', 'message': 'PRIVATE'}
        }),
        403));
    addTearDown(transport.close);
    final profiles = ProfileService(ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => session,
        transport: transport));
    await expectLater(profiles.ensure(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)));
  });
}

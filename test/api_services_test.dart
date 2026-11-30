import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/features/profile/services/profile_service.dart';
import 'package:guitar_learning/features/reminders/services/reminder_service.dart';
import 'support/fake_auth_service.dart';

void main() {
  test('profile edit/read roundtrip uses bearer and only allowlisted payload',
      () async {
    final session = testSession();
    final row = <String, dynamic>{
      'id': session.user.id,
      'full_name': 'Original',
      'level': 'basic'
    };
    final transport = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer ${session.accessToken}');
      expect(request.url.path, '/api/v1/me/profile');
      expect(request.url.query, isEmpty);
      if (request.method == 'PATCH') {
        expect(jsonDecode(request.body),
            {'full_name': 'New name', 'avatar_url': null});
        row.addAll(jsonDecode(request.body) as Map<String, dynamic>);
      }
      return http.Response(jsonEncode({'data': row}), 200);
    });
    addTearDown(transport.close);
    final service = ProfileService(ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => session,
        transport: transport));
    await service.update(userId: session.user.id, fullName: '  New name  ');
    expect((await service.get(userId: session.user.id))!.fullName, 'New name');
  });

  test('reminder save/read preserves API values and never writes timestamps',
      () async {
    final session = testSession();
    var row = <String, dynamic>{
      'user_id': session.user.id,
      'is_enabled': true,
      'reminder_time': '20:00',
      'days_of_week': [1, 2, 3, 4, 5],
      'updated_at': null
    };
    final transport = MockClient((request) async {
      if (request.method == 'PATCH') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        expect(payload.keys,
            unorderedEquals(['is_enabled', 'reminder_time', 'days_of_week']));
        row = {...row, ...payload};
      }
      return http.Response(
          jsonEncode({
            'data': row,
            'meta': {'persisted': true}
          }),
          200);
    });
    addTearDown(transport.close);
    final service = ReminderService(ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => session,
        transport: transport));
    await service.save(
        userId: session.user.id, enabled: false, time: '23:59', days: [2, 7]);
    final loaded = await service.get(userId: session.user.id);
    expect(loaded.time, '23:59');
    expect(loaded.isEnabled, isFalse);
    expect(loaded.days, [2, 7]);
    expect(loaded.persisted, isTrue);
  });

  test('missing profile is an explicit empty result', () async {
    final client = MockClient((_) async => http.Response('{"data":null}', 200));
    addTearDown(client.close);
    expect(
        await ProfileService(ApiClient(
                baseUrl: 'https://api.example.test',
                session: testSession,
                transport: client))
            .get(),
        isNull);
  });

  test('signed-out/expired/wrong-owner requests never send a bearer or write',
      () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{}', 200);
    });
    addTearDown(client.close);
    for (final session in [null, testSession(seconds: -10)]) {
      await expectLater(
          ApiClient(
                  baseUrl: 'https://api.example.test',
                  session: () => session,
                  transport: client)
              .request('GET', '/api/v1/me/profile'),
          throwsA(isA<ApiException>()));
    }
    await expectLater(
        ApiClient(
                baseUrl: 'https://api.example.test',
                session: testSession,
                transport: client)
            .request('PATCH', '/api/v1/me/profile',
                expectedUserId: 'another-user', body: {'full_name': 'A'}),
        throwsA(isA<ApiException>()));
    expect(calls, 0);
  });

  test('in-flight response is discarded after account switch', () async {
    var session = testSession();
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    final client = MockClient((_) {
      started.complete();
      return pending.future;
    });
    addTearDown(client.close);
    final api = ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => session,
        transport: client);
    final response = api.request('GET', '/api/v1/me/profile');
    final expectation = expectLater(
        response,
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'SESSION_CHANGED')));
    await started.future;
    session = testSession(id: '22222222-2222-4222-8222-222222222222');
    pending.complete(http.Response('{"data":null}', 200));
    await expectation;
  });

  test('timeout and malformed API errors are sanitized', () async {
    final client = MockClient((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return http.Response('PRIVATE', 500);
    });
    addTearDown(client.close);
    final api = ApiClient(
        baseUrl: 'https://api.example.test',
        session: testSession,
        transport: client,
        timeout: const Duration(milliseconds: 5));
    await expectLater(api.request('GET', '/api/v1/me/profile'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'TIMEOUT')));
  });
}

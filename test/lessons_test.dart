import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:guitar_learning/app.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/core/platform/reminder_scheduler.dart';
import 'package:guitar_learning/core/router/app_router.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/features/learning/models/lesson_model.dart';
import 'package:guitar_learning/features/learning/services/lesson_service.dart';
import 'package:guitar_learning/features/reminders/services/reminder_coordinator.dart';
import 'support/fake_auth_service.dart';

final published = <String, dynamic>{
  'id': '55555555-5555-4555-8555-555555555555',
  'title': 'Published guitar lesson',
  'topic': 'Chords',
  'level': 'basic',
  'duration_minutes': 15,
  'order_index': 1,
  'description': 'Learn slowly',
  'status': 'published',
  'cover_media_id': '77777777-7777-4777-8777-777777777777',
  'content_markdown': 'Place your fingers and play each string slowly.',
  'thumbnail_url': null,
  'video_url': null,
  'is_locked_by_default': false,
  'created_at': null
};
final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAACXBIWXMAAAPoAAAD6AG1e1JrAAAADElEQVQImWNQifYAAAFuAMiC+Pv6AAAAAElFTkSuQmCC');
http.Response pageResponse(List<Map<String, dynamic>> rows) => http.Response(
    jsonEncode({
      'data': rows,
      'meta': {'page': 1, 'page_size': 12, 'total': rows.length}
    }),
    200,
    headers: {'content-type': 'application/json'});

void main() {
  test('maps 11 original and 3 approved lesson fields without updated_at', () {
    final row = LessonModel.fromJson(published);
    expect(row.title, published['title']);
    expect(row.contentMarkdown, published['content_markdown']);
    expect(row.thumbnailUrl, isNull);
    expect(row.createdAt, isNull);
    expect(row.coverMediaId, published['cover_media_id']);
    expect(row.levelLabel, 'Cơ bản');
  });
  test('REST list filters draft; detail rejects a draft response defensively',
      () async {
    final session = testSession();
    final draft = {...published, 'status': 'draft', 'title': 'PRIVATE draft'};
    final client = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer ${session.accessToken}');
      return request.url.path.endsWith('/lessons')
          ? pageResponse([
              published,
              draft,
              {...draft, 'status': 'archived'}
            ])
          : http.Response(jsonEncode({'data': draft}), 200);
    });
    addTearDown(client.close);
    final service = LessonService(ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => session,
        transport: client));
    expect(
        (await service.list(userId: session.user.id))
            .lessons
            .map((row) => row.status),
        ['published']);
    await expectLater(
        service.detail(userId: session.user.id, id: published['id'] as String),
        throwsA(isA<ApiException>()
            .having((error) => error.status, 'status', 404)));
  });
  test(
      'lesson paging/search/level use Backend query parameters and archived detail is rejected',
      () async {
    final session = testSession();
    final client = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer ${session.accessToken}');
      expect(request.url.host, 'api.example.test');
      if (request.url.path == '/api/v1/lessons') {
        expect(request.url.queryParameters, {
          'page': '2',
          'page_size': '12',
          'q': 'Hợp âm C',
          'level': 'basic'
        });
        return http.Response(
            jsonEncode({
              'data': [published],
              'meta': {'page': 2, 'page_size': 12, 'total': 30}
            }),
            200);
      }
      return http.Response(
          jsonEncode({
            'data': {...published, 'status': 'archived'}
          }),
          200);
    });
    addTearDown(client.close);
    final service = LessonService(ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => session,
        transport: client));
    final page = await service.list(
        userId: session.user.id, page: 2, query: 'Hợp âm C', level: 'basic');
    expect(page.hasNext, isTrue);
    await expectLater(
        service.detail(userId: session.user.id, id: published['id'] as String),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)));
  });
  test('expired token prevents Lesson API request before any HTTP call',
      () async {
    final expired = testSession(seconds: -60);
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return pageResponse([published]);
    });
    addTearDown(client.close);
    final service = LessonService(ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => expired,
        transport: client));
    await expectLater(service.list(userId: expired.user.id),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)));
    expect(calls, 0);
  });
  test('private image sends JWT only in headers and rejects non-image content',
      () async {
    final session = testSession();
    var valid = true;
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/media/image-id/content');
      expect(request.url.query, isEmpty);
      expect(request.headers['Authorization'], 'Bearer ${session.accessToken}');
      return valid
          ? http.Response.bytes(png, 200,
              headers: {'content-type': 'image/png'})
          : http.Response('<svg/>', 200,
              headers: {'content-type': 'image/svg+xml'});
    });
    addTearDown(client.close);
    final api = ApiClient(
        baseUrl: 'https://api.example.test',
        session: () => session,
        transport: client);
    expect(await api.image('image-id', expectedUserId: session.user.id), png);
    valid = false;
    await expectLater(
        api.image('image-id', expectedUserId: session.user.id),
        throwsA(isA<ApiException>()
            .having((error) => error.code, 'code', 'INVALID_IMAGE')));
  });
  test('late private image is discarded on account switch', () async {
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
    final future = api.image('image-id', expectedUserId: session.user.id);
    final assertion = expectLater(
        future,
        throwsA(isA<ApiException>()
            .having((error) => error.code, 'code', 'SESSION_CHANGED')));
    await started.future;
    session = testSession(id: '22222222-2222-4222-8222-222222222222');
    pending.complete(
        http.Response.bytes(png, 200, headers: {'content-type': 'image/png'}));
    await assertion;
  });

  late FakeAuthService auth;
  var fail = false;
  var empty = false;
  var failureStatus = 503;
  var failureCode = 'STAGE3_DISABLED';
  var networkFailure = false;
  var imageBlocked = false;
  var imageRequests = 0;
  Completer<http.Response>? pending;
  setUp(() {
    auth = FakeAuthService()..session = testSession();
    fail = false;
    empty = false;
    failureStatus = 503;
    failureCode = 'STAGE3_DISABLED';
    networkFailure = false;
    imageBlocked = false;
    imageRequests = 0;
    pending = null;
    addTearDown(auth.dispose);
  });
  Future<void> open(WidgetTester tester,
      {String path = '/lessons', bool settle = true}) async {
    final client = MockClient((request) async {
      if (networkFailure && request.url.path.startsWith('/api/v1/lessons')) {
        throw http.ClientException('PRIVATE transport detail');
      }
      if (request.url.path.contains('/media/')) {
        imageRequests++;
        expect(request.headers['Authorization'],
            'Bearer ${auth.currentSession!.accessToken}');
        if (imageBlocked) {
          return http.Response('{"error":{"code":"MEDIA_ACCESS_DENIED"}}', 403);
        }
        return http.Response.bytes(png, 200,
            headers: {'content-type': 'image/png'});
      }
      if (pending != null) return pending!.future;
      if (fail) {
        return http.Response(
            jsonEncode({
              'error': {'code': failureCode}
            }),
            failureStatus);
      }
      if (request.url.path.endsWith('/lessons')) {
        return pageResponse(empty
            ? []
            : [
                published,
                {...published, 'status': 'draft', 'title': 'PRIVATE draft'},
                {
                  ...published,
                  'status': 'archived',
                  'title': 'PRIVATE archived'
                }
              ]);
      }
      return http.Response(jsonEncode({'data': published}), 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(client.close);
    await tester.pumpWidget(ProviderScope(overrides: [
      authServiceProvider.overrideWithValue(auth),
      recoveryStoreProvider.overrideWithValue(MemoryRecoveryStore()),
      authRedirectProvider.overrideWithValue('http://localhost/'),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
      reminderSchedulerProvider
          .overrideWithValue(const UnavailableReminderScheduler('Test')),
      apiClientProvider.overrideWithValue(ApiClient(
          baseUrl: 'https://api.example.test',
          session: () => auth.currentSession,
          transport: client)),
    ], child: const GuitarLearningApp()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
        tester.element(find.byType(GuitarLearningApp)));
    container.read(appRouterProvider).go(path);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }
  }

  testWidgets(
      'published list opens instructions and authenticated illustration',
      (tester) async {
    await open(tester);
    expect(find.text('Published guitar lesson'), findsOneWidget);
    expect(find.text('PRIVATE draft'), findsNothing);
    expect(find.text('PRIVATE archived'), findsNothing);
    expect(find.text('Learn slowly'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    await tester.ensureVisible(find.text('Published guitar lesson'));
    await tester.tap(find.text('Published guitar lesson'));
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu học từng bước'), findsOneWidget);
    expect(find.byKey(const Key('lesson-instructions')), findsOneWidget);
    expect(find.text(published['content_markdown'] as String), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final path in ['/lessons', '/lessons/${published['id']}']) {
    testWidgets(
        'refresh on $path retries the private cover after access recovers',
        (tester) async {
      imageBlocked = true;
      await open(tester, path: path);
      expect(find.byType(Image), findsNothing);
      final previousRequests = imageRequests;
      expect(previousRequests, greaterThan(0));
      imageBlocked = false;
      await tester.ensureVisible(find.text('Tải lại bài học'));
      await tester.tap(find.text('Tải lại bài học'));
      await tester.pumpAndSettle();
      expect(imageRequests, greaterThan(previousRequests));
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets('expired/rejected token offers re-login on $path',
        (tester) async {
      fail = true;
      failureStatus = 401;
      failureCode = 'INVALID_TOKEN';
      await open(tester, path: path);
      expect(find.text('Đăng nhập lại'), findsOneWidget);
      expect(find.text('Published guitar lesson'), findsNothing);
      expect(tester.takeException(), isNull);
    });
    testWidgets('blocked account cannot see lesson content on $path',
        (tester) async {
      fail = true;
      failureStatus = 403;
      failureCode = 'ACCOUNT_BLOCKED';
      await open(tester, path: path);
      expect(find.textContaining('Tài khoản đã bị khóa'), findsOneWidget);
      expect(find.text('Published guitar lesson'), findsNothing);
    });
  }
  testWidgets('lesson network failure is explicit and can retry',
      (tester) async {
    networkFailure = true;
    await open(tester);
    expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
    expect(find.textContaining('PRIVATE transport'), findsNothing);
    networkFailure = false;
    await tester.tap(find.text('Thử lại bài học'));
    await tester.pumpAndSettle();
    expect(find.text('Published guitar lesson'), findsOneWidget);
  });
  testWidgets('lesson error retries into empty state', (tester) async {
    fail = true;
    await open(tester);
    expect(find.textContaining('Bài học đang chờ'), findsOneWidget);
    fail = false;
    empty = true;
    await tester.tap(find.text('Thử lại bài học'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bài học phù hợp.'), findsOneWidget);
  });
  testWidgets('lesson loading resolves to empty state', (tester) async {
    pending = Completer<http.Response>();
    await open(tester, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending!.complete(pageResponse([]));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bài học phù hợp.'), findsOneWidget);
  });
  testWidgets('signed-out lesson screen offers Login and never shows content',
      (tester) async {
    auth.session = null;
    await open(tester);
    expect(
        find.text('Đăng nhập để xem các bài học đã xuất bản.'), findsOneWidget);
    expect(find.text('Published guitar lesson'), findsNothing);
  });
  testWidgets('direct lesson detail has safe Back fallback', (tester) async {
    await open(tester, path: '/lessons/${published['id']}');
    expect(find.byKey(const Key('lesson-instructions')), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lesson-search')), findsOneWidget);
  });
  testWidgets(
      'desktop lesson workspace keeps course navigation and complete illustrations visible',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await open(tester, path: '/lessons/${published['id']}');
    expect(find.byKey(const Key('desktop-sidebar')), findsOneWidget);
    expect(find.text('Danh sách Bài học'), findsOneWidget);
    expect(find.text('Published guitar lesson'), findsNWidgets(2));
    expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.contain);
    expect(tester.takeException(), isNull);
  });
}

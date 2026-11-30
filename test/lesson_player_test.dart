import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:go_router/go_router.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/features/chords/widgets/chord_diagram_painter.dart';
import 'package:guitar_learning/features/learning/models/lesson_content.dart';
import 'package:guitar_learning/features/learning/models/lesson_model.dart';
import 'package:guitar_learning/features/learning/models/lesson_session.dart';
import 'package:guitar_learning/features/learning/screens/lesson_player_screen.dart';
import 'package:guitar_learning/features/practice/screens/metronome_screen.dart';
import 'package:guitar_learning/features/practice/models/practice_session_result.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lesson_content_dto_test.dart' show publishedContent;
import 'support/fake_auth_service.dart';
import 'package:guitar_learning/features/progress/services/progress_service.dart';

LessonModel lesson({bool legacy = false}) => LessonModel(
    id: 'lesson',
    title: 'Bài học tương tác',
    topic: 'Chords',
    level: 'basic',
    durationMinutes: 5,
    orderIndex: 0,
    description: '',
    status: 'published',
    contentMarkdown:
        '# Hướng dẫn cũ\n**Chậm và đều**\n<script>unsafe()</script>',
    content: legacy ? null : LessonContent.fromJson(publishedContent()));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
      'Resetting inline practice saves each run with a fresh UUID and per-run counters',
      (tester) async {
    final sessions = <Map<String, dynamic>>[];
    final persistence = ProgressService((method, path, uid, body) async {
      if (method == 'GET') return [];
      if (path.endsWith('practice-sessions')) sessions.add(Map.from(body!));
      return {'credited_ms': 0};
    }, PreferencesProgressQueue());
    await persistence.switchUser('user');
    final model = LessonModel(
        id: 'lesson',
        title: 'Practice retry',
        topic: 'chords',
        level: 'basic',
        durationMinutes: 1,
        orderIndex: 0,
        description: '',
        status: 'published',
        content: const LessonContent(version: 1, blocks: [
          PracticeLessonBlock(
              'practice', 0, 'Manual practice', 60, ['C', 'G'], 100, '')
        ]));
    await tester.pumpWidget(ProviderScope(
        overrides: [progressServiceProvider.overrideWith((ref) => persistence)],
        child: MaterialApp(
            home: Scaffold(
                body:
                    InteractiveLessonPlayer(lesson: model, userId: 'user')))));
    Future<void> tap(String label) async {
      final f = find.text(label);
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> run() async {
      await tap('Bắt đầu');
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tap('Đã chuyển hợp âm thành công');
      await tap('Tạm dừng');
      await tap('Xem kết quả');
    }

    await run();
    expect(sessions.length, 1);
    await tap('Quay lại bài học');
    await tap('Đặt lại');
    await run();
    expect(sessions.length, 2);
    expect(sessions[0]['operation_id'], isNot(sessions[1]['operation_id']));
    expect(sessions.map((s) => s['successful_changes']), [1, 1]);
    expect(sessions.every((s) => (s['elapsed_ms'] as int) > 0), true);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Practice Block opens Studio and accepts its in-session result',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const block =
        PracticeLessonBlock('practice', 0, 'Switch C G', 5, ['C', 'G'], 1, '');
    final model = LessonModel(
        id: 'l',
        title: 'Studio integration',
        topic: 'Chords',
        level: 'basic',
        durationMinutes: 1,
        orderIndex: 0,
        description: '',
        status: 'published',
        content: const LessonContent(version: 1, blocks: [block]));
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: Scaffold(
                body:
                    InteractiveLessonPlayer(lesson: model, userId: 'user')))));
    final open = find.text('Luyện chuyển hợp âm theo nhịp');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('Metronome Studio'), findsOneWidget);
    expect(find.text('C → G'), findsOneWidget);
    Navigator.of(tester.element(find.byType(MetronomeScreen))).pop(
        const PracticeSessionResult(
            sequence: ['C', 'G'],
            elapsedMilliseconds: 5000,
            expected: 2,
            successful: 1,
            beatsPerChord: 4,
            bpm: 90));
    await tester.pumpAndSettle();
    expect(find.text('Studio: 1/2 lượt · Bỏ lỡ: 1'), findsOneWidget);
    final summary = find.text('Xem kết quả');
    await tester.ensureVisible(summary);
    await tester.tap(summary);
    await tester.pumpAndSettle();
    expect(find.text('Đã hoàn thành 1/1 block'), findsOneWidget);
    expect(find.text('Thời gian luyện tập: 5 giây'), findsOneWidget);
    expect(find.text('Số lượt chuyển hợp âm: 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'learn route loads detail via JWT, retries access denial and never writes progress',
      (tester) async {
    final auth = FakeAuthService()..session = testSession();
    addTearDown(auth.dispose);
    final pending = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/lessons/lesson');
      expect(request.headers['Authorization'],
          'Bearer ${auth.session!.accessToken}');
      calls++;
      if (calls == 1) return pending.future;
      return http.Response(
          jsonEncode({
            'data': {
              'id': 'lesson',
              'title': 'Live contract',
              'topic': 'Chords',
              'level': 'basic',
              'duration_minutes': 5,
              'order_index': 0,
              'description': '',
              'status': 'published',
              'content': publishedContent(),
            }
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    addTearDown(client.close);
    final router = GoRouter(initialLocation: '/lessons/lesson/learn', routes: [
      GoRoute(
          path: '/lessons/:id/learn',
          builder: (_, state) =>
              LessonLearningScreen(id: state.pathParameters['id']!)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [
      authServiceProvider.overrideWithValue(auth),
      recoveryStoreProvider.overrideWithValue(MemoryRecoveryStore()),
      authRedirectProvider.overrideWithValue('http://localhost/'),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
      apiClientProvider.overrideWithValue(ApiClient(
          baseUrl: 'https://api.example.test',
          session: () => auth.session,
          transport: client)),
    ], child: MaterialApp.router(routerConfig: router)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending
        .complete(http.Response('{"error":{"code":"ACCOUNT_BLOCKED"}}', 403));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tài khoản đã bị khóa'), findsOneWidget);
    expect(find.byType(InteractiveLessonPlayer), findsNothing);
    await tester.tap(find.text('Thử lại bài học'));
    await tester.pumpAndSettle();
    expect(find.text('Tư thế tập'), findsOneWidget);
    expect(calls, 2);
    await tester.pumpWidget(const SizedBox());
  });

  test('monotonic practice clock: pause/resume, delayed tick, cap and reset',
      () {
    var time = Duration.zero;
    final block = PracticeLessonBlock('p', 0, 'Practice', 5, ['C', 'G'], 2, '');
    final session = LessonSession('lesson', [block], now: () => time);
    final p = session.practices['p']!;
    p.confirmChange();
    expect(p.changes, 0);
    p.start();
    time += const Duration(milliseconds: 1500);
    expect(p.remainingSeconds, 4);
    p.confirmChange();
    expect(p.currentChord, 'G');
    expect(p.nextChord, 'C');
    p.pause();
    time += const Duration(minutes: 1);
    expect(p.elapsed.inMilliseconds, 1500);
    p.start();
    p.confirmChange();
    time += const Duration(seconds: 20);
    expect(p.remainingSeconds, 0);
    expect(p.running, false);
    expect(p.complete, true);
    expect(session.result.practiceMilliseconds, 5000);
    expect(session.result.chordChanges, 2);
    expect(session.result.completedBlockIds, {'p'});
    expect(session.result.toJson()['version'], 1);
    p.confirmChange();
    expect(p.changes, 2);
    p.reset();
    expect(p.remainingSeconds, 5);
    expect(session.result.completedBlockIds, isEmpty);
    expect(p.changes, 0);
    expect(session.result.practiceMilliseconds, 5000);
    expect(session.result.chordChanges, 2);
  });

  testWidgets(
      'five blocks, private image retry, chord data, quiz and practice survive navigation/rebuild',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = testSession();
    var imageCalls = 0;
    final client = MockClient((request) async {
      expect(request.url.path,
          '/api/v1/media/88888888-8888-4888-8888-888888888888/content');
      expect(request.headers['Authorization'], 'Bearer ${session.accessToken}');
      imageCalls++;
      if (imageCalls == 1) {
        return http.Response('{"error":{"code":"MEDIA_UNAVAILABLE"}}', 503);
      }
      return http.Response.bytes(
          base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j8ioAAAAASUVORK5CYII='),
          200,
          headers: {'content-type': 'image/png'});
    });
    addTearDown(client.close);
    Widget app() => ProviderScope(
            overrides: [
              apiClientProvider.overrideWithValue(ApiClient(
                  baseUrl: 'https://api.example.test',
                  session: () => session,
                  transport: client))
            ],
            child: MaterialApp(
                home: Scaffold(
                    body: InteractiveLessonPlayer(
                        lesson: lesson(), userId: session.user.id))));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final finder = find.text(label);
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    expect(find.text('Tư thế tập'), findsOneWidget);
    await tap('Bước tiếp theo');
    expect(find.text('Cách đặt tay'), findsOneWidget);
    expect(find.text('Giữ cổ tay thoải mái.'), findsOneWidget);
    await tap('Tải lại ảnh');
    expect(imageCalls, 2);
    expect(find.byType(Image), findsOneWidget);
    await tap('Bước tiếp theo');
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<ChordDiagramPainter>()
        .single;
    expect(painter.positions, [-1, 3, 2, 0, 1, 0]);
    expect(painter.fingers, [0, 3, 2, 0, 1, 0]);
    expect(painter.baseFret, 1);
    await tap('Bước tiếp theo');
    await tap('Dây 5');
    expect(find.text('Đã trả lời'), findsOneWidget);
    expect(find.textContaining('PRIVATE_EXPLANATION'), findsNothing);
    await tap('Bước tiếp theo');
    await tap('Bắt đầu');
    await tester.pump(const Duration(seconds: 2));
    await tap('Đã chuyển hợp âm thành công');
    expect(find.text('Đã chuyển: 1/10'), findsOneWidget);
    await tap('Tạm dừng');
    expect(find.text('Tiếp tục'), findsOneWidget);
    await tap('Tiếp tục');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Tiếp tục'), findsOneWidget);
    await tap('Quay lại');
    expect(find.text('Đã trả lời'), findsOneWidget);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Đã trả lời'), findsOneWidget);
    await tap('Bước tiếp theo');
    expect(find.text('Đã chuyển: 1/10'), findsOneWidget);
    expect(find.text('Tiếp tục'), findsOneWidget);
    await tap('Đặt lại');
    expect(find.text('Đã chuyển: 0/10'), findsOneWidget);
    expect(find.text('Bắt đầu'), findsOneWidget);
    await tap('Xem kết quả');
    expect(find.text('Quiz đã trả lời: 1'), findsOneWidget);
    expect(find.text('Số lượt chuyển hợp âm: 1'), findsOneWidget);
    expect(find.text('Đã hoàn thành 4/5 block'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'legacy Markdown renders safely and session resets for another user',
      (tester) async {
    final model = lesson(legacy: true);
    Widget app(String uid) => ProviderScope(
        child: MaterialApp(
            home: Scaffold(
                body: InteractiveLessonPlayer(lesson: model, userId: uid))));
    await tester.pumpWidget(app('first'));
    expect(find.text('Hướng dẫn cũ'), findsOneWidget);
    expect(find.text('<script>unsafe()</script>'), findsOneWidget);
    final next = find.text('Xem kết quả');
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Đã hoàn thành 1/1 block'), findsOneWidget);
    await tester.pumpWidget(app('second'));
    expect(find.text('Đã hoàn thành 0/1 block'), findsOneWidget);
    expect(find.text('Kết quả phiên học'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}

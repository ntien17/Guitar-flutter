import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:guitar_learning/app.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/core/platform/reminder_scheduler.dart';
import 'package:guitar_learning/core/router/app_router.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/features/reminders/services/reminder_coordinator.dart';
import 'package:guitar_learning/features/learning/screens/lesson_visuals.dart';
import 'support/fake_auth_service.dart';

void main() {
  Future<void> open(WidgetTester tester, String path,
      Future<http.Response> Function(http.Request) fetch) async {
    final auth = FakeAuthService()..session = testSession();
    final client = MockClient(fetch);
    addTearDown(auth.dispose);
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
    ProviderScope.containerOf(tester.element(find.byType(GuitarLearningApp)))
        .read(appRouterProvider)
        .go(path);
    await tester.pumpAndSettle();
  }

  http.Response json(dynamic data) =>
      http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
  dynamic overview = {
    'completed_lessons': 0,
    'practice_minutes': 0,
    'average_score': 0,
    'recommended': [],
    'recent_practice': []
  };
  testWidgets('interactive lesson keeps completion in session on narrow screen',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var detailReads = 0;
    SharedPreferences.setMockInitialValues({});
    final checkpoints = <List<dynamic>>[];
    await open(tester, '/lessons/11111111-1111-4111-8111-111111111111/learn',
        (r) async {
      if (r.url.path.endsWith('/overview')) return json(overview);
      if (r.url.path == '/api/v1/progress/clock') return json({});
      if (r.url.path ==
          '/api/v1/progress/lessons/11111111-1111-4111-8111-111111111111') {
        if (r.method == 'GET') return json([]);
        expect(r.method, 'PUT');
        checkpoints.add(jsonDecode(r.body)['completed_block_ids'] as List);
        return json({'credited_ms': 0});
      }
      if (r.url.path ==
          '/api/v1/lessons/11111111-1111-4111-8111-111111111111') {
        detailReads++;
        return json({
          'id': '11111111-1111-4111-8111-111111111111',
          'title': 'Two steps',
          'topic': 'Chords',
          'level': 'basic',
          'duration_minutes': 5,
          'order_index': 0,
          'description': '',
          'status': 'published',
          'content': {
            'version': 1,
            'blocks': [
              {
                'id': 'first',
                'type': 'text',
                'order': 0,
                'data': {'title': 'First', 'text': 'Play C slowly'}
              },
              {
                'id': 'second',
                'type': 'text',
                'order': 1,
                'data': {'title': 'Second', 'text': 'Play G slowly'}
              }
            ]
          }
        });
      }
      return json([]);
    });
    expect(find.text('Play C slowly'), findsOneWidget);
    await tester.ensureVisible(find.text('Bước tiếp theo'));
    await tester.tap(find.text('Bước tiếp theo'));
    await tester.pumpAndSettle();
    expect(detailReads, 1);
    expect(find.text('Play G slowly'), findsOneWidget);
    await tester.ensureVisible(find.text('Xem kết quả'));
    await tester.tap(find.text('Xem kết quả'));
    await tester.pumpAndSettle();
    expect(checkpoints.last, ['first', 'second']);
    expect(find.text('Kết quả phiên học'), findsOneWidget);
    expect(find.text('Đã hoàn thành 2/2 block'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'quiz submits an answer with idempotency ID and renders server result without sending a score',
      (tester) async {
    Map<String, dynamic>? submitted;
    await open(tester, '/exercises', (r) async {
      if (r.url.path.endsWith('/overview')) return json(overview);
      if (r.method == 'POST') {
        submitted = jsonDecode(r.body);
        return json({
          'is_correct': false,
          'score': 0,
          'correct_answer': 'C',
          'explanation': 'C major'
        });
      }
      return json([
        {
          'id': '22222222-2222-4222-8222-222222222222',
          'question_text': 'Choose C',
          'options': ['C', 'D'],
          'audio_url': null
        }
      ]);
    });
    await tester.tap(find.text('D'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Kiểm tra đáp án'));
    await tester.tap(find.text('Kiểm tra đáp án'));
    await tester.pumpAndSettle();
    expect(submitted!['answer'], 'D');
    expect(submitted!['request_id'], matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(submitted!.containsKey('score'), isFalse);
    expect(find.text('Đáp án: C'), findsOneWidget);
    expect(find.text('C major'), findsOneWidget);
    await tester.ensureVisible(find.text('Xem kết quả'));
    await tester.tap(find.text('Xem kết quả'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0/1 câu đúng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'guided chord practice selects API chords, starts a configured session and saves unscored time',
      (tester) async {
    const first = '33333333-3333-4333-8333-333333333333',
        second = '44444444-4444-4444-8444-444444444444';
    dynamic active;
    Map<String, dynamic>? submitted;
    var finished = false;
    await open(tester, '/practice/chords', (r) async {
      if (r.url.path.endsWith('/overview')) return json(overview);
      if (r.url.path.endsWith('/chords')) {
        return json([
          {
            'id': first,
            'name': 'C',
            'positions': [-1, 3, 2, 0, 1, 0],
            'base_fret': 1
          },
          {
            'id': second,
            'name': 'G',
            'positions': [3, 2, 0, 0, 0, 3],
            'base_fret': 1
          }
        ]);
      }
      if (r.url.path.endsWith('/active')) return json(active);
      if (r.url.path.endsWith('/start')) {
        submitted = jsonDecode(r.body);
        active = {
          'id': '55555555-5555-4555-8555-555555555555',
          'practiced_at': DateTime.now()
              .subtract(const Duration(seconds: 9))
              .toIso8601String(),
          'practice_config': submitted!['practice_config']
        };
        return json(active);
      }
      if (r.url.path.endsWith('/finish')) {
        finished = true;
        final saved = {
          ...active as Map,
          'duration_seconds': 9,
          'score_percent': 0
        };
        active = null;
        return json(saved);
      }
      return json([]);
    });
    await tester.tap(find.widgetWithText(FilterChip, 'C'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'G'));
    await tester.pump();
    await tester.ensureVisible(find.text('Bắt đầu luyện tập'));
    await tester.tap(find.text('Bắt đầu luyện tập'));
    await tester.pumpAndSettle();
    expect(submitted!['practice_config']['chord_ids'], [first, second]);
    expect(submitted!.containsKey('score_percent'), isFalse);
    expect(find.text('Hợp âm tiếp: C'), findsOneWidget);
    await tester.ensureVisible(find.text('Kết thúc và lưu'));
    await tester.tap(find.text('Kết thúc và lưu'));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
    expect(find.text('9 giây luyện tập'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'fretboard follows API positions and exposes a completed sequence without fake audio grading',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: FretboardPractice({
      'title': 'Scale positions',
      'positions': [
        {'string': 5, 'fret': 3, 'label': 'C'},
        {'string': 5, 'fret': 5, 'label': 'D'}
      ]
    })))));
    await tester.tap(find.text('Nốt tiếp'));
    await tester.pump();
    expect(find.textContaining('Nốt 2/2: D'), findsOneWidget);
    await tester.tap(find.text('Đã luyện xong dãy nốt'));
    await tester.pump();
    expect(find.textContaining('Đã đi hết dãy nốt'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

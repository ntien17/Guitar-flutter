import 'dart:convert';
import 'dart:io';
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
import 'package:guitar_learning/features/reminders/services/reminder_coordinator.dart';
import 'package:guitar_learning/features/practice/screens/metronome_screen.dart';
import 'package:guitar_learning/features/chords/widgets/chord_lookup.dart';
import 'package:guitar_learning/features/chords/widgets/chord_diagram.dart';
import 'support/fake_auth_service.dart';

void main() {
  const id = '11111111-1111-4111-8111-111111111111';
  final c = {
    'id': id,
    'name': 'C',
    'level': 'basic',
    'positions': [-1, 3, 2, 0, 1, 0],
    'fingers': [0, 3, 2, 0, 1, 0],
    'base_fret': 1
  };
  final g = {
    ...c,
    'id': '22222222-2222-4222-8222-222222222222',
    'name': 'G',
    'positions': [3, 2, 0, 0, 0, 3],
    'fingers': [2, 1, 0, 0, 0, 3]
  };
  http.Response json(dynamic data) =>
      http.Response(jsonEncode({'data': data}), 200,
          headers: {'content-type': 'application/json'});
  Future<void> open(WidgetTester t, double width,
      {void Function(String)? onRead,
      bool emptyVoicing = false,
      bool previewVoicing = false,
      bool previewPublished = true,
      bool reviewAlternatives = false,
      bool fullLibrary = false}) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final auth = FakeAuthService()..session = testSession();
    addTearDown(auth.dispose);
    final client = MockClient((r) async {
      final path = r.url.path;
      onRead?.call(path);
      if (path.endsWith('/overview')) {
        return json({
          'completed_lessons': 0,
          'practice_minutes': 0,
          'average_score': 0,
          'recommended': [],
          'recent_practice': []
        });
      }
      if (path.endsWith('/chords') && fullLibrary) {
        final manifest = jsonDecode(
            File('supabase/review/data/stage7_2_chord_frets12.proposed.json')
                .readAsStringSync()) as Map<String, dynamic>;
        final canonical = (manifest['identities'] as List)
            .map((row) => {
                  ...c,
                  'id': row['id'],
                  'name': row['name'],
                  'positions': [],
                  'fingers': []
                })
            .toList();
        final snapshot = jsonDecode(
            File('supabase/review/data/stage7_3_hosted_chords.snapshot.json')
                .readAsStringSync()) as Map<String, dynamic>;
        canonical.add((snapshot['chords'] as List)
            .firstWhere((row) => row['row']['name'] == 'G/B')['row']);
        return json(canonical);
      }
      if (path.endsWith('/chords')) {
        return json(emptyVoicing
            ? [
                {
                  ...c,
                  'name': 'C9',
                  'positions': [],
                  'fingers': [],
                  if (previewVoicing)
                    'preview_voicing': {
                      'id': 'alternative',
                      'is_published': previewPublished,
                      'chord_id': id,
                      'frets': [-1, 3, 2, 3, 3, 3],
                      'fingers': [0, 1, 2, 3, 3, 3],
                      'base_fret': 1
                    }
                }
              ]
            : [c, g]);
      }
      if (path.contains('/chords/')) {
        final row = path.endsWith(id) ? c : g;
        return json({
          ...row,
          'voicings': emptyVoicing
              ? []
              : [
                  {
                    'id': 'legacy:${row['id']}',
                    'chord_id': row['id'],
                    'frets': row['positions'],
                    'fingers': row['fingers'],
                    'base_fret': 1,
                    'is_default': true
                  },
                  if (reviewAlternatives) ...[
                    {
                      'id': 'published-open',
                      'is_published': true,
                      'frets': c['positions'],
                      'fingers': c['fingers'],
                      'base_fret': 1
                    },
                    {
                      'id': 'published-barre',
                      'is_published': true,
                      'frets': [8, 10, 10, 9, 8, 8],
                      'fingers': [1, 3, 4, 2, 1, 1],
                      'base_fret': 8
                    },
                    {
                      'id': 'pending-review',
                      'is_published': false,
                      'status': 'NEEDS_REVIEW',
                      'frets': c['positions'],
                      'fingers': c['fingers'],
                      'base_fret': 1
                    }
                  ]
                ]
        });
      }
      if (path.contains('/songs/')) {
        return json({
          'id': path.split('/').last,
          'title': 'Fixture song',
          'artist': 'Test',
          'composer': 'Test',
          'original_key': 'C',
          'arrangement_key': 'C',
          'default_capo': 2,
          'content_raw': '[Verse 1]\n[C] Tôi học đàn [G] từng nhịp',
          'song_genres': [],
          'voicing_ids': []
        });
      }
      return json([]);
    });
    addTearDown(client.close);
    await t.pumpWidget(ProviderScope(overrides: [
      authServiceProvider.overrideWithValue(auth),
      recoveryStoreProvider.overrideWithValue(MemoryRecoveryStore()),
      authRedirectProvider.overrideWithValue('http://localhost/'),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
      reminderSchedulerProvider
          .overrideWithValue(const UnavailableReminderScheduler('Test')),
      apiClientProvider.overrideWithValue(ApiClient(
          baseUrl: 'https://api.example.test',
          session: () => auth.currentSession,
          transport: client))
    ], child: const GuitarLearningApp()));
    await t.pumpAndSettle();
  }

  testWidgets(
      'Unpublished preview is ignored and published alternatives can be switched',
      (t) async {
    await open(t, 390,
        emptyVoicing: true, previewVoicing: true, previewPublished: false);
    var router =
        ProviderScope.containerOf(t.element(find.byType(GuitarLearningApp)))
            .read(appRouterProvider);
    router.go('/chords');
    await t.pumpAndSettle();
    expect(find.text('Chưa có thế bấm được xác minh'), findsOneWidget);
    expect(
        t
            .widget<TextButton>(
                find.widgetWithText(TextButton, 'Chọn để luyện'))
            .onPressed,
        isNull);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    await open(t, 390, reviewAlternatives: true);
    router =
        ProviderScope.containerOf(t.element(find.byType(GuitarLearningApp)))
            .read(appRouterProvider);
    router.go('/chords');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Chi tiết / thế bấm khác').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Chi tiết / thế bấm khác').first);
    await t.pumpAndSettle();
    final dropdown = t.widget<DropdownButtonFormField<int>>(find.descendant(
        of: find.byType(ChordLookup),
        matching: find.byType(DropdownButtonFormField<int>)));
    final button = t.widget<DropdownButton<int>>(find.descendant(
        of: find.byType(ChordLookup),
        matching: find.byType(DropdownButton<int>)));
    expect(button.items!.length, 3);
    dropdown.onChanged!(2);
    await t.pumpAndSettle();
    final diagram = t.widget<ChordDiagram>(find.descendant(
        of: find.byType(ChordLookup), matching: find.byType(ChordDiagram)));
    expect(diagram.voicing.baseFret, 8);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Library can select a real alternative preview when the legacy default is empty',
      (t) async {
    await open(t, 390, emptyVoicing: true, previewVoicing: true);
    final router =
        ProviderScope.containerOf(t.element(find.byType(GuitarLearningApp)))
            .read(appRouterProvider);
    router.go('/chords');
    await t.pumpAndSettle();
    expect(find.text('Chưa có thế bấm được xác minh'), findsNothing);
    expect(
        t
            .widget<TextButton>(
                find.widgetWithText(TextButton, 'Chọn để luyện'))
            .onPressed,
        isNotNull);
    expect(t.takeException(), isNull);
  });
  testWidgets('All 181 API identities including legacy G/B remain searchable',
      (t) async {
    await open(t, 390, fullLibrary: true);
    final router =
        ProviderScope.containerOf(t.element(find.byType(GuitarLearningApp)))
            .read(appRouterProvider);
    router.go('/chords');
    await t.pumpAndSettle();
    expect(find.text('Chi tiết / thế bấm khác').evaluate().length,
        inInclusiveRange(1, 180));
    await t.enterText(
        find.widgetWithText(TextField, 'Tìm hợp âm (A# hoặc Bb)'), 'Db9');
    await t.pumpAndSettle();
    expect(find.text('C#9'), findsOneWidget);
    expect(find.text('Chi tiết / thế bấm khác'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Identity with no verified voicing is visible and cannot enter practice',
      (t) async {
    await open(t, 390, emptyVoicing: true);
    final router =
        ProviderScope.containerOf(t.element(find.byType(GuitarLearningApp)))
            .read(appRouterProvider);
    router.go('/chords');
    await t.pumpAndSettle();
    expect(find.text('Chưa có thế bấm được xác minh'), findsOneWidget);
    expect(
        t
            .widget<TextButton>(
                find.widgetWithText(TextButton, 'Chọn để luyện'))
            .onPressed,
        isNull);
    await t.ensureVisible(find.text('Chi tiết / thế bấm khác'));
    await t.pumpAndSettle();
    await t.tap(find.text('Chi tiết / thế bấm khác'));
    await t.pumpAndSettle();
    expect(find.text('Chưa có thế bấm được xác minh'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Selected chord order and timing reach the existing Practice Studio',
      (t) async {
    await open(t, 390);
    final router =
        ProviderScope.containerOf(t.element(find.byType(GuitarLearningApp)))
            .read(appRouterProvider);
    router.go('/chords');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Chọn để luyện').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Chọn để luyện').first);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Chọn để luyện').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Chọn để luyện').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.byTooltip('Đưa lên').last);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Đưa lên').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Bắt đầu luyện tập'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bắt đầu luyện tập'));
    await t.pumpAndSettle();
    final studio = t.widget<MetronomeScreen>(find.byType(MetronomeScreen));
    expect(studio.initialSequence, ['G', 'C']);
    expect(studio.initialBpm, 60);
    expect(studio.initialBeatsPerChord, 4);
    expect(studio.diagrams.map((v) => v.name), ['G', 'C']);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'Chord refresh reloads real API data instead of retaining cached library',
      (t) async {
    var reads = 0;
    await open(t, 390, onRead: (path) {
      if (path.endsWith('/chords')) reads++;
    });
    final router =
        ProviderScope.containerOf(t.element(find.byType(GuitarLearningApp)))
            .read(appRouterProvider);
    router.go('/chords');
    await t.pumpAndSettle();
    final before = reads;
    await t.tap(find.text('Làm mới thư viện'));
    await t.pumpAndSettle();
    expect(reads, before + 1);
    expect(t.takeException(), isNull);
  });
  for (final width in [360.0, 390.0, 768.0, 1200.0]) {
    testWidgets(
        'Chord library and song detail responsive at $width; transpose/reset stays local',
        (t) async {
      await open(t, width);
      final router =
          ProviderScope.containerOf(t.element(find.byType(GuitarLearningApp)))
              .read(appRouterProvider);
      router.go('/chords');
      await t.pumpAndSettle();
      expect(find.text('Thư viện hợp âm'), findsWidgets);
      expect(t.takeException(), isNull);
      router.go('/songs/$id');
      await t.pumpAndSettle();
      expect(find.text('Tone đang hiển thị: C'), findsOneWidget);
      await t.ensureVisible(find.text('+1 nửa cung'));
      await t.tap(find.text('+1 nửa cung'));
      await t.pumpAndSettle();
      await t.tap(find.text('+1 nửa cung'));
      await t.pumpAndSettle();
      expect(find.text('Tone đang hiển thị: D'), findsOneWidget);
      expect(find.textContaining('Capo 2'), findsOneWidget);
      await t.ensureVisible(find.text('Hợp âm guitar sử dụng'));
      await t.tap(find.text('Hợp âm guitar sử dụng'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      router.go('/songs/33333333-3333-4333-8333-333333333333');
      await t.pumpAndSettle();
      expect(find.text('Tone đang hiển thị: C'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}

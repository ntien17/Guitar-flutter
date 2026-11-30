import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:guitar_learning/core/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/features/progress/services/progress_service.dart';
import 'package:guitar_learning/features/progress/screens/progress_stats_screen.dart';
import 'support/fake_auth_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final width in [360.0, 390.0, 768.0, 1200.0]) {
    testWidgets(
        'Server dashboard and manual history fit $width with pending sync separate',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final auth = FakeAuthService()..session = testSession();
      addTearDown(auth.dispose);
      final service = ProgressService(
          (m, p, u, b) async => null, PreferencesProgressQueue());
      await service.switchUser(auth.session!.user.id);
      service.state = ProgressSyncState.pending;
      final router = GoRouter(initialLocation: '/statistics', routes: [
        GoRoute(
            path: '/statistics',
            builder: (_, __) => const ProgressStatsScreen()),
        GoRoute(
            path: '/statistics/history',
            builder: (_, __) => const ProgressStatsScreen(historyOnly: true)),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(auth),
            recoveryStoreProvider.overrideWithValue(MemoryRecoveryStore()),
            authNativeLinksProvider.overrideWithValue(const Stream.empty()),
            progressServiceProvider.overrideWith((ref) => service),
            progressDashboardProvider.overrideWith((ref, key) async => {
                  'summary': {
                    'completed_lessons': 0,
                    'in_progress_lessons': 1,
                    'total_learning_ms': 60000,
                    'total_practice_ms': 0,
                    'practice_sessions': 1
                  },
                  'daily': [],
                  'lessons': [
                    {
                      'lesson_id': 'test-lesson',
                      'title': 'Bài đang học',
                      'is_completed': false,
                      'completed_block_ids': ['one'],
                      'total_blocks': 2,
                      'total_learning_ms': 60000
                    }
                  ],
                  'practice': [
                    {
                      'chord_sequence': ['C', 'G'],
                      'completed_at': '2026-11-15T01:00:00Z',
                      'credited_ms': 0,
                      'elapsed_ms': 60000,
                      'confirmation': 'manual',
                      'bpm': 60,
                      'beats_per_chord': 4,
                      'expected_changes': 3,
                      'successful_changes': 2,
                      'missed_changes': 1
                    }
                  ],
                }),
          ],
          child:
              MaterialApp.router(theme: AppTheme.light, routerConfig: router)));
      await tester.pumpAndSettle();
      expect(
          find.textContaining('Pending Sync được giữ riêng'), findsOneWidget);
      expect(find.textContaining('Server ghi nhận: 0.0 phút'), findsOneWidget);
      expect(find.textContaining('Đồng hồ local: 1.0 phút'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Xem tất cả lịch sử luyện tập'));
      await tester.tap(find.text('Xem tất cả lịch sử luyện tập'));
      await tester.pumpAndSettle();
      expect(find.text('Trang 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
      'Dashboard renders persisted KPIs, 7/30 days, empty history and retry',
      (tester) async {
    final auth = FakeAuthService()..session = testSession();
    addTearDown(auth.dispose);
    var fail = true;
    final paths = <String>[];
    final service = ProgressService((method, path, uid, body) async {
      paths.add(path);
      if (fail) {
        throw const ApiException('PROGRESS_SCHEMA_UNAVAILABLE', status: 503);
      }
      if (path.endsWith('summary')) {
        return {
          'completed_lessons': 2,
          'in_progress_lessons': 1,
          'total_learning_ms': 60000,
          'total_practice_ms': 120000,
          'practice_sessions': 3
        };
      }
      if (path.contains('/daily')) {
        return [
          {
            'date': '2026-11-14',
            'total_learning_ms': 60000,
            'total_practice_ms': 120000,
            'completed_lessons': 2,
            'practice_sessions': 3
          }
        ];
      }
      return [];
    }, PreferencesProgressQueue());
    await service.switchUser(auth.session!.user.id);
    await tester.pumpWidget(ProviderScope(overrides: [
      authServiceProvider.overrideWithValue(auth),
      recoveryStoreProvider.overrideWithValue(MemoryRecoveryStore()),
      authRedirectProvider.overrideWithValue('http://localhost/'),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
      progressServiceProvider.overrideWith((ref) => service),
    ], child: const MaterialApp(home: ProgressStatsScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Thử lại'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Đã hoàn thành'), findsOneWidget);
    expect(find.text('1.0 phút'), findsOneWidget);
    expect(find.text('2.0 phút'), findsOneWidget);
    final thirty = find.text('30 ngày');
    await tester.ensureVisible(thirty);
    await tester.tap(thirty);
    await tester.pumpAndSettle();
    expect(paths.any((p) => p.endsWith('days=30')), true);
    expect(find.text('Chưa có phiên luyện tập.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

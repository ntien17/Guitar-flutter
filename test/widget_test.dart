import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/app.dart';
import 'package:guitar_learning/core/router/app_router.dart';
import 'package:guitar_learning/core/network/learning_repository.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/core/platform/reminder_scheduler.dart';
import 'package:guitar_learning/features/reminders/services/reminder_coordinator.dart';
import 'support/fake_auth_service.dart';

foundationAuthOverrides() => [
      reminderSchedulerProvider
          .overrideWithValue(const UnavailableReminderScheduler('Test')),
      authServiceProvider.overrideWith((ref) {
        final service = FakeAuthService()..session = testSession();
        ref.onDispose(service.dispose);
        return service;
      }),
      recoveryStoreProvider.overrideWith((ref) => MemoryRecoveryStore()),
      authRedirectProvider.overrideWithValue('http://localhost:7357/'),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
      // Only test fixtures. Production repositories always call the REST API.
      learningDataProvider.overrideWith((ref, key) async {
        if (key.path == '/me/overview' || key.path == '/me/progress') {
          return {
            'total_lessons': 0,
            'completed_lessons': 0,
            'practice_minutes': 0,
            'average_score': 0,
            'lessons': [],
            'attempts': [],
            'practice': [],
            'recommended': [],
            'recent_practice': []
          };
        }
        if (key.path == '/me/practice/active') return null;
        return [];
      }),
    ];
void main() {
  testWidgets('Home uses real-data states without preview or sample progress',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
        overrides: foundationAuthOverrides(),
        child: const GuitarLearningApp()));
    await tester.pumpAndSettle();
    expect(find.text('Guitar Learning'), findsOneWidget);
    expect(find.textContaining('BẢN XEM TRƯỚC'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'All learning and practice routes have real screens and safe back navigation',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
        overrides: foundationAuthOverrides(),
        child: const GuitarLearningApp()));
    await tester.pumpAndSettle();
    final router = ProviderScope.containerOf(
            tester.element(find.byType(GuitarLearningApp)),
            listen: false)
        .read(appRouterProvider);
    for (final path in [
      '/chords',
      '/songs',
      '/exercises',
      '/practice',
      '/metronome',
      '/tuner',
      '/statistics'
    ]) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(find.textContaining('Sắp ra mắt'), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/explore');
    }
    router.go('/does-not-exist');
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy trang'), findsOneWidget);
    await tester.tap(find.text('Về trang chủ'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/');
    await tester.pumpWidget(const SizedBox());
  });
  for (final size in [
    const Size(320, 640),
    const Size(360, 800),
    const Size(390, 844),
    const Size(768, 1024),
    const Size(412, 915),
    const Size(1200, 900)
  ]) {
    testWidgets('Responsive navigation and content fit $size at 150% text',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(ProviderScope(
          overrides: foundationAuthOverrides(),
          child: const GuitarLearningApp()));
      await tester.pumpAndSettle();
      final nav = size.width >= 1000
          ? find.byKey(const Key('desktop-sidebar'))
          : find.byType(NavigationBar);
      expect(nav, findsOneWidget);
      for (final label in ['Khám phá', 'Yêu thích', 'Cá nhân', 'Trang chủ']) {
        await tester.tap(find.descendant(
            of: nav,
            matching: find.text(size.width >= 1000 && label == 'Khám phá'
                ? 'Lý thuyết'
                : label)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/app.dart';
import 'package:guitar_learning/app/navigation/design_frame.dart';
import 'package:guitar_learning/core/config/supabase_config.dart';
import 'package:guitar_learning/core/network/learning_repository.dart';
import 'package:guitar_learning/core/platform/reminder_scheduler.dart';
import 'package:guitar_learning/core/router/app_router.dart';
import 'package:guitar_learning/core/services/supabase_bootstrap.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/features/auth/screens/login_screen.dart';
import 'package:guitar_learning/features/reminders/services/reminder_coordinator.dart';

import 'support/fake_auth_service.dart';

List<Override> _overrides(FakeAuthService auth) => [
      reminderSchedulerProvider
          .overrideWithValue(const UnavailableReminderScheduler('Test')),
      authServiceProvider.overrideWith((ref) => auth),
      recoveryStoreProvider.overrideWith((ref) => MemoryRecoveryStore()),
      authRedirectProvider.overrideWithValue('http://localhost:8080/'),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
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
  testWidgets(
      'Router instance, Navigator GlobalKeys, tab switching and responsive layout stay unique without duplicate GlobalKey',
      (tester) async {
    final auth = FakeAuthService()..session = testSession();
    addTearDown(auth.dispose);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(auth),
      child: const GuitarLearningApp(),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(MaterialApp), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(GuitarLearningApp)),
      listen: false,
    );
    final initialRouter = container.read(appRouterProvider);

    // Switch through all shell branches on mobile layout.
    for (final path in ['/explore', '/favorites', '/profile', '/']) {
      initialRouter.go(path);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    // Switch between desktop and mobile layouts while on shell tabs.
    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    expect(find.byType(DesignFrame), findsOneWidget);
    expect(tester.takeException(), isNull);

    initialRouter.go('/explore');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(DesignFrame), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Triggering a parent rebuild must reuse the same GoRouter instance.
    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(auth),
      child: const GuitarLearningApp(key: ValueKey('rebuilt-app')),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      identical(
        initialRouter,
        ProviderScope.containerOf(
          tester.element(find.byType(GuitarLearningApp)),
          listen: false,
        ).read(appRouterProvider),
      ),
      isTrue,
    );
  });

  testWidgets(
      'Auth login and logout redirects keep root Navigator stable and render auth screens outside AppShell',
      (tester) async {
    final auth = FakeAuthService();
    addTearDown(auth.dispose);

    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(ProviderScope(
      overrides: _overrides(auth),
      child: const GuitarLearningApp(),
    ));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(GuitarLearningApp)),
      listen: false,
    );
    final router = container.read(appRouterProvider);

    // Protected route while signed out redirects to /login on root Navigator.
    router.go('/favorites');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(DesignFrame), findsNothing);
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(router.routeInformationProvider.value.uri.queryParameters['next'],
        '/favorites');

    // Sign in and verify redirect back to /favorites without recreating router.
    await container
        .read(authControllerProvider.notifier)
        .login('user@example.com', 'password123');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(identical(router, container.read(appRouterProvider)), isTrue);
    expect(router.routeInformationProvider.value.uri.path, '/favorites');

    // Sign out while on /favorites redirects cleanly back to /login.
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(identical(router, container.read(appRouterProvider)), isTrue);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  test(
      'Missing Supabase environment reports unavailable configuration explicitly',
      () async {
    final result = await const SupabaseBootstrap().initialize(
      const SupabaseConfig(url: ''),
    );
    expect(result.status, SupabaseStartupStatus.missingConfiguration);
    expect(result.client, isNull);
    expect(
      result.message,
      'Dịch vụ tài khoản chưa được cấu hình. Nội dung công khai vẫn truy cập được.',
    );
  });
}

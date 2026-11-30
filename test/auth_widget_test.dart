import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:guitar_learning/app.dart';
import 'package:guitar_learning/core/router/app_router.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:guitar_learning/core/platform/reminder_scheduler.dart';
import 'package:guitar_learning/features/reminders/services/reminder_coordinator.dart';

import 'support/fake_auth_service.dart';

void main() {
  late FakeAuthService service;
  late ProviderContainer container;
  Uri? entry;
  setUp(() {
    service = FakeAuthService();
    entry = null;
    addTearDown(service.dispose);
  });
  Future<GoRouter> open(WidgetTester tester, String path) async {
    await tester.pumpWidget(ProviderScope(overrides: [
      reminderSchedulerProvider
          .overrideWithValue(const UnavailableReminderScheduler('Test')),
      authServiceProvider.overrideWithValue(service),
      recoveryStoreProvider.overrideWithValue(MemoryRecoveryStore()),
      authRedirectProvider.overrideWithValue('http://localhost:7357/'),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
      authEntryProvider.overrideWithValue(entry),
    ], child: const GuitarLearningApp()));
    container = ProviderScope.containerOf(
        tester.element(find.byType(GuitarLearningApp)),
        listen: false);
    await tester.pumpAndSettle();
    final router = container.read(appRouterProvider);
    router.go(path);
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> loginFields(WidgetTester tester) async {
    await tester.enterText(
        find.byKey(const Key('auth-email')), 'test@example.invalid');
    await tester.enterText(
        find.byKey(const Key('auth-password')), 'test-password');
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
  }

  testWidgets('Compact login has one navigation layer and fits large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, '/login');
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byKey(const Key('desktop-sidebar')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    expect(tester.getSize(find.byKey(const Key('auth-submit'))).height,
        greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Protected deep link returns to destination after successful login',
      (tester) async {
    final router = await open(tester, '/favorites');
    expect(router.routeInformationProvider.value.uri.path, '/login');
    await loginFields(tester);
    expect(router.routeInformationProvider.value.uri.path, '/favorites');
    expect(service.logins, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'Invalid form never calls auth backend; backend failure stays on login',
      (tester) async {
    final router = await open(tester, '/login');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pump();
    expect(find.text('Vui lòng nhập email hợp lệ.'), findsOneWidget);
    expect(service.logins, 0);
    service.failure =
        const AuthException('private', code: 'invalid_credentials');
    await loginFields(tester);
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/login');
  });
  testWidgets('Registration checks confirmation and shows neutral email notice',
      (tester) async {
    await open(tester, '/register');
    await tester.enterText(
        find.byKey(const Key('auth-email')), 'test@example.invalid');
    await tester.enterText(
        find.byKey(const Key('auth-password')), 'test-password');
    await tester.enterText(find.byKey(const Key('auth-confirm')), 'different');
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pump();
    expect(service.registrations, 0);
    await tester.enterText(
        find.byKey(const Key('auth-confirm')), 'test-password');
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(service.registrations, 1);
    expect(find.textContaining('kiểm tra hộp thư'), findsOneWidget);
  });
  testWidgets('Forgot password submits email and shows no account enumeration',
      (tester) async {
    await open(tester, '/forgot-password');
    await tester.enterText(
        find.byKey(const Key('auth-email')), 'test@example.invalid');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(service.recoveries, 1);
    expect(find.textContaining('Nếu email có tài khoản'), findsOneWidget);
  });
  testWidgets('Logout guards browser navigation back to protected routes',
      (tester) async {
    service.session = testSession();
    final router = await open(tester, '/profile');
    await tester.ensureVisible(find.text('Đăng xuất'));
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận đăng xuất'));
    await tester.pumpAndSettle();
    router.go('/favorites');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');
  });
  testWidgets('Token refresh keeps the same router and public page',
      (tester) async {
    service.session = testSession();
    final router = await open(tester, '/explore');
    service.emit(AuthChangeEvent.tokenRefreshed, testSession());
    await tester.pumpAndSettle();
    expect(container.read(appRouterProvider), same(router));
    expect(router.routeInformationProvider.value.uri.path, '/explore');
  });
  testWidgets(
      'Forward/back route information is rechecked by guard after logout',
      (tester) async {
    service.session = testSession();
    final router = await open(tester, '/favorites');
    // RouteInformation models URL changes delivered by browser history.
    service.emit(AuthChangeEvent.signedOut, null);
    await tester.pumpAndSettle();
    router.routeInformationProvider.didPushRouteInformation(
        RouteInformation(uri: Uri.parse('/favorites')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');
    router.routeInformationProvider
        .didPushRouteInformation(RouteInformation(uri: Uri.parse('/explore')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/explore');
  });
  testWidgets(
      'Recovery callback opens new-password form and completes to login',
      (tester) async {
    entry = Uri.parse('http://localhost:7357/?code=recovery-fixture');
    service.recoveryExchange = true;
    final router = await open(tester, '/reset-password');
    expect(router.routeInformationProvider.value.uri.path, '/reset-password');
    await tester.enterText(
        find.byKey(const Key('auth-password')), 'new-password');
    await tester.enterText(
        find.byKey(const Key('auth-confirm')), 'new-password');
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(service.passwordUpdates, 1);
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(find.textContaining('Mật khẩu đã được cập nhật'), findsOneWidget);
  });

  testWidgets('Expired callback shows a sanitized error page with retry links',
      (tester) async {
    entry = Uri.parse('http://localhost:7357/?code=expired-private-code');
    service.failure = const AuthException('raw-secret-failure');
    await open(tester, '/auth/callback');
    expect(find.textContaining('Liên kết không hợp lệ'), findsOneWidget);
    expect(find.textContaining('raw-secret-failure'), findsNothing);
    expect(find.text('Yêu cầu khôi phục mới'), findsOneWidget);
  });

  for (final size in [const Size(320, 640), const Size(1200, 900)]) {
    testWidgets('Auth forms fit $size with 150 percent text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final router = await open(tester, '/login');
      for (final path in [
        '/login',
        '/register',
        '/forgot-password',
        '/auth/callback'
      ]) {
        router.go(path);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}

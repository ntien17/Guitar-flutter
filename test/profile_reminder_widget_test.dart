import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:go_router/go_router.dart';
import 'package:guitar_learning/app.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/core/platform/reminder_scheduler.dart';
import 'package:guitar_learning/core/router/app_router.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/features/reminders/services/reminder_coordinator.dart';
import 'support/fake_auth_service.dart';

void main() {
  late FakeAuthService auth;
  late Map<String, dynamic>? profile;
  late Map<String, dynamic> reminder;
  var fail = false;
  Completer<http.Response>? pending;
  setUp(() {
    auth = FakeAuthService()..session = testSession();
    profile = {
      'id': auth.session!.user.id,
      'full_name': 'API learner',
      'level': 'basic'
    };
    reminder = {
      'user_id': auth.session!.user.id,
      'is_enabled': true,
      'reminder_time': '20:00',
      'days_of_week': [1, 2, 3, 4, 5]
    };
    fail = false;
    pending = null;
    addTearDown(auth.dispose);
  });

  Future<GoRouter> open(WidgetTester tester, String path,
      {bool settle = true}) async {
    final transport = MockClient((request) async {
      if (pending != null) return pending!.future;
      if (fail) {
        return http.Response('{"error":{"code":"DATA_UNAVAILABLE"}}', 503);
      }
      if (request.url.path.endsWith('/reminders')) {
        if (request.method == 'PATCH') {
          reminder.addAll(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return http.Response(
            jsonEncode({
              'data': reminder,
              'meta': {'persisted': true}
            }),
            200);
      }
      if (request.method == 'PATCH') {
        profile!.addAll(jsonDecode(request.body) as Map<String, dynamic>);
      }
      return http.Response(jsonEncode({'data': profile}), 200);
    });
    addTearDown(transport.close);
    await tester.pumpWidget(ProviderScope(overrides: [
      authServiceProvider.overrideWithValue(auth),
      recoveryStoreProvider.overrideWithValue(MemoryRecoveryStore()),
      authRedirectProvider.overrideWithValue('http://localhost:7357/'),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
      apiClientProvider.overrideWithValue(ApiClient(
          baseUrl: 'https://api.example.test',
          session: () => auth.currentSession,
          transport: transport)),
      reminderSchedulerProvider
          .overrideWithValue(const UnavailableReminderScheduler('Test')),
    ], child: const GuitarLearningApp()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
        tester.element(find.byType(GuitarLearningApp)));
    final router = container.read(appRouterProvider);
    router.go(path);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    return router;
  }

  testWidgets('Profile displays API name, edits and reloads persisted data',
      (tester) async {
    final router = await open(tester, '/profile');
    expect(find.text('API learner'), findsOneWidget);
    await tester.ensureVisible(find.text('Chỉnh sửa hồ sơ'));
    await tester.tap(find.text('Chỉnh sửa hồ sơ'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('profile-full-name')), 'Updated learner');
    await tester.ensureVisible(find.byKey(const Key('profile-save')));
    await tester.tap(find.byKey(const Key('profile-save')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/profile');
    expect(find.text('Updated learner'), findsOneWidget);
    await tester.ensureVisible(find.text('Tải lại hồ sơ'));
    await tester.tap(find.text('Tải lại hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Updated learner'), findsOneWidget);
  });

  testWidgets('Logout confirmation can cancel without ending the session',
      (tester) async {
    await open(tester, '/profile');
    await tester.ensureVisible(find.text('Đăng xuất'));
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.text('Đăng xuất tài khoản?'), findsOneWidget);
    await tester.tap(find.text('Ở lại'));
    await tester.pumpAndSettle();
    expect(auth.currentSession, isNotNull);
    expect(find.text('API learner'), findsOneWidget);
  });

  for (final width in [360.0, 390.0, 768.0, 1200.0]) {
    testWidgets('Profile and edit form fit $width with large text',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, '/profile');
      await tester.ensureVisible(find.text('Chỉnh sửa hồ sơ'));
      await tester.tap(find.text('Chỉnh sửa hồ sơ'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('profile-save')));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Reminders save, reload and direct-link Back has safe fallback',
      (tester) async {
    final router = await open(tester, '/reminders');
    expect(find.text('20:00'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('reminder-time')), '21:30');
    await tester.ensureVisible(find.byKey(const Key('reminder-save')));
    await tester.tap(find.byKey(const Key('reminder-save')));
    await tester.pumpAndSettle();
    expect(reminder['reminder_time'], '21:30');
    expect(find.text('Đã lưu nhắc nhở.'), findsOneWidget);
    await tester.ensureVisible(find.text('Tải lại cài đặt'));
    await tester.tap(find.text('Tải lại cài đặt'));
    await tester.pumpAndSettle();
    expect(find.text('21:30'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/profile');
  });

  testWidgets('Profile error supports retry and explicit empty state',
      (tester) async {
    fail = true;
    await open(tester, '/profile');
    expect(find.textContaining('Dịch vụ đang chưa sẵn sàng'), findsOneWidget);
    fail = false;
    profile = null;
    await tester.ensureVisible(find.text('Tải lại hồ sơ'));
    await tester.tap(find.text('Tải lại hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có hồ sơ.'), findsOneWidget);
    expect(find.text('Chuẩn bị hồ sơ'), findsOneWidget);
  });

  testWidgets('Profile loading state resolves to API result', (tester) async {
    pending = Completer<http.Response>();
    await open(tester, '/profile', settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending!.complete(http.Response(jsonEncode({'data': profile}), 200));
    await tester.pumpAndSettle();
    expect(find.text('API learner'), findsOneWidget);
  });

  testWidgets(
      'Reminder validation blocks bad hours and error state allows retry',
      (tester) async {
    fail = true;
    await open(tester, '/reminders');
    expect(find.textContaining('Dịch vụ đang chưa sẵn sàng'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reminder-time')), '24:00');
    await tester.ensureVisible(find.byKey(const Key('reminder-save')));
    await tester.tap(find.byKey(const Key('reminder-save')));
    await tester.pumpAndSettle();
    expect(find.text('Giờ hợp lệ từ 00:00 đến 23:59.'), findsOneWidget);
    expect(reminder['reminder_time'], '20:00');
  });
}

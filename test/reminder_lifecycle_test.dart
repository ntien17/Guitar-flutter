import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/testing.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/core/platform/reminder_scheduler.dart';
import 'package:guitar_learning/features/reminders/models/reminder_config_model.dart';
import 'package:guitar_learning/features/reminders/services/reminder_service.dart';
import 'package:guitar_learning/features/reminders/services/reminder_coordinator.dart';
import 'package:guitar_learning/features/auth/presentation/auth_controller.dart';
import 'package:guitar_learning/features/reminders/services/reminder_lifecycle.dart';
import 'support/fake_auth_service.dart';

class FakeScheduler implements ReminderScheduler {
  final List<String> events = [];
  bool failCancel = false;
  @override
  bool get isSupported => true;
  @override
  String? get unavailableReason => null;
  @override
  Future<void> initialize() async {
    events.add('init');
  }

  @override
  Future<void> cancel() async {
    events.add('cancel');
    if (failCancel) throw StateError('Failed');
  }

  @override
  Future<void> scheduleWeeklyReminders(
      {required bool isEnabled,
      required TimeOfDay time,
      required List<int> daysOfWeek}) async {
    events.add('schedule:${time.hour}:${time.minute}:$isEnabled');
  }
}

ReminderConfigModel settings(String id, int hour) => ReminderConfigModel(
    userId: id, isEnabled: true, time: '$hour:00', days: const [1]);

class FakeReminders extends ReminderService {
  FakeReminders()
      : super(ApiClient(
            baseUrl: '',
            session: () => null,
            transport:
                MockClient((_) async => throw StateError('No network'))));
  final Map<String, Future<ReminderConfigModel>> responses = {};
  @override
  Future<ReminderConfigModel> get({required String userId}) async =>
      await (responses[userId] ?? Future.value(settings(userId, 20)));
}

void main() {
  test(
      'Auth listener cancels on external signout, switches accounts and ignores same-user refresh',
      () async {
    final auth = FakeAuthService()..session = testSession();
    final scheduler = FakeScheduler();
    final container = ProviderContainer(overrides: [
      authServiceProvider.overrideWithValue(auth),
      recoveryStoreProvider.overrideWithValue(MemoryRecoveryStore()),
      authNativeLinksProvider.overrideWithValue(const Stream.empty()),
      authRedirectProvider.overrideWithValue('http://localhost/'),
      reminderServiceProvider.overrideWithValue(FakeReminders()),
      reminderSchedulerProvider.overrideWithValue(scheduler),
    ]);
    final subscription =
        container.listen(reminderLifecycleProvider, (previous, next) {});
    addTearDown(subscription.close);
    addTearDown(container.dispose);
    addTearDown(auth.dispose);
    await Future<void>.delayed(Duration.zero);
    final coordinator = container.read(reminderCoordinatorProvider);
    await coordinator.switchUser(auth.session!.user.id);
    final beforeRefresh = scheduler.events.length;
    auth.emit(AuthChangeEvent.tokenRefreshed, testSession());
    await Future<void>.delayed(Duration.zero);
    expect(scheduler.events.length, beforeRefresh);
    auth.emit(AuthChangeEvent.signedOut, null);
    await coordinator.switchUser(null);
    expect(scheduler.events.last, 'cancel');
    final nextSession = testSession(id: '22222222-2222-4222-8222-222222222222');
    auth.emit(AuthChangeEvent.signedIn, nextSession);
    await coordinator.switchUser(nextSession.user.id);
    expect(scheduler.events.sublist(beforeRefresh),
        ['cancel', 'cancel', 'schedule:20:0:true']);
  });
  test('invalid legacy weekdays never reach native scheduling', () async {
    final scheduler = FakeScheduler();
    final service = FakeReminders();
    service.responses['A'] = Future.value(const ReminderConfigModel(
        userId: 'A', isEnabled: true, time: '20:00', days: [0]));
    final coordinator = ReminderCoordinator(service, scheduler);
    addTearDown(coordinator.dispose);
    await expectLater(coordinator.switchUser('A'), throwsFormatException);
    expect(scheduler.events.where((event) => event.startsWith('schedule')),
        isEmpty);
  });
  test('account changes cancel previous schedules before installing next user',
      () async {
    final scheduler = FakeScheduler();
    final service = FakeReminders();
    final coordinator = ReminderCoordinator(service, scheduler);
    addTearDown(coordinator.dispose);
    await coordinator.switchUser('A');
    await coordinator.switchUser('B');
    expect(scheduler.events, [
      'init',
      'cancel',
      'schedule:20:0:true',
      'cancel',
      'schedule:20:0:true'
    ]);
    await coordinator.switchUser(null);
    expect(scheduler.events.last, 'cancel');
    final count = scheduler.events.length;
    await coordinator.syncSaved('A', settings('A', 22));
    expect(scheduler.events.length, count);
  });

  test('late old-user response cannot schedule after account changes',
      () async {
    final scheduler = FakeScheduler();
    final service = FakeReminders();
    final pending = Completer<ReminderConfigModel>();
    service.responses['A'] = pending.future;
    final coordinator = ReminderCoordinator(service, scheduler);
    addTearDown(coordinator.dispose);
    final first = coordinator.switchUser('A');
    await Future<void>.delayed(Duration.zero);
    final second = coordinator.switchUser('B');
    pending.complete(settings('A', 22));
    await Future.wait([first, second]);
    expect(scheduler.events.where((event) => event.startsWith('schedule')),
        ['schedule:20:0:true']);
  });

  test('native failure remains retryable and does not poison logout cleanup',
      () async {
    final scheduler = FakeScheduler()..failCancel = true;
    final coordinator = ReminderCoordinator(FakeReminders(), scheduler);
    addTearDown(coordinator.dispose);
    await expectLater(coordinator.switchUser('A'), throwsStateError);
    expect(coordinator.problem, isNotNull);
    scheduler.failCancel = false;
    await coordinator.switchUser(null, force: true);
    expect(coordinator.problem, isNull);
    expect(scheduler.events.last, 'cancel');
  });

  test(
      'logout awaits cancellation and does not sign out when cancellation fails',
      () async {
    final service = FakeAuthService()..session = testSession();
    final pending = Completer<void>();
    final controller = AuthController(service,
        store: MemoryRecoveryStore(),
        redirectUrl: 'http://localhost/',
        beforeSignOut: () => pending.future);
    addTearDown(controller.dispose);
    addTearDown(service.dispose);
    await Future<void>.delayed(Duration.zero);
    final logout = controller.logout();
    expect(service.currentSession, isNotNull);
    pending.completeError(StateError('Native failure'));
    expect(await logout, isFalse);
    expect(service.currentSession, isNotNull);
  });
}

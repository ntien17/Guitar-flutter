import 'package:flutter/material.dart';

import '../../../core/platform/reminder_factory.dart';

/// Compatibility facade; the selected scheduler owns platform-specific code.
class NotificationService {
  static final _scheduler = createReminderScheduler();
  static get scheduler => _scheduler;
  static Future<void> cancel() => _scheduler.cancel();
  static bool get isSupported => _scheduler.isSupported;
  static String? get unavailableReason => _scheduler.unavailableReason;

  static Future<void> initialize() => _scheduler.initialize();

  static Future<void> scheduleWeeklyReminders({
    required bool isEnabled,
    required TimeOfDay time,
    required List<int> daysOfWeek,
  }) =>
      _scheduler.scheduleWeeklyReminders(
        isEnabled: isEnabled,
        time: time,
        daysOfWeek: daysOfWeek,
      );
}

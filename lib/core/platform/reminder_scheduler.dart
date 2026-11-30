import 'package:flutter/material.dart';

abstract interface class ReminderScheduler {
  bool get isSupported;
  String? get unavailableReason;
  Future<void> initialize();
  Future<void> cancel();
  Future<void> scheduleWeeklyReminders({
    required bool isEnabled,
    required TimeOfDay time,
    required List<int> daysOfWeek,
  });
}

class UnavailableReminderScheduler implements ReminderScheduler {
  const UnavailableReminderScheduler(this.unavailableReason);
  @override
  final String unavailableReason;
  @override
  bool get isSupported => false;
  @override
  Future<void> initialize() async => throw UnsupportedError(unavailableReason);
  @override
  Future<void> cancel() async {}
  @override
  Future<void> scheduleWeeklyReminders({
    required bool isEnabled,
    required TimeOfDay time,
    required List<int> daysOfWeek,
  }) async =>
      throw UnsupportedError(unavailableReason);
}

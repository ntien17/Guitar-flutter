// Native implementation, excluded from Web by conditional import.
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'package:flutter/foundation.dart';
import 'reminder_scheduler.dart';

ReminderScheduler createReminderScheduler() {
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    return NativeReminderScheduler();
  }
  return const UnavailableReminderScheduler(
      'Thông báo cục bộ chỉ được chuẩn bị cho Android và iOS.');
}

class NativeReminderScheduler implements ReminderScheduler {
  @override
  bool get isSupported => true;
  @override
  String? get unavailableReason => null;
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  @override
  Future<void> initialize() async {
    tz.initializeTimeZones();
    // MVP policy: reminders use Vietnam time, explicitly shown in Settings.
    tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
    );
  }

  @override
  Future<void> cancel() async {
    // Only the seven practice-reminder IDs belong to this feature.
    for (var day = 1; day <= 7; day++) {
      await _plugin.cancel(day);
    }
  }

  /// Đặt lịch nhắc theo danh sách ngày trong tuần (1 = Thứ 2 ... 7 = Chủ Nhật)
  @override
  Future<void> scheduleWeeklyReminders({
    required bool isEnabled,
    required TimeOfDay time,
    required List<int> daysOfWeek,
  }) async {
    if (daysOfWeek.any((day) => day < 1 || day > 7) ||
        daysOfWeek.toSet().length != daysOfWeek.length) {
      throw ArgumentError('Invalid reminder weekdays');
    }
    await cancel();
    if (!isEnabled || daysOfWeek.isEmpty) return;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null &&
        await android.requestNotificationsPermission() == false) {
      throw StateError('Notification permission denied');
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null &&
        await ios.requestPermissions(alert: true, badge: true, sound: true) ==
            false) {
      throw StateError('Notification permission denied');
    }

    for (final weekday in daysOfWeek) {
      final scheduledDate = _nextInstanceOfWeekday(weekday, time);
      await _plugin.zonedSchedule(
        weekday, // ID riêng cho từng thứ trong tuần
        'Đến giờ luyện Guitar rồi! 🎸',
        'Dành 15 phút luyện chuyển hợp âm và giữ nhịp mỗi ngày nhé.',
        scheduledDate,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'guitar_practice_channel',
            'Nhắc nhở luyện tập Guitar',
            importance: Importance.max,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  static tz.TZDateTime _nextInstanceOfWeekday(int weekday, TimeOfDay time) {
    final now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    while (scheduled.weekday != weekday || scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}

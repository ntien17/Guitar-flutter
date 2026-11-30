import 'reminder_scheduler.dart';

ReminderScheduler createReminderScheduler() =>
    const UnavailableReminderScheduler(
      'Thông báo nhắc luyện tập trên Web chưa được hỗ trợ. '
      'Lịch thông báo cục bộ dành cho Android và iOS.',
    );

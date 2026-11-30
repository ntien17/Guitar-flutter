import 'reminder_scheduler.dart';
import 'reminder_unsupported.dart' if (dart.library.io) 'reminder_native.dart'
    as platform;

ReminderScheduler createReminderScheduler() =>
    platform.createReminderScheduler();

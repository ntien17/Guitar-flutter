import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/platform/reminder_scheduler.dart';
import '../models/reminder_config_model.dart';
import 'notification_service.dart';
import 'reminder_service.dart';

final reminderSchedulerProvider =
    Provider<ReminderScheduler>((ref) => NotificationService.scheduler);
final reminderCoordinatorProvider = ChangeNotifierProvider<ReminderCoordinator>(
    (ref) => ReminderCoordinator(ref.watch(reminderServiceProvider),
        ref.watch(reminderSchedulerProvider)));

/// Serializes native work so a late response/save for A cannot schedule after
/// account B's cancellation. Failed work does not poison subsequent cleanup.
class ReminderCoordinator extends ChangeNotifier {
  ReminderCoordinator(this.service, this.scheduler);
  final ReminderService service;
  final ReminderScheduler scheduler;
  String? _owner;
  int _generation = 0;
  Future<void> _tail = Future.value();
  Future<void>? _initialized;
  String? problem;
  bool _disposed = false;

  Future<void> _enqueue(Future<void> Function() work) {
    final next = _tail.then((_) => work());
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<void> switchUser(String? userId, {bool force = false}) {
    if (!force && userId == _owner && _generation > 0) return _tail;
    _owner = userId;
    final version = ++_generation;
    return _enqueue(() async {
      try {
        if (!scheduler.isSupported) return;
        _initialized ??= scheduler.initialize();
        try {
          await _initialized;
        } catch (_) {
          _initialized = null;
          rethrow;
        }
        await scheduler.cancel();
        if (version == _generation) problem = null;
        if (version != _generation || userId == null) return;
        final config = await service.get(userId: userId);
        if (version != _generation || config.userId != userId) return;
        if (config.persisted) await _schedule(config);
        problem = null;
      } catch (_) {
        problem =
            'Chưa đồng bộ được lịch trên thiết bị. Hãy thử lại trong Nhắc nhở.';
        rethrow;
      } finally {
        if (!_disposed) notifyListeners();
      }
    });
  }

  Future<void> syncSaved(String userId, ReminderConfigModel config) =>
      _enqueue(() async {
        if (_owner != userId ||
            config.userId != userId ||
            !scheduler.isSupported) {
          return;
        }
        try {
          _initialized ??= scheduler.initialize();
          try {
            await _initialized;
          } catch (_) {
            _initialized = null;
            rethrow;
          }
          // switchUser updates owner synchronously even while initialization awaits.
          if (_owner != userId) return;
          await _schedule(config);
          problem = null;
        } catch (_) {
          problem =
              'Đã lưu trên máy chủ nhưng chưa đồng bộ được thông báo trên thiết bị.';
          rethrow;
        } finally {
          if (!_disposed) notifyListeners();
        }
      });

  Future<void> _schedule(ReminderConfigModel config) async {
    if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(config.time) ||
        config.days.any((day) => day < 1 || day > 7) ||
        config.days.toSet().length != config.days.length) {
      throw const FormatException('Invalid saved reminder settings');
    }
    final parts = config.time.split(':');
    await scheduler.scheduleWeeklyReminders(
        isEnabled: config.isEnabled,
        time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
        daysOfWeek: config.days);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

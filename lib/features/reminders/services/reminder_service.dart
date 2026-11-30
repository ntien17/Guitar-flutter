import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../models/reminder_config_model.dart';

final reminderServiceProvider = Provider<ReminderService>(
    (ref) => ReminderService(ref.watch(apiClientProvider)));
final ownReminderProvider = FutureProvider.autoDispose
    .family<ReminderConfigModel, String>((ref, userId) =>
        ref.watch(reminderServiceProvider).get(userId: userId));

class ReminderService {
  ReminderService(this.api);
  final ApiClient api;
  Future<ReminderConfigModel> get({required String userId}) async =>
      ReminderConfigModel.fromResponse(await api
          .request('GET', '/api/v1/me/reminders', expectedUserId: userId));
  Future<ReminderConfigModel> save(
          {required String userId,
          required bool enabled,
          required String time,
          required List<int> days}) async =>
      ReminderConfigModel.fromResponse(await api.request(
          'PATCH', '/api/v1/me/reminders',
          expectedUserId: userId,
          body: {
            'is_enabled': enabled,
            'reminder_time': time,
            'days_of_week': days,
          }));
}

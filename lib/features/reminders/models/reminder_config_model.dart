class ReminderConfigModel {
  const ReminderConfigModel(
      {required this.userId,
      required this.isEnabled,
      required this.time,
      required this.days,
      this.updatedAt,
      this.persisted = true});
  final String userId;
  // A legacy NULL is displayed as disabled; never assume consent from NULL.
  final bool isEnabled;
  final String time;
  final List<int> days;
  final DateTime? updatedAt;
  final bool persisted;

  factory ReminderConfigModel.fromResponse(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>;
    return ReminderConfigModel(
        userId: data['user_id'] as String,
        isEnabled: data['is_enabled'] == true,
        time: data['reminder_time'] as String,
        days:
            List<int>.unmodifiable((data['days_of_week'] as List).cast<int>()),
        updatedAt: data['updated_at'] == null
            ? null
            : DateTime.parse(data['updated_at'] as String),
        persisted: (json['meta'] as Map?)?['persisted'] == true);
  }
}

/// Read-only database mapping. Client write payloads must be allowlisted.
/// level is system-managed progress, not a user-editable assessment.
class UserProfileModel {
  const UserProfileModel({
    required this.id,
    required this.fullName,
    this.avatarUrl,
    this.level,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String fullName;
  final String? avatarUrl;
  final String? level;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory UserProfileModel.fromJson(Map<String, dynamic> json) =>
      UserProfileModel(
        id: json['id'] as String,
        fullName: json['full_name'] as String,
        avatarUrl: json['avatar_url'] as String?,
        level: json['level'] as String?,
        createdAt: _timestamp(json['created_at']),
        // Existing Development schema does not have this column yet.
        updatedAt: _timestamp(json['updated_at']),
      );

  static DateTime? _timestamp(Object? value) =>
      value == null ? null : DateTime.parse(value as String);
}

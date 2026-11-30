import 'lesson_content.dart';

class LessonModel {
  const LessonModel(
      {required this.id,
      required this.title,
      required this.topic,
      required this.level,
      required this.durationMinutes,
      required this.orderIndex,
      required this.description,
      required this.status,
      this.contentMarkdown = '',
      this.learningContent = const {},
      this.coverMediaId,
      this.thumbnailUrl,
      this.videoUrl,
      this.isLockedByDefault,
      this.createdAt,
      this.content});
  final String id, title, topic, level, description, status, contentMarkdown;
  final Map<String, dynamic> learningContent;
  final int durationMinutes, orderIndex;
  final String? coverMediaId, thumbnailUrl, videoUrl;
  final bool? isLockedByDefault;
  final DateTime? createdAt;
  final LessonContent? content;
  String get levelLabel => switch (level) {
        'basic' => 'Cơ bản',
        'intermediate' => 'Trung cấp',
        'advanced' => 'Nâng cao',
        _ => level,
      };
  factory LessonModel.fromJson(Map<String, dynamic> json) => LessonModel(
      id: json['id'] as String,
      title: json['title'] as String,
      topic: json['topic'] as String,
      level: json['level'] as String,
      durationMinutes: json['duration_minutes'] as int,
      orderIndex: json['order_index'] as int,
      description: json['description'] as String,
      status: json['status'] as String,
      content: json['content'] == null
          ? null
          : LessonContent.fromJson(
              Map<String, dynamic>.from(json['content'] as Map)),
      contentMarkdown: json['content_markdown'] as String? ?? '',
      learningContent:
          Map<String, dynamic>.from(json['learning_content'] as Map? ?? {}),
      coverMediaId: json['cover_media_id'] as String?,
      thumbnailUrl: json['thumbnail_url'] as String?,
      videoUrl: json['video_url'] as String?,
      isLockedByDefault: json['is_locked_by_default'] as bool?,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String));
}

class LessonPage {
  const LessonPage(
      {required this.lessons,
      required this.page,
      required this.pageSize,
      required this.total});
  final List<LessonModel> lessons;
  final int page, pageSize, total;
  bool get hasNext => page * pageSize < total;
}

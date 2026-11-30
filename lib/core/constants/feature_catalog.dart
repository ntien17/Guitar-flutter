import 'package:flutter/material.dart';

/// Presentation metadata only. No learning results or backend data.
class FeatureDestination {
  const FeatureDestination(
      this.path, this.title, this.description, this.icon, this.milestone);

  final String path;
  final String title;
  final String description;
  final IconData icon;
  final int milestone;
}

const featureDestinations = [
  FeatureDestination(
      '/lessons',
      'Bài học',
      'Lộ trình từ hợp âm cơ bản đến đệm hát nâng cao.',
      Icons.school_outlined,
      3),
  FeatureDestination('/chords', 'Thư viện hợp âm',
      'Tra cứu thế bấm và luyện chuyển hợp âm.', Icons.grid_view_rounded, 3),
  FeatureDestination(
      '/songs',
      'Bài hát',
      'Luyện đệm hát theo từng đoạn và nhịp điệu.',
      Icons.library_music_outlined,
      3),
  FeatureDestination('/metronome', 'Máy đếm nhịp',
      'Giữ nhịp đều đặn trong từng buổi luyện tập.', Icons.timer_outlined, 4),
  FeatureDestination(
      '/tuner',
      'Chỉnh dây',
      'Chuẩn bị âm thanh chuẩn trước khi bắt đầu.',
      Icons.graphic_eq_rounded,
      4),
  FeatureDestination('/exercises', 'Bài tập tương tác',
      'Luyện chuyển hợp âm và nhận biết thế bấm.', Icons.bolt_outlined, 5),
  FeatureDestination('/practice', 'Phiên luyện tập',
      'Dành thời gian cho cây đàn mỗi ngày.', Icons.play_circle_outline, 5),
  FeatureDestination(
      '/statistics',
      'Thống kê',
      'Theo dõi thời gian và tiến độ học tập của bạn.',
      Icons.bar_chart_rounded,
      6),
  FeatureDestination(
      '/reminders',
      'Nhắc nhở',
      'Xây dựng thói quen luyện tập đều đặn.',
      Icons.notifications_none_rounded,
      6),
];

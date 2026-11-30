import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/page_content.dart';
import '../widgets/course_banner.dart';
import '../../learning/widgets/lesson_card.dart';
import '../../learning/models/lesson_model.dart';
import '../widgets/feature_grid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/learning_repository.dart';
import '../../../core/network/api_client.dart';
import '../../../features/auth/presentation/auth_controller.dart';
import '../../../shared/widgets/learning_ui.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return PageContent(children: [
      Row(children: [
        Icon(Icons.music_note_rounded,
            color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
            child: Text('Guitar Learning',
                style: Theme.of(context).textTheme.titleMedium)),
        IconButton(
            tooltip: 'Cá nhân',
            onPressed: () => context.go('/profile'),
            icon: const Icon(Icons.account_circle_outlined)),
      ]),
      const SizedBox(height: 24),
      Text(
          auth.signedIn
              ? 'Chào mừng bạn trở lại 🎸'
              : 'Bắt đầu hành trình guitar',
          style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      const Text('Hôm nay, mình cùng luyện một giai điệu mới nhé.'),
      const SizedBox(height: 16),
      const CourseBanner(),
      const SizedBox(height: 20),
      if (auth.signedIn && auth.userId != null)
        ref
            .watch(learningDataProvider(
                (userId: auth.userId!, path: '/me/overview')))
            .when(
                loading: () => const LinearProgressIndicator(),
                error: (error, stack) => Card(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(children: [
                          Text(apiErrorMessage(error)),
                          TextButton(
                              onPressed: () => ref.invalidate(
                                      learningDataProvider((
                                    userId: auth.userId!,
                                    path: '/me/overview'
                                  ))),
                              child: const Text('Tải lại hành trình'))
                        ]))),
                data: (raw) {
                  final data = raw as Map<String, dynamic>;
                  final recommended = (data['recommended'] as List? ?? []);
                  final recent = (data['recent_practice'] as List? ?? []);
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionHeading('Hành trình của bạn',
                            action: 'Chi tiết',
                            onTap: () => context.push('/statistics')),
                        LayoutBuilder(builder: (context, constraints) {
                          final count = constraints.maxWidth < 500 ? 1 : 3;
                          final width =
                              (constraints.maxWidth - (count - 1) * 12) / count;
                          return Wrap(spacing: 12, runSpacing: 12, children: [
                            SizedBox(
                                width: width,
                                child: MetricCard(
                                    label: 'Bài đã học',
                                    value: '${data['completed_lessons'] ?? 0}',
                                    icon: Icons.school_outlined)),
                            SizedBox(
                                width: width,
                                child: MetricCard(
                                    label: 'Phút luyện tập',
                                    value: '${data['practice_minutes'] ?? 0}',
                                    icon: Icons.timer_outlined)),
                            SizedBox(
                                width: width,
                                child: MetricCard(
                                    label: 'Điểm trung bình',
                                    value: '${data['average_score'] ?? 0}%',
                                    icon: Icons.auto_awesome_outlined)),
                          ]);
                        }),
                        SectionHeading('Tiếp tục khám phá',
                            action: 'Tất cả',
                            onTap: () => context.push('/lessons')),
                        if (recommended.isEmpty)
                          const Text(
                              'Chưa có bài học được xuất bản. Hãy quay lại sau.'),
                        for (final lesson in recommended)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: LessonCard(
                                  lesson: LessonModel.fromJson({
                                    'topic': '',
                                    'order_index': 0,
                                    'description': '',
                                    'status': 'published',
                                    ...Map<String, dynamic>.from(lesson)
                                  }),
                                  userId: auth.userId!,
                                  onTap: () => context
                                      .push('/lessons/${lesson['id']}'))),
                        SectionHeading('Luyện tập gần đây',
                            action: 'Thống kê',
                            onTap: () => context.push('/statistics')),
                        if (recent.isEmpty)
                          const Text(
                              'Chưa có phiên luyện tập. Bắt đầu phiên đầu tiên hôm nay.'),
                        for (final run in recent.take(3))
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.history_rounded),
                              title: Text('${run['label'] ?? 'Luyện guitar'}'),
                              subtitle: Text(
                                  '${run['duration_seconds'] ?? 0} giây · ${run['created_at'] ?? ''}')),
                      ]);
                })
      else
        Card(
            child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Một nơi cho mọi bước tiến',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      const Text(
                          'Lưu bài đã học, theo dõi điểm bài tập và xây dựng thói quen luyện đàn.'),
                      const SizedBox(height: 16),
                      FilledButton(
                          onPressed: () => context.push('/login?next=/profile'),
                          child: const Text('Đăng nhập để bắt đầu'))
                    ]))),
      const SizedBox(height: 28),
      Text('Góc luyện tập', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text('Chọn một điều nhỏ để bắt đầu hôm nay.'),
      const SizedBox(height: 16),
      const FeatureGrid(limit: 6),
      const SizedBox(height: 16),
      TextButton.icon(
          onPressed: () => context.go('/explore'),
          icon: const Icon(Icons.explore_outlined),
          label: const Text('Khám phá tất cả')),
      const SizedBox(height: 20),
      const Card(
          child: Padding(
        padding: EdgeInsets.all(20),
        child: Text(
            'Mẹo nhỏ hôm nay\nThả lỏng cổ tay và ưu tiên tiếng đàn rõ ràng trước khi tăng tốc độ.'),
      )),
    ]);
  }
}

import '../../../core/theme/design_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/widgets/page_content.dart';
import '../../auth/presentation/auth_controller.dart';
import '../services/lesson_service.dart';
import 'lesson_image.dart';
import '../../../core/network/learning_repository.dart';
import '../../../shared/widgets/learning_ui.dart';
import 'lesson_visuals.dart';

class LessonDetailScreen extends ConsumerWidget {
  const LessonDetailScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    Widget body;
    if (auth.status == AuthStatus.loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (!auth.signedIn || auth.userId == null) {
      body = PageContent(children: [
        const Text('Đăng nhập để xem bài học.'),
        FilledButton(
            onPressed: () => context.push('/login?next=/lessons'),
            child: const Text('Đăng nhập'))
      ]);
    } else {
      final key = (userId: auth.userId!, id: id);
      body = ref.watch(lessonDetailProvider(key)).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => PageContent(children: [
                Text(error is ApiException && error.status == 404
                    ? 'Bài học chưa xuất bản hoặc không còn khả dụng.'
                    : apiErrorMessage(error)),
                if (error is ApiException && error.status == 401)
                  FilledButton(
                      onPressed: () => context.push('/login?next=/lessons'),
                      child: const Text('Đăng nhập lại')),
                TextButton(
                    onPressed: () => ref.invalidate(lessonDetailProvider(key)),
                    child: const Text('Thử lại bài học'))
              ]),
          data: (lesson) => PageContent(children: [
                Text(lesson.title,
                    style: Theme.of(context).textTheme.headlineLarge),
                const SizedBox(height: DesignSpace.md),
                Text(
                    '${lesson.topic} · ${lesson.levelLabel} · ${lesson.durationMinutes} phút'),
                const SizedBox(height: DesignSpace.xl),
                if (lesson.coverMediaId != null)
                  ClipRRect(
                      borderRadius: BorderRadius.circular(DesignRadius.card),
                      child: LessonImage(
                          mediaId: lesson.coverMediaId,
                          userId: auth.userId!,
                          height: 320,
                          fit: BoxFit.contain)),
                const SizedBox(height: DesignSpace.xl),
                if (lesson.description.isNotEmpty)
                  Text(lesson.description,
                      style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: DesignSpace.xl),
                if ((lesson.learningContent['goals'] as List? ?? [])
                    .isNotEmpty) ...[
                  const SectionHeading('Mục tiêu học tập'),
                  for (final goal in lesson.learningContent['goals'])
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.check_circle_outline,
                            color: DesignColors.primary),
                        title: Text('$goal')),
                ],
                FilledButton.icon(
                    onPressed: () => context.push('/lessons/$id/learn'),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Bắt đầu học từng bước')),
                TextButton.icon(
                    onPressed: () => runLearningAction(context, () async {
                          await ref.read(learningRepositoryProvider).send(
                              '/me/favorites', auth.userId!,
                              body: {'item_type': 'lesson', 'item_id': id});
                          ref.invalidate(learningDataProvider(
                              (userId: auth.userId!, path: '/me/favorites')));
                        }, success: 'Đã lưu bài học.'),
                    icon: const Icon(Icons.favorite_border),
                    label: const Text('Lưu yêu thích')),
                Text('Hướng dẫn luyện tập',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: DesignSpace.md),
                // Preserve Markdown source as text; never execute HTML or load inline/public draft URLs.
                LessonInstructions(lesson.contentMarkdown,
                    key: const Key('lesson-instructions')),
                const SizedBox(height: DesignSpace.xl),
                LessonDiagrams(lesson.learningContent['chords'] as List? ?? []),
                const SizedBox(height: DesignSpace.xl),
                TextButton(
                    onPressed: () {
                      final mediaId = lesson.coverMediaId;
                      if (mediaId != null) {
                        ref.invalidate(lessonImageProvider(
                            (userId: auth.userId!, id: mediaId)));
                      }
                      ref.invalidate(lessonDetailProvider(key));
                    },
                    child: const Text('Tải lại bài học')),
              ]));
    }
    if (auth.signedIn &&
        auth.userId != null &&
        MediaQuery.sizeOf(context).width >= 1100) {
      final lessons = ref.watch(
          lessonListProvider((userId: auth.userId!, page: 1, query: '')));
      body = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
            width: 260,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 0, 24),
                child: Card(
                    child: Padding(
                        padding: const EdgeInsets.all(DesignSpace.lg),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('Danh sách Bài học',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: DesignSpace.sm),
                              const Text('Chọn bài học để bắt đầu',
                                  style: TextStyle(fontSize: 12)),
                              const SizedBox(height: DesignSpace.lg),
                              Expanded(
                                  child: lessons.when(
                                      loading: () => const Center(
                                          child: CircularProgressIndicator()),
                                      error: (_, __) => TextButton(
                                          onPressed: () => ref
                                              .invalidate(lessonListProvider),
                                          child:
                                              const Text('Tải lại danh sách')),
                                      data: (page) => ListView(children: [
                                            for (final item in page.lessons)
                                              ListTile(
                                                  dense: true,
                                                  selected: item.id == id,
                                                  selectedTileColor:
                                                      const Color(0xFFEEF2FF),
                                                  title: Text(item.title),
                                                  subtitle: Text(
                                                      '${item.durationMinutes} phút'),
                                                  onTap: () => context.push(
                                                      '/lessons/${item.id}'))
                                          ]))),
                              TextButton(
                                  onPressed: () => context.go('/lessons'),
                                  child: const Text('Tất cả bài học')),
                            ]))))),
        Expanded(child: body),
      ]);
    }
    return LearningScaffold(title: 'Chi tiết bài học', child: body);
  }
}

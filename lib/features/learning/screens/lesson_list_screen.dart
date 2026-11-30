import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/widgets/page_content.dart';
import '../../../shared/widgets/loading_view.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../auth/presentation/auth_controller.dart';
import '../services/lesson_service.dart';
import '../widgets/lesson_card.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../core/network/learning_repository.dart';

class LessonListScreen extends ConsumerStatefulWidget {
  const LessonListScreen({super.key, this.embedded = false});
  final bool embedded;
  @override
  ConsumerState<LessonListScreen> createState() => _LessonListScreenState();
}

class _LessonListScreenState extends ConsumerState<LessonListScreen> {
  final _search = TextEditingController();
  int _page = 1;
  String _query = '';
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    Widget body;
    if (auth.status == AuthStatus.loading) {
      body = const Center(child: LoadingView());
    } else if (!auth.signedIn || auth.userId == null) {
      body = PageContent(children: [
        const Text('Đăng nhập để xem các bài học đã xuất bản.'),
        FilledButton(
            onPressed: () => context.push('/login?next=/lessons'),
            child: const Text('Đăng nhập'))
      ]);
    } else {
      final userId = auth.userId!;
      final progress = ref
          .watch(learningDataProvider(
              (userId: userId, path: '/me/lesson-progress')))
          .asData
          ?.value;
      final completed = progress is List
          ? progress
              .where((r) => r['is_completed'] == true)
              .map((r) => r['lesson_id'])
              .toSet()
          : <dynamic>{};
      final key = (userId: userId, page: _page, query: _query);
      void refreshLessons() {
        final rows = ref.read(lessonListProvider(key)).asData?.value.lessons;
        for (final lesson in rows ?? const []) {
          final mediaId = lesson.coverMediaId;
          if (mediaId != null) {
            ref.invalidate(lessonImageProvider((userId: userId, id: mediaId)));
          }
        }
        ref.invalidate(lessonListProvider(key));
      }

      body = PageContent(children: [
        Text('Từng bước cùng cây đàn',
            style: Theme.of(context).textTheme.headlineSmall),
        const Text(
            'Những hướng dẫn đã được chuẩn bị cho hành trình học guitar của bạn.'),
        const SizedBox(height: 16),
        TextField(
            key: const Key('lesson-search'),
            controller: _search,
            maxLength: 100,
            decoration: InputDecoration(
                labelText: 'Tìm theo tên bài học',
                suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: () => setState(() {
                          _query = _search.text.trim();
                          _page = 1;
                        }))),
            onSubmitted: (value) => setState(() {
                  _query = value.trim();
                  _page = 1;
                })),
        const SizedBox(height: 20),
        Wrap(spacing: 8, children: [
          for (final level in [
            ('', 'Tất cả'),
            ('basic', 'Cơ bản'),
            ('intermediate', 'Trung cấp'),
            ('advanced', 'Nâng cao')
          ])
            ChoiceChip(
                label: Text(level.$2),
                selected: ref.watch(lessonLevelProvider) == level.$1,
                onSelected: (_) {
                  ref.read(lessonLevelProvider.notifier).state = level.$1;
                  setState(() => _page = 1);
                })
        ]),
        const SizedBox(height: 16),
        ref.watch(lessonListProvider(key)).when(
            loading: () => const Center(child: LoadingView()),
            error: (error, stack) => Column(children: [
                  ErrorView(
                      message: apiErrorMessage(error),
                      retryLabel: 'Thử lại bài học',
                      onRetry: () => ref.invalidate(lessonListProvider(key))),
                  if (error is ApiException && error.status == 401)
                    FilledButton(
                        onPressed: () => context.push('/login?next=/lessons'),
                        child: const Text('Đăng nhập lại')),
                ]),
            data: (result) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (result.lessons.isEmpty)
                        const EmptyState(
                            title: 'Chưa có bài học phù hợp.',
                            message:
                                'Thử đổi từ khóa hoặc cấp độ để tìm bài học.'),
                      for (final lesson in result.lessons)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: LessonCard(
                                lesson: lesson,
                                userId: userId,
                                completed: completed.contains(lesson.id),
                                onTap: () =>
                                    context.push('/lessons/${lesson.id}'))),
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton(
                                onPressed: _page <= 1
                                    ? null
                                    : () => setState(() => _page--),
                                child: const Text('Trang trước')),
                            Text('Trang $_page'),
                            TextButton(
                                onPressed: !result.hasNext
                                    ? null
                                    : () => setState(() => _page++),
                                child: const Text('Trang sau')),
                          ]),
                      TextButton(
                          onPressed: refreshLessons,
                          child: const Text('Tải lại bài học')),
                    ])),
      ]);
    }
    if (widget.embedded) return body;
    return LearningScaffold(title: 'Bài học guitar', child: body);
  }
}

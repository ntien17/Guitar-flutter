import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/page_content.dart';
import '../../auth/presentation/auth_controller.dart';
import '../services/progress_service.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/loading_view.dart';

final progressDashboardProvider = FutureProvider.autoDispose.family<
    Map<String, dynamic>,
    ({String uid, int days, int page, int lessonPage})>((ref, key) async {
  final service = ref.watch(progressServiceProvider.notifier);
  if (service.userId != key.uid) {
    throw const ApiException('SESSION_CHANGED', status: 401);
  }
  final values = await Future.wait([
    service.get('summary'),
    service.get('daily?days=${key.days}'),
    service.get('lessons?page=${key.lessonPage}&page_size=20'),
    service.get('practice-sessions?page=${key.page}&page_size=20')
  ]);
  return {
    'summary': values[0],
    'daily': values[1],
    'lessons': values[2],
    'practice': values[3]
  };
});

class ProgressStatsScreen extends ConsumerStatefulWidget {
  const ProgressStatsScreen({super.key, this.historyOnly = false});
  final bool historyOnly;
  @override
  ConsumerState<ProgressStatsScreen> createState() => _ProgressStatsState();
}

class _ProgressStatsState extends ConsumerState<ProgressStatsScreen> {
  int days = 7, page = 1, lessonPage = 1;
  String minutes(dynamic ms) =>
      '${((ms as num? ?? 0) / 60000).toStringAsFixed(1)} phút';
  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(authControllerProvider).userId;
    if (uid == null) {
      return const LearningScaffold(
          title: 'Tiến độ',
          child: Center(child: Text('Đăng nhập để xem tiến độ.')));
    }
    final key = (uid: uid, days: days, page: page, lessonPage: lessonPage);
    final data = ref.watch(progressDashboardProvider(key));
    final sync = ref.watch(progressServiceProvider);
    return LearningScaffold(
        backLocation: widget.historyOnly ? '/statistics' : '/explore',
        title: widget.historyOnly ? 'Lịch sử luyện tập' : 'Tiến độ học tập',
        child: RefreshIndicator(
            onRefresh: () async {
              await sync.sync();
              ref.invalidate(progressDashboardProvider(key));
              await ref.read(progressDashboardProvider(key).future);
            },
            child: data.when(
              loading: () => const Center(child: LoadingView()),
              error: (e, _) => PageContent(children: [
                ErrorView(
                    message: apiErrorMessage(e),
                    onRetry: () =>
                        ref.invalidate(progressDashboardProvider(key)))
              ]),
              data: (d) {
                final s = d['summary'] as Map,
                    daily = d['daily'] as List,
                    lessons = d['lessons'] as List,
                    practice = d['practice'] as List;
                final completed = (s['completed_lessons'] as num).toInt(),
                    active = (s['in_progress_lessons'] as num).toInt();
                return PageContent(children: [
                  Row(children: [
                    Expanded(
                        child: Text('Từng bước nhỏ, tiến bộ mỗi ngày',
                            style: Theme.of(context).textTheme.headlineSmall)),
                    IconButton(
                        onPressed: () =>
                            ref.invalidate(progressDashboardProvider(key)),
                        tooltip: 'Tải lại dữ liệu máy chủ',
                        icon: const Icon(Icons.refresh))
                  ]),
                  Text('Đồng bộ: ${switch (sync.state) {
                    ProgressSyncState.saved => 'Đã lưu',
                    ProgressSyncState.saving => 'Đang lưu',
                    ProgressSyncState.pending => 'Chờ kết nối',
                    ProgressSyncState.failed => 'Cần thử lại'
                  }}'),
                  if (sync.error != null) Text(sync.error!),
                  if (sync.state != ProgressSyncState.saved) ...[
                    const Text(
                        'Pending Sync được giữ riêng trên thiết bị, chưa cộng vào số liệu máy chủ bên dưới.'),
                    TextButton.icon(
                        onPressed: sync.state == ProgressSyncState.saving
                            ? null
                            : () async {
                                await sync.sync();
                                if (mounted &&
                                    ref.read(authControllerProvider).userId ==
                                        uid) {
                                  ref.invalidate(
                                      progressDashboardProvider(key));
                                }
                              },
                        icon: const Icon(Icons.sync),
                        label: const Text('Thử đồng bộ lại')),
                  ],
                  if (!widget.historyOnly) ...[
                    const SizedBox(height: DesignSpace.lg),
                    const Text('Số liệu đã lưu trên máy chủ'),
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      _metric('Đã hoàn thành', '$completed'),
                      _metric('Đang học', '$active'),
                      _metric('Thời gian học', minutes(s['total_learning_ms'])),
                      _metric('Luyện guitar', minutes(s['total_practice_ms'])),
                      _metric('Phiên luyện', '${s['practice_sessions']}'),
                      _metric('Hoàn thành bài đã bắt đầu',
                          '${completed + active == 0 ? 0 : (completed * 100 / (completed + active)).round()}%'),
                    ]),
                    const SizedBox(height: DesignSpace.xl),
                    SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 7, label: Text('7 ngày')),
                          ButtonSegment(value: 30, label: Text('30 ngày'))
                        ],
                        selected: {
                          days
                        },
                        onSelectionChanged: (v) =>
                            setState(() => days = v.first)),
                    const Text(
                        'Thời gian học + luyện tập đã ghi nhận · ngày UTC'),
                    const SizedBox(height: DesignSpace.lg),
                    if (daily.isEmpty)
                      const EmptyState(title: 'Chưa có thống kê hoạt động.'),
                    if (daily.isNotEmpty)
                      SizedBox(
                          height: 210,
                          child: BarChart(BarChartData(
                              minY: 0,
                              barTouchData: BarTouchData(
                                  touchTooltipData: BarTouchTooltipData(
                                      getTooltipItem: (group, groupIndex, rod,
                                              rodIndex) =>
                                          BarTooltipItem(
                                              '${daily[group.x]['date']} UTC\n${rod.toY.toStringAsFixed(1)} phút',
                                              const TextStyle(
                                                  color:
                                                      DesignColors.cardBg)))),
                              titlesData: const FlTitlesData(show: false),
                              borderData: FlBorderData(show: false),
                              barGroups: [
                                for (var i = 0; i < daily.length; i++)
                                  BarChartGroupData(x: i, barRods: [
                                    BarChartRodData(
                                        toY: ((daily[i]['total_practice_ms']
                                                    as num) +
                                                (daily[i]['total_learning_ms']
                                                    as num)) /
                                            60000,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        width: days == 7 ? 20 : 6)
                                  ])
                              ]))),
                    ExpansionTile(
                        title: const Text('Chi tiết hoạt động theo ngày (UTC)'),
                        children: [
                          for (final day in daily.reversed)
                            ListTile(
                                title: Text('${day['date']}'),
                                subtitle: Text(
                                    'Học ${minutes(day['total_learning_ms'])} · Luyện ${minutes(day['total_practice_ms'])}'),
                                trailing:
                                    Text('${day['practice_sessions']} phiên')),
                        ]),
                    const SectionHeading('Tiếp tục học & bài đã hoàn thành'),
                    if (lessons.isEmpty)
                      EmptyState(
                          title: 'Chưa có tiến độ. Hãy bắt đầu một bài học.',
                          action: TextButton(
                              onPressed: () => context.push('/lessons'),
                              child: const Text('Khám phá bài học'))),
                    for (final l in lessons)
                      ListTile(
                          leading: Icon(l['is_completed'] == true
                              ? Icons.check_circle
                              : Icons.play_circle_outline),
                          title: Text('${l['title']}'),
                          subtitle: Text(
                              '${l['is_completed'] == true ? 'Hoàn thành' : 'Đang học'} · ${(l['completed_block_ids'] as List).length}/${l['total_blocks']} block · ${minutes(l['total_learning_ms'])}'),
                          onTap: () =>
                              context.push('/lessons/${l['lesson_id']}/learn')),
                    Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                              onPressed: lessonPage == 1
                                  ? null
                                  : () => setState(() => lessonPage--),
                              child: const Text('Bài học trước')),
                          Text('Trang bài học $lessonPage'),
                          TextButton(
                              onPressed: lessons.length < 20
                                  ? null
                                  : () => setState(() => lessonPage++),
                              child: const Text('Bài học tiếp theo')),
                        ]),
                  ],
                  const SectionHeading('Lịch sử luyện tập'),
                  if (practice.isEmpty) const Text('Chưa có phiên luyện tập.'),
                  for (final p
                      in (widget.historyOnly ? practice : practice.take(3)))
                    ListTile(
                        title: Text(
                            (p['chord_sequence'] as List? ?? ['Luyện guitar'])
                                .join(' → ')),
                        subtitle: Text(
                            '${_date(p['completed_at'] ?? p['practiced_at'])} UTC\n'
                            'Server ghi nhận: ${minutes(p['credited_ms'] ?? (p['duration_seconds'] as num? ?? 0) * 1000)}'
                            '${p['elapsed_ms'] == null ? '' : '\nĐồng hồ local: ${minutes(p['elapsed_ms'])}'}'
                            '${p['bpm'] == null ? '' : '\n${p['bpm']} BPM · ${p['beats_per_chord']} phách / hợp âm'}'
                            '${p['confirmation'] == 'manual' ? '\nTự xác nhận: ${p['successful_changes'] ?? 0}/${p['expected_changes'] ?? 0} · Bỏ lỡ: ${p['missed_changes'] ?? 0}' : '\nPhiên luyện đã lưu; không đánh giá âm thanh'}')),
                  if (!widget.historyOnly)
                    TextButton.icon(
                        onPressed: () => context.push('/statistics/history'),
                        icon: const Icon(Icons.history),
                        label: const Text('Xem tất cả lịch sử luyện tập')),
                  if (widget.historyOnly)
                    Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                              onPressed: page == 1
                                  ? null
                                  : () => setState(() => page--),
                              child: const Text('Trang trước')),
                          Text('Trang $page'),
                          TextButton(
                              onPressed: practice.length < 20
                                  ? null
                                  : () => setState(() => page++),
                              child: const Text('Trang sau'))
                        ]),
                  const Text(
                      'Không nhận diện âm thanh. Thời gian ngoại tuyến không có đồng hồ máy chủ không được cộng; tiến độ và kết quả thủ công vẫn được giữ.'),
                ]);
              },
            )));
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse('$value')?.toUtc();
    if (date == null) return 'Chưa có thời điểm';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  Widget _metric(String label, String value) => SizedBox(
      width: 180,
      child: Card(
          child: Padding(
              padding: const EdgeInsets.all(DesignSpace.lg),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: Theme.of(context).textTheme.titleLarge),
                    Text(label)
                  ]))));
}

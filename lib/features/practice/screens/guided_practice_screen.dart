import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/learning_repository.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/page_content.dart';
import '../../chords/widgets/chord_diagram.dart';
import '../../chords/models/chord_identity.dart';

class GuidedChordPracticeScreen extends ConsumerStatefulWidget {
  const GuidedChordPracticeScreen({super.key});
  @override
  ConsumerState<GuidedChordPracticeScreen> createState() => _GuidedState();
}

class _GuidedState extends ConsumerState<GuidedChordPracticeScreen> {
  final List<String> _selected = [];
  int _target = 120, _interval = 8;
  String? _owner;
  Map<String, dynamic>? _active, _result;
  bool _busy = false, _autoAttempted = false;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _active == null) return;
      setState(() {});
      final row = _active;
      if (row != null && !_busy && !_autoAttempted && remaining(row) <= 0) {
        _autoAttempted = true;
        finish();
      }
    });
  }

  int elapsed(Map row) {
    final date = DateTime.tryParse('${row['practiced_at']}');
    return date == null
        ? 0
        : DateTime.now().difference(date).inSeconds.clamp(0, 1800);
  }

  int remaining(Map row) => math.max(
      0, (row['practice_config']['target_seconds'] as int) - elapsed(row));
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> finish() async {
    final row = _active, uid = _owner;
    if (row == null || uid == null || _busy) return;
    setState(() => _busy = true);
    await runLearningAction(context, () async {
      final data = await ref
          .read(learningRepositoryProvider)
          .send('/me/practice/${row['id']}/finish', uid, body: {});
      if (!mounted || _owner != uid) return;
      setState(() => _result = Map<String, dynamic>.from(data));
      for (final path in [
        '/me/practice/active',
        '/me/progress',
        '/me/overview'
      ]) {
        ref.invalidate(learningDataProvider((userId: uid, path: path)));
      }
    }, success: 'Đã lưu kết quả luyện tập.');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => LearningScaffold(
      title: 'Chế độ Luyện tập',
      child: LearningData(
          path: '/chords',
          builder: (context, ref, uid, data) => LearningData(
              path: '/me/practice/active',
              builder: (context, ref, _, active) {
                if (_owner != uid) {
                  _owner = uid;
                  _selected.clear();
                  _result = null;
                  _autoAttempted = false;
                }
                final all = data as List;
                final guided =
                    active is Map && active['practice_config'] is Map;
                _active = guided ? Map<String, dynamic>.from(active) : null;
                final config = guided ? active['practice_config'] : null;
                final ids =
                    guided ? List<String>.from(config['chord_ids']) : _selected;
                final chords = ids
                    .map((id) => all.where((c) => c['id'] == id).firstOrNull)
                    .whereType<Map>()
                    .toList();
                final duration =
                    guided ? config['target_seconds'] as int : _target;
                final interval =
                    guided ? config['interval_seconds'] as int : _interval;
                final used = guided ? elapsed(active) : 0;
                final left = guided ? remaining(active) : duration;
                final current = chords.isEmpty
                    ? null
                    : chords[(used ~/ interval) % chords.length];
                final next = chords.isEmpty
                    ? null
                    : chords[((used ~/ interval) + 1) % chords.length];
                Widget card(Widget child) => Card(
                    child: Padding(
                        padding: const EdgeInsets.all(24), child: child));
                return PageContent(children: [
                  Text('🎵  Chế độ Luyện tập',
                      style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 8),
                  const Text(
                      'Chuyển hợp âm đều đặn, tập chậm và giữ tiếng đàn rõ ràng.'),
                  const SizedBox(height: 24),
                  card(Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Chọn Chương trình Luyện tập',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        const Text('Chọn từ 2 đến 8 hợp âm trong thư viện.'),
                        if (all.isEmpty)
                          const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                  'Chưa có hợp âm. Admin cần nhập thư viện trước khi bắt đầu.')),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final c in all)
                            FilterChip(
                                label: Text('${c['name']}'),
                                selected: ids.contains(c['id']),
                                onSelected: active != null || _busy
                                    ? null
                                    : (on) => setState(() {
                                          if (on && _selected.length < 8) {
                                            _selected.add(c['id']);
                                          } else if (!on) {
                                            _selected.remove(c['id']);
                                          }
                                        }))
                        ]),
                        const SizedBox(height: 16),
                        Wrap(spacing: 16, runSpacing: 16, children: [
                          SizedBox(
                              width: 230,
                              child: DropdownButtonFormField<int>(
                                  isExpanded: true,
                                  initialValue: _target,
                                  decoration: const InputDecoration(
                                      labelText: 'Thời gian'),
                                  items: [
                                    for (final n in [60, 120, 300, 600])
                                      DropdownMenuItem(
                                          value: n,
                                          child: Text('${n ~/ 60} phút'))
                                  ],
                                  onChanged: active != null
                                      ? null
                                      : (v) => setState(() => _target = v!))),
                          SizedBox(
                              width: 230,
                              child: DropdownButtonFormField<int>(
                                  isExpanded: true,
                                  initialValue: _interval,
                                  decoration: const InputDecoration(
                                      labelText: 'Độ khó / chu kỳ chuyển'),
                                  items: const [
                                    DropdownMenuItem(
                                        value: 8, child: Text('Dễ · 8 giây')),
                                    DropdownMenuItem(
                                        value: 4, child: Text('Vừa · 4 giây')),
                                    DropdownMenuItem(
                                        value: 2, child: Text('Khó · 2 giây'))
                                  ],
                                  onChanged: active != null
                                      ? null
                                      : (v) => setState(() => _interval = v!)))
                        ]),
                      ])),
                  const SizedBox(height: 24),
                  LayoutBuilder(builder: (context, c) {
                    final panels = [
                      card(Column(children: [
                        Text('Hợp âm Hiện tại',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 20),
                        Text(current?['name'] ?? '—',
                            style: const TextStyle(
                                fontSize: 60,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF4F39F6))),
                        if (current != null)
                          ChordDiagram(
                              name: '${current['name']}',
                              voicing: ChordVoicing.fromJson(
                                  current['preview_voicing']
                                              is Map<String, dynamic> &&
                                          current['preview_voicing']
                                                  ['is_published'] ==
                                              true
                                      ? Map<String, dynamic>.from(
                                          current['preview_voicing'] as Map)
                                      : Map<String, dynamic>.from(current))),
                        const Text('× không gảy · ○ dây buông'),
                        const SizedBox(height: 16),
                        Text(
                            'Hợp âm tiếp: ${next?['name'] ?? 'Chọn hợp âm để bắt đầu'}')
                      ])),
                      card(Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Phiên luyện có hướng dẫn',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: 24),
                            Text(
                                '${(left ~/ 60).toString().padLeft(2, '0')}:${(left % 60).toString().padLeft(2, '0')}',
                                textAlign: TextAlign.center,
                                style:
                                    Theme.of(context).textTheme.displayLarge),
                            const SizedBox(height: 20),
                            LinearProgressIndicator(
                                value: (1 - left / duration).clamp(0, 1)),
                            const SizedBox(height: 16),
                            Text(
                                guided
                                    ? 'Chuyển sau ${interval - used % interval} giây'
                                    : 'Bắt đầu khi bạn đã sẵn sàng',
                                textAlign: TextAlign.center),
                            const SizedBox(height: 24),
                            if (active != null && !guided) ...[
                              const Text(
                                  'Bạn đang có phiên luyện khác. Hãy kết thúc phiên đó trước.'),
                              TextButton(
                                  onPressed: () => context.go('/practice'),
                                  child: const Text('Về phòng luyện tập'))
                            ] else
                              FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFFFF6900)),
                                  onPressed: _busy ||
                                          (!guided && chords.length < 2)
                                      ? null
                                      : guided
                                          ? finish
                                          : () async {
                                              setState(() => _busy = true);
                                              _autoAttempted = false;
                                              await runLearningAction(context,
                                                  () async {
                                                await ref
                                                    .read(
                                                        learningRepositoryProvider)
                                                    .send('/me/practice/start',
                                                        uid,
                                                        body: {
                                                      'exercise_type':
                                                          'chord_transition',
                                                      'notes':
                                                          'Luyện chuyển hợp âm có hướng dẫn',
                                                      'practice_config': {
                                                        'chord_ids': _selected,
                                                        'target_seconds':
                                                            _target,
                                                        'interval_seconds':
                                                            _interval
                                                      }
                                                    });
                                                ref.invalidate(
                                                    learningDataProvider((
                                                  userId: uid,
                                                  path: '/me/practice/active'
                                                )));
                                              },
                                                  success:
                                                      'Đã bắt đầu luyện chuyển hợp âm.');
                                              if (mounted) {
                                                setState(() => _busy = false);
                                              }
                                            },
                                  icon: Icon(
                                      guided ? Icons.stop : Icons.play_arrow),
                                  label: Text(_busy
                                      ? 'Đang lưu…'
                                      : guided
                                          ? 'Kết thúc và lưu'
                                          : 'Bắt đầu luyện tập')),
                            const SizedBox(height: 20),
                            const Text(
                                'Phiên này ghi nhận thời gian và lượt chuyển được hướng dẫn. Không có chấm điểm hoặc nhận diện hợp âm tự động.',
                                style: TextStyle(color: Color(0xFF6B7280))),
                            TextButton.icon(
                                onPressed: () => context.push('/metronome'),
                                icon: const Icon(Icons.timer),
                                label: const Text('Mở Metronome')),
                            TextButton.icon(
                                onPressed: () => context.push('/tuner'),
                                icon: const Icon(Icons.mic),
                                label: const Text('Chỉnh dây bằng microphone')),
                          ]))
                    ];
                    return c.maxWidth >= 760
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                Expanded(child: panels[0]),
                                const SizedBox(width: 24),
                                Expanded(child: panels[1])
                              ])
                        : Column(children: [
                            panels[0],
                            const SizedBox(height: 24),
                            panels[1]
                          ]);
                  }),
                  if (_result != null) ...[
                    const SectionHeading('Kết quả vừa lưu'),
                    card(Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${_result!['duration_seconds']} giây luyện tập',
                              style: Theme.of(context).textTheme.titleLarge),
                          Text(
                              '${((_result!['duration_seconds'] as int) ~/ (_result!['practice_config']['interval_seconds'] as int))} lượt chuyển được hướng dẫn · Không chấm điểm âm thanh'),
                          TextButton(
                              onPressed: () => context.push('/statistics'),
                              child: const Text('Xem tiến độ đã lưu'))
                        ]))
                  ],
                ]);
              })));
}

class FretboardLibraryScreen extends StatelessWidget {
  const FretboardLibraryScreen({super.key});
  @override
  Widget build(BuildContext context) => LearningScaffold(
      title: 'Luyện ngón & Scale',
      child: LearningData(
          path: '/lessons?practice=fretboard&page_size=50',
          builder: (context, ref, uid, data) => PageContent(children: [
                Text('Luyện ngón & Scale',
                    style: Theme.of(context).textTheme.headlineLarge),
                const SizedBox(height: 8),
                const Text(
                    'Học vị trí từng nốt, đi đều theo nhịp và lưu tiến độ bài học.'),
                const SizedBox(height: 24),
                if ((data as List).isEmpty)
                  const Text(
                      'Chưa có bài luyện bảng phím được xuất bản. Admin có thể nhập bộ giáo trình rồi xuất bản bài.'),
                for (final lesson in data)
                  Card(
                      child: ListTile(
                          leading: const Icon(Icons.grid_on),
                          title: Text('${lesson['title']}'),
                          subtitle: Text(
                              '${lesson['level']} · ${lesson['duration_minutes']} phút'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () =>
                              context.push('/lessons/${lesson['id']}/learn'))),
              ])));
}

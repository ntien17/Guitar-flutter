import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/network/learning_repository.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chords/widgets/chord_diagram.dart';
import '../../chords/models/chord_identity.dart';
import '../../learning/models/lesson_content.dart';
import '../models/practice_session_result.dart';
import '../services/chord_switching_controller.dart';
import '../services/metronome_service.dart';
import '../../progress/services/progress_service.dart';

class ChordSwitchingPractice extends ConsumerStatefulWidget {
  const ChordSwitchingPractice(
      {super.key,
      required this.metro,
      required this.sequence,
      this.durationSeconds = 60,
      this.diagrams = const [],
      this.initialBeatsPerChord,
      this.onResult});
  final MetronomeController metro;
  final List<String> sequence;
  final int durationSeconds;
  final List<ChordLessonBlock> diagrams;
  final ValueChanged<PracticeSessionResult>? onResult;
  final int? initialBeatsPerChord;
  @override
  ConsumerState<ChordSwitchingPractice> createState() => _ChordPracticeState();
}

class _ChordPracticeState extends ConsumerState<ChordSwitchingPractice> {
  String? _syncId, _owner;
  bool _submitted = false;
  bool _savingResult = false;
  bool _starting = false;
  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      if (!_practice.started && widget.onResult == null) {
        final service = ref.read(progressServiceProvider);
        _owner = service.userId;
        _syncId = await service.begin('practice', null);
      }
      if (mounted) await _practice.start();
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _save() async {
    if (_submitted ||
        widget.onResult != null ||
        _owner == null ||
        _syncId == null) {
      return;
    }
    _submitted = true;
    _savingResult = true;
    try {
      await ref
          .read(progressServiceProvider)
          .savePractice(_owner!, _practice.result, _syncId!);
    } catch (_) {
      if (mounted) setState(() => _submitted = false);
    } finally {
      if (mounted) setState(() => _savingResult = false);
    }
  }

  late final ChordSwitchingController _practice = ChordSwitchingController(
      widget.metro,
      sequence: widget.sequence,
      durationSeconds: widget.durationSeconds)
    ..beatsPerChord = widget.initialBeatsPerChord ?? 8;
  Timer? _ticker;
  PracticeDifficulty _difficulty = PracticeDifficulty.beginner;
  @override
  void initState() {
    super.initState();
    _practice.addListener(_update);
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      _practice.refresh();
      if (mounted && _practice.started) setState(() {});
    });
  }

  void _update() {
    if (_practice.finished) unawaited(_save());
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _practice.removeListener(_update);
    _practice.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _practice.result;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.sequence.join(' → '),
          style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: DesignSpace.md),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final difficulty in PracticeDifficulty.values)
          ChoiceChip(
              label: Text(difficulty.label),
              selected: _difficulty == difficulty,
              onSelected: _practice.started
                  ? null
                  : (_) {
                      setState(() => _difficulty = difficulty);
                      _practice.difficulty(difficulty);
                    })
      ]),
      const SizedBox(height: DesignSpace.md),
      DropdownButtonFormField<int>(
          isExpanded: true,
          key: ValueKey(_practice.beatsPerChord),
          initialValue: _practice.beatsPerChord,
          decoration: const InputDecoration(labelText: 'Beats / chord'),
          items: [
            for (final n in [2, 4, 8, 16])
              DropdownMenuItem(value: n, child: Text('$n phách'))
          ],
          onChanged: _practice.started
              ? null
              : (v) {
                  if (v != null) setState(() => _practice.beatsPerChord = v);
                }),
      const SizedBox(height: DesignSpace.lg),
      Chip(
          label: Text(_practice.finished
              ? 'Đã kết thúc'
              : !_practice.started
                  ? 'Sẵn sàng'
                  : !widget.metro.playing
                      ? 'Tạm dừng'
                      : _practice.countdown > 0
                          ? 'Đếm nhịp chuẩn bị'
                          : 'Đang luyện tập')),
      if (_practice.started && _practice.countdown > 0)
        Text('Chuẩn bị: ${_practice.countdown}',
            style: Theme.of(context).textTheme.headlineMedium),
      Text('Hiện tại: ${_practice.current} · Tiếp theo: ${_practice.next}'),
      _PracticeDiagram(name: _practice.current, provided: widget.diagrams),
      LinearProgressIndicator(
          value: (result.elapsedMilliseconds / (widget.durationSeconds * 1000))
              .clamp(0.0, 1.0),
          semanticsLabel: 'Tiến trình phiên luyện tập'),
      const SizedBox(height: DesignSpace.md),
      Text('${result.bpm} BPM · ${result.beatsPerChord} phách / hợp âm'),
      Text(
          'Thực hành: ${(result.elapsedMilliseconds / 1000).floor()}/${widget.durationSeconds} giây (không gồm pause/countdown)'),
      Text(
          'Dự kiến: ${result.expected} · Thành công: ${result.successful} · Chưa xác nhận: ${result.missed}'),
      const SizedBox(height: DesignSpace.md),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton(
            onPressed: _starting ||
                    _practice.finished ||
                    widget.metro.transport == MetronomeTransport.starting
                ? null
                : () => widget.metro.playing && _practice.started
                    ? _practice.pause()
                    : unawaited(_start()),
            child: Text(widget.metro.playing && _practice.started
                ? 'Tạm dừng luyện'
                : _practice.started
                    ? 'Tiếp tục luyện'
                    : 'Bắt đầu luyện')),
        OutlinedButton(
            onPressed: () {
              _practice.reset();
              _submitted = false;
              _syncId = null;
            },
            child: const Text('Luyện lại')),
        OutlinedButton(
            onPressed: _practice.started && !_practice.finished
                ? _practice.finish
                : null,
            child: const Text('Kết thúc luyện')),
      ]),
      const SizedBox(height: DesignSpace.md),
      FilledButton.tonal(
          onPressed: _practice.canConfirm ? _practice.confirm : null,
          style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 56)),
          child: const Text('Xác nhận lượt chuyển hiện tại')),
      const Text(
          'Chỉ xác nhận thủ công, mỗi lượt một lần. Không nhận diện hoặc chấm độ chính xác âm thanh.'),
      if (_practice.finished) ...[
        const Divider(),
        Text('Kết quả phiên luyện',
            style: Theme.of(context).textTheme.titleLarge),
        Text(
            'Thời gian thực tập: ${(result.elapsedMilliseconds / 1000).toStringAsFixed(1)} giây'),
        Text('${result.bpm} BPM · ${result.beatsPerChord} phách / hợp âm'),
        const Text(
            'Thành công do bạn tự xác nhận, không phải đánh giá bằng microphone.'),
        if (widget.onResult == null)
          Consumer(builder: (context, ref, _) {
            final sync = ref.watch(progressServiceProvider);
            if (_owner == null) {
              return const Text(
                  'Chưa đăng nhập: kết quả chỉ có trong phiên này, chưa lưu lên máy chủ.');
            }
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextButton(
                      onPressed: _savingResult
                          ? null
                          : () => unawaited(_submitted ? sync.sync() : _save()),
                      child: Text(_savingResult
                          ? 'Đang lưu…'
                          : switch (sync.state) {
                              ProgressSyncState.saved => 'Đã đồng bộ',
                              ProgressSyncState.saving => 'Đang lưu…',
                              ProgressSyncState.pending =>
                                'Chờ đồng bộ · Thử lại',
                              ProgressSyncState.failed =>
                                'Lưu thất bại · Thử lại'
                            })),
                  if (sync.error != null) Text(sync.error!),
                  Text(sync.offlineTime
                      ? 'Có lượt lưu không được ghi nhận thời gian server. Thời gian trên đây là đồng hồ local.'
                      : 'Thời gian trên đây là đồng hồ local; số liệu máy chủ xem tại Tiến độ.'),
                ]);
          }),
        Text(
            'Kết quả: ${result.successful}/${result.expected} lượt · Bỏ lỡ: ${result.missed}'),
        if (widget.onResult != null)
          FilledButton.icon(
              onPressed: () => widget.onResult!(result),
              icon: const Icon(Icons.check),
              label: const Text('Dùng kết quả trong bài học')),
        if (widget.onResult == null)
          TextButton.icon(
              onPressed: () => context.push('/statistics'),
              icon: const Icon(Icons.insights_outlined),
              label: const Text('Xem tiến độ')),
      ],
    ]);
  }
}

class _PracticeDiagram extends ConsumerWidget {
  const _PracticeDiagram({required this.name, required this.provided});
  final String name;
  final List<ChordLessonBlock> provided;
  Widget diagram(BuildContext context, List<int> positions, List<int> fingers,
          int baseFret) =>
      ChordDiagram(
          name: name,
          voicing: ChordVoicing(
              frets: positions, fingers: fingers, baseFret: baseFret));
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    for (final chord in provided) {
      if (ChordIdentity.parse(chord.name)?.key ==
              ChordIdentity.parse(name)?.key &&
          ChordIdentity.parse(name) != null) {
        return diagram(context, chord.positions, chord.fingers, chord.baseFret);
      }
    }
    final uid = ref.watch(authControllerProvider).userId;
    if (uid == null) {
      return const Text('Đăng nhập để tải sơ đồ từ thư viện hợp âm.');
    }
    final key = (userId: uid, path: '/chords');
    return ref.watch(learningDataProvider(key)).when(
        loading: () => const SizedBox(
            height: 60, child: Center(child: CircularProgressIndicator())),
        error: (_, __) => TextButton(
            onPressed: () => ref.invalidate(learningDataProvider(key)),
            child: const Text('Tải lại sơ đồ hợp âm')),
        data: (data) {
          for (final row in data as List) {
            if (ChordIdentity.parse('${row['name']}')?.key ==
                    ChordIdentity.parse(name)?.key &&
                ChordIdentity.parse(name) != null) {
              return diagram(
                  context,
                  List<int>.from(row['positions']),
                  List<int>.from(row['fingers']),
                  row['base_fret'] as int? ?? 1);
            }
          }
          return Text('Thư viện chưa có sơ đồ $name.');
        });
  }
}

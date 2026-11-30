import '../../../core/theme/design_tokens.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/page_content.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chords/widgets/chord_diagram.dart';
import '../../chords/models/chord_identity.dart';
import '../models/lesson_content.dart';
import '../models/lesson_model.dart';
import '../models/lesson_session.dart';
import '../services/lesson_service.dart';
import 'lesson_image.dart';
import 'lesson_visuals.dart';
import '../../practice/screens/metronome_screen.dart';
import '../../practice/models/practice_session_result.dart';
import '../../progress/services/progress_service.dart';

class LessonLearningScreen extends ConsumerWidget {
  const LessonLearningScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    Widget body;
    if (auth.status == AuthStatus.loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (!auth.signedIn || auth.userId == null) {
      body = const Center(child: Text('Đăng nhập để học bài này.'));
    } else {
      final identity = (userId: auth.userId!, id: id);
      body = ref.watch(lessonDetailProvider(identity)).when(
            skipLoadingOnRefresh: false,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => PageContent(children: [
              Text(error is ApiException && error.status == 404
                  ? 'Bài học chưa xuất bản hoặc không còn khả dụng.'
                  : apiErrorMessage(error)),
              FilledButton.icon(
                  onPressed: () =>
                      ref.invalidate(lessonDetailProvider(identity)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại bài học')),
            ]),
            data: (lesson) => InteractiveLessonPlayer(
                key: ValueKey((auth.userId, lesson.id)),
                lesson: lesson,
                userId: auth.userId!),
          );
    }
    return LearningScaffold(title: 'Không gian học', child: body);
  }
}

class InteractiveLessonPlayer extends ConsumerStatefulWidget {
  const InteractiveLessonPlayer(
      {super.key, required this.lesson, required this.userId});
  final LessonModel lesson;
  final String userId;
  @override
  ConsumerState<InteractiveLessonPlayer> createState() => _PlayerState();
}

class _PlayerState extends ConsumerState<InteractiveLessonPlayer>
    with WidgetsBindingObserver {
  late LessonSession _session;
  Timer? _ticker;
  bool _summary = false;
  final _learningClock = Stopwatch();
  String? _operation;
  bool _foreground = true;
  int _clockGeneration = 0;
  bool _disposed = false;
  late ProgressService _persistence;
  final _inlineIds = <String, String>{}, _inlineSubmitted = <String>{};
  final _inlineVersions = <String, int>{};
  Future<void> _saveInline() async {
    final owner = widget.userId, lessonId = widget.lesson.id;
    for (final entry in _session.practices.entries) {
      final p = entry.value;
      if (p.advancedResult != null ||
          p.elapsed.inMilliseconds == 0 ||
          (!p.complete && !_summary && !_disposed) ||
          _inlineSubmitted.contains(entry.key)) {
        continue;
      }
      _inlineSubmitted.add(entry.key);
      try {
        await _persistence
            .enqueue(owner, '/api/v1/progress/practice-sessions', {
          'operation_id': _inlineIds[entry.key] ?? operationUuid(),
          'lesson_id': lessonId,
          'practice_block_id': entry.key,
          'chord_sequence': p.block.chords,
          'elapsed_ms': p.elapsed.inMilliseconds.clamp(0, 14400000),
          'bpm': null,
          'beats_per_chord': null,
          'expected_changes': p.changes,
          'successful_changes': p.changes,
          'missed_changes': 0,
          'confirmation': 'manual'
        });
      } catch (_) {
        _inlineSubmitted.remove(entry.key);
      }
    }
  }

  Future<void> _openClock() async {
    final generation = ++_clockGeneration;
    final session = _session;
    final id = await _persistence.begin('lesson', widget.lesson.id);
    if (!_disposed &&
        mounted &&
        identical(session, _session) &&
        generation == _clockGeneration) {
      _operation = id;
    }
  }

  Future<void> _checkpoint() async {
    ++_clockGeneration;
    _learningClock.stop();
    final session = _session, uid = widget.userId;
    final operation = _operation ?? operationUuid();
    _operation = null;
    final elapsed = _learningClock.elapsedMilliseconds;
    _learningClock.reset();
    unawaited(_saveInline());
    if (!_disposed && !_summary && _foreground) {
      _learningClock.start();
      unawaited(_openClock());
    }
    try {
      await _persistence.saveLesson(uid, widget.lesson.id,
          session.result.completedBlockIds, elapsed, operation);
    } catch (_) {
      /* Sync state is shown; no successful server save is claimed. */
    }
  }

  Future<void> _restore() async {
    final session = _session;
    try {
      final rows = await _persistence.get('lessons/${widget.lesson.id}');
      if (mounted &&
          identical(session, _session) &&
          rows is List &&
          rows.isNotEmpty) {
        final allowed = session.blocks.map((b) => b.id).toSet();
        setState(() => session.completed.addAll(
            (rows.first['completed_block_ids'] as List)
                .cast<String>()
                .where(allowed.contains)));
      }
    } catch (_) {/* Existing offline completion remains usable and queued. */}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _persistence = ref.read(progressServiceProvider);
    _initialize();
    unawaited(_restore());
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (_session.practices.values.any((p) => p.hasActiveClock)) {
        if (mounted) {
          setState(() {
            for (final p in _session.practices.values) {
              if (p.hasActiveClock && !p.running) p.pause();
            }
          });
        }
      }
    });
  }

  void _initialize() {
    final content = widget.lesson.content;
    final blocks = content == null
        ? [
            TextLessonBlock('legacy-markdown', 0, 'Hướng dẫn luyện tập',
                widget.lesson.contentMarkdown)
          ]
        : content.blocks;
    _session = LessonSession(widget.lesson.id, blocks);
    _inlineIds.clear();
    _inlineSubmitted.clear();
    _inlineVersions.clear();
    _learningClock
      ..reset()
      ..start();
    unawaited(_openClock());
    _summary = false;
  }

  @override
  void didUpdateWidget(covariant InteractiveLessonPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep the session document when a rebuild decodes an equivalent new DTO.
    if (oldWidget.userId != widget.userId ||
        oldWidget.lesson.id != widget.lesson.id) {
      _session.pause();
      _initialize();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state != AppLifecycleState.resumed) {
      setState(_session.pause);
      unawaited(_checkpoint());
    } else {
      _learningClock.start();
      unawaited(_openClock());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_checkpoint());
    _ticker?.cancel();
    _session.pause();
    _learningClock.stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _move(int delta) {
    unawaited(_checkpoint());
    setState(() {
      _session.pause();
      _session.index += delta;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _session.result;
    final blocks = _session.blocks;
    final index = _session.index;
    final block = blocks[index];
    final sync = ref.watch(progressServiceProvider);
    return PageContent(children: [
      ListTile(
          title: Text(switch (sync.state) {
            ProgressSyncState.saving => 'Đang lưu…',
            ProgressSyncState.saved => 'Đã đồng bộ',
            ProgressSyncState.pending => 'Chờ đồng bộ',
            ProgressSyncState.failed => 'Đồng bộ thất bại'
          }),
          subtitle: sync.error == null ? null : Text(sync.error!),
          trailing: IconButton(
              onPressed: () => unawaited(sync.sync()),
              icon: const Icon(Icons.sync))),
      if (sync.offlineTime)
        const Text(
            'Đã lưu tiến độ ngoại tuyến. Thời gian chưa có đồng hồ máy chủ không được cộng vào thống kê.'),
      Text(widget.lesson.title,
          style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: DesignSpace.lg),
      LinearProgressIndicator(
          value: result.completedBlockIds.length / blocks.length),
      const SizedBox(height: DesignSpace.md),
      Text(
          'Đã hoàn thành ${result.completedBlockIds.length}/${blocks.length} block'),
      const SizedBox(height: DesignSpace.xl),
      if (_summary) ...[
        Text('Kết quả phiên học',
            style: Theme.of(context).textTheme.headlineSmall),
        Text(
            'Thời gian luyện tập: ${(result.practiceMilliseconds / 1000).floor()} giây'),
        Text('Số lượt chuyển hợp âm: ${result.chordChanges}'),
        Text('Quiz đã trả lời: ${result.quizSelections.length}'),
        const Text(
            'Tiến độ được lưu qua API; trạng thái đồng bộ hiển thị phía trên.'),
        const SizedBox(height: DesignSpace.lg),
        OutlinedButton(
            onPressed: () {
              setState(() => _summary = false);
              _learningClock.start();
              unawaited(_openClock());
            },
            child: const Text('Quay lại bài học')),
      ] else ...[
        Text('Bước ${index + 1}/${blocks.length}',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: DesignSpace.lg),
        Card(
            child: Padding(
                padding: const EdgeInsets.all(DesignSpace.xl),
                child: _render(block))),
        const SizedBox(height: DesignSpace.xl),
        Wrap(spacing: 12, runSpacing: 12, children: [
          OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(130, 52)),
              onPressed: index == 0 ? null : () => _move(-1),
              child: const Text('Quay lại')),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(160, 52)),
              onPressed: () => setState(() {
                    _session.acknowledge();
                    _session.pause();
                    if (index == blocks.length - 1) {
                      _summary = true;
                    } else {
                      _session.index++;
                    }
                    unawaited(_checkpoint());
                  }),
              child: Text(index == blocks.length - 1
                  ? 'Xem kết quả'
                  : 'Bước tiếp theo')),
        ]),
        const SizedBox(height: DesignSpace.md),
        const Text(
            'Có thể bỏ qua bước và quay lại. Quiz và luyện tập chỉ được tính khi đã thực hiện.'),
      ],
    ]);
  }

  Widget _render(LessonContentBlock block) {
    final titleStyle = Theme.of(context).textTheme.titleLarge;
    final children = <Widget>[];
    switch (block) {
      case TextLessonBlock():
        children.addAll([
          Text(block.title, style: titleStyle),
          const SizedBox(height: DesignSpace.md),
          LessonInstructions(block.text)
        ]);
        if (widget.lesson.content == null) {
          children.add(LessonDiagrams(
              widget.lesson.learningContent['chords'] as List? ?? []));
        }
      case ImageLessonBlock():
        children.addAll([
          Semantics(
              label: block.alt,
              image: true,
              child: LessonImage(
                  mediaId: block.mediaId,
                  userId: widget.userId,
                  height: 300,
                  fit: BoxFit.contain)),
          const SizedBox(height: DesignSpace.md),
          Text(block.alt),
          Text(block.caption),
        ]);
      case ChordLessonBlock():
        children.addAll([
          Text(block.name, style: titleStyle),
          ChordDiagram(
              name: block.name,
              voicing: ChordVoicing(
                  frets: block.positions,
                  fingers: block.fingers,
                  baseFret: block.baseFret),
              height: 250),
          Text(
              'Ngăn ${block.baseFret} · Dây 6 → 1 · O dây buông · X không đánh'),
          LessonInstructions(block.instructions),
        ]);
      case QuizLessonBlock():
        children.add(Text(block.question, style: titleStyle));
        for (final option in block.options) {
          final selected = _session.answers[block.id] == option.id;
          children.add(Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 56)),
                  icon: Icon(selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked),
                  onPressed: () =>
                      setState(() => _session.answers[block.id] = option.id),
                  label: Text(option.text))));
        }
        children.add(Text(_session.answers.containsKey(block.id)
            ? 'Đã trả lời'
            : 'Chọn một đáp án'));
        children.add(const Text(
            'Lựa chọn tạm thời trong phiên học. Chưa có kết quả chấm từ máy chủ.'));
      case PracticeLessonBlock():
        final practice = _session.practices[block.id]!;
        children.addAll([
          Text(block.title, style: titleStyle),
          LessonInstructions(block.instructions),
          Text('Hợp âm: ${block.chords.join(' → ')}'),
          Text(
              '${practice.remainingSeconds ~/ 60}:${(practice.remainingSeconds % 60).toString().padLeft(2, '0')}',
              key: const Key('practice-countdown'),
              style: Theme.of(context).textTheme.displayMedium),
          Text(
              'Hiện tại: ${practice.currentChord} · Tiếp theo: ${practice.nextChord}'),
          Text('Đã chuyển: ${practice.changes}/${block.targetChanges}'),
          OutlinedButton.icon(
              onPressed: () async {
                setState(_session.pause);
                _learningClock.stop();
                final persistence = ref.read(progressServiceProvider);
                final owner = widget.userId;
                final session = _session;
                final practiceId =
                    await persistence.begin('practice', widget.lesson.id);
                if (!mounted ||
                    widget.userId != owner ||
                    !identical(session, _session)) {
                  return;
                }
                final result = await Navigator.of(context)
                    .push<PracticeSessionResult>(MaterialPageRoute(
                        builder: (_) => MetronomeScreen(
                            practiceBlock: block,
                            diagrams: _session.blocks
                                .whereType<ChordLessonBlock>()
                                .toList())));
                if (mounted &&
                    owner == widget.userId &&
                    identical(session, _session) &&
                    result != null) {
                  setState(() => practice.accept(result));
                  try {
                    await persistence.savePractice(owner, result, practiceId,
                        lessonId: widget.lesson.id, blockId: block.id);
                  } catch (_) {}
                  unawaited(_checkpoint());
                }
                if (mounted &&
                    owner == widget.userId &&
                    identical(session, _session)) {
                  _learningClock.start();
                }
              },
              icon: const Icon(Icons.graphic_eq),
              label: const Text('Luyện chuyển hợp âm theo nhịp')),
          if (practice.advancedResult != null)
            Text(
                'Studio: ${practice.advancedResult!.successful}/${practice.advancedResult!.expected} lượt · Bỏ lỡ: ${practice.advancedResult!.missed}'),
          Wrap(spacing: 12, runSpacing: 12, children: [
            FilledButton(
                onPressed: practice.remainingSeconds == 0
                    ? null
                    : () => setState(() {
                          if (practice.running) {
                            practice.pause();
                          } else {
                            practice.start();
                            if (!_inlineIds.containsKey(block.id)) {
                              final session = _session;
                              final version = _inlineVersions[block.id] ?? 0;
                              unawaited(_persistence
                                  .begin('practice', widget.lesson.id)
                                  .then((id) {
                                if (!_disposed &&
                                    identical(session, _session) &&
                                    version ==
                                        (_inlineVersions[block.id] ?? 0)) {
                                  _inlineIds[block.id] = id;
                                }
                              }));
                            }
                          }
                        }),
                style: FilledButton.styleFrom(minimumSize: const Size(130, 52)),
                child: Text(practice.running
                    ? 'Tạm dừng'
                    : practice.elapsed == Duration.zero
                        ? 'Bắt đầu'
                        : 'Tiếp tục')),
            OutlinedButton(
                onPressed: () => setState(() {
                      practice.reset();
                      _inlineIds.remove(block.id);
                      _inlineSubmitted.remove(block.id);
                      _inlineVersions[block.id] =
                          (_inlineVersions[block.id] ?? 0) + 1;
                    }),
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(130, 52)),
                child: const Text('Đặt lại')),
          ]),
          const SizedBox(height: DesignSpace.md),
          FilledButton.tonal(
              onPressed: practice.running
                  ? () => setState(practice.confirmChange)
                  : null,
              style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 56)),
              child: const Text('Đã chuyển hợp âm thành công')),
          Text(practice.complete
              ? 'Đã hoàn thành luyện tập'
              : 'Hoàn thành khi hết thời gian và đạt mục tiêu chuyển hợp âm.'),
          const Text(
              'Bạn tự xác nhận số lượt chuyển; ứng dụng không nhận diện âm thanh.'),
        ]);
      case UnsupportedLessonBlock():
        children.add(const Text(
            'Loại nội dung này chưa được hỗ trợ. Hãy cập nhật ứng dụng.'));
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

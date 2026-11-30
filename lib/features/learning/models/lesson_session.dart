import 'lesson_content.dart';
import '../../practice/models/practice_session_result.dart';

/// Session snapshot consumed by Player persistence checkpoints. Quiz choices
/// stay local; completion IDs and manual practice results use the Progress API.
class LessonSessionResult {
  LessonSessionResult(
      {required this.lessonId,
      required Set<String> completed,
      required Map<String, String> answers,
      required this.practiceMilliseconds,
      required this.chordChanges,
      required this.totalBlocks,
      Map<String, PracticeSessionResult> practiceResults = const {}})
      : completedBlockIds = Set.unmodifiable(completed),
        practiceResults = Map.unmodifiable(practiceResults),
        quizSelections = Map.unmodifiable(answers);
  final String lessonId;
  final Set<String> completedBlockIds;
  final Map<String, String> quizSelections;
  final Map<String, PracticeSessionResult> practiceResults;
  final int practiceMilliseconds, chordChanges, totalBlocks;
  Map<String, Object> toJson() => {
        'version': 1,
        'lesson_id': lessonId,
        'completed_block_ids': completedBlockIds.toList(),
        'total_blocks': totalBlocks,
        'quiz_selections': quizSelections,
        'practice_milliseconds': practiceMilliseconds,
        'chord_changes': chordChanges,
        'practice_results':
            practiceResults.map((id, result) => MapEntry(id, result.toJson())),
      };
}

class PracticeSession {
  PracticeSession(this.block, this.now);
  final PracticeLessonBlock block;
  final Duration Function() now;
  Duration _accumulated = Duration.zero;
  Duration _previousElapsed = Duration.zero;
  int _previousChanges = 0;
  Duration? _started;
  int changes = 0;
  PracticeSessionResult? advancedResult;
  void accept(PracticeSessionResult result) {
    pause();
    advancedResult = result;
    _previousElapsed += Duration(milliseconds: result.elapsedMilliseconds);
    _previousChanges += result.successful;
  }

  Duration get duration => Duration(seconds: block.durationSeconds);
  Duration get elapsed {
    final value =
        _accumulated + (_started == null ? Duration.zero : now() - _started!);
    return value > duration ? duration : value;
  }

  int get remainingSeconds =>
      ((duration - elapsed).inMilliseconds / 1000).ceil();
  bool get running => _started != null && elapsed < duration;
  bool get hasActiveClock => _started != null;
  bool get complete =>
      (elapsed >= duration && changes >= block.targetChanges) ||
      (advancedResult != null &&
          advancedResult!.elapsedMilliseconds >= duration.inMilliseconds &&
          advancedResult!.successful >= block.targetChanges);
  Duration get totalElapsed => _previousElapsed + elapsed;
  int get totalChanges => _previousChanges + changes;
  String get currentChord => block.chords[changes % block.chords.length];
  String get nextChord => block.chords[(changes + 1) % block.chords.length];
  void start() {
    if (!running && elapsed < duration) _started = now();
  }

  void pause() {
    _accumulated = elapsed;
    _started = null;
  }

  void reset() {
    advancedResult = null;
    _previousElapsed += elapsed;
    _previousChanges += changes;
    _accumulated = Duration.zero;
    _started = null;
    changes = 0;
  }

  void confirmChange() {
    if (running) changes++;
  }
}

class LessonSession {
  LessonSession(this.lessonId, this.blocks, {Duration Function()? now}) {
    final clock = Stopwatch()..start();
    final readClock = now ?? () => clock.elapsed;
    for (final block in blocks.whereType<PracticeLessonBlock>()) {
      practices[block.id] = PracticeSession(block, readClock);
    }
  }
  final String lessonId;
  final List<LessonContentBlock> blocks;
  final completed = <String>{};
  final answers = <String, String>{};
  final practices = <String, PracticeSession>{};
  int index = 0;
  void pause() {
    for (final practice in practices.values) {
      practice.pause();
    }
  }

  void acknowledge() {
    final block = blocks[index];
    if (block is TextLessonBlock ||
        block is ImageLessonBlock ||
        block is ChordLessonBlock) {
      completed.add(block.id);
    }
  }

  LessonSessionResult get result => LessonSessionResult(
        lessonId: lessonId,
        completed: {
          ...completed,
          ...answers.keys,
          ...practices.entries.where((e) => e.value.complete).map((e) => e.key)
        },
        answers: answers,
        practiceMilliseconds: practices.values
            .fold(0, (sum, p) => sum + p.totalElapsed.inMilliseconds),
        chordChanges:
            practices.values.fold(0, (sum, p) => sum + p.totalChanges),
        totalBlocks: blocks.length,
        practiceResults: {
          for (final entry in practices.entries)
            if (entry.value.advancedResult != null)
              entry.key: entry.value.advancedResult!
        },
      );
}

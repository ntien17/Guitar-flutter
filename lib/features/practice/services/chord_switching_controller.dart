import 'package:flutter/foundation.dart';
import '../models/metronome_settings.dart';
import '../models/practice_session_result.dart';
import 'metronome_service.dart';

enum PracticeDifficulty {
  beginner(8, 60, 'Beginner'),
  intermediate(4, 90, 'Intermediate'),
  advanced(2, 120, 'Advanced');

  const PracticeDifficulty(this.beats, this.bpm, this.label);
  final int beats, bpm;
  final String label;
}

class ChordSwitchingController extends ChangeNotifier {
  ChordSwitchingController(this.metro,
      {required List<String> sequence, this.durationSeconds = 60})
      : sequence = List.unmodifiable(sequence) {
    metro.frame.addListener(_beat);
    metro.addListener(_transport);
  }
  final MetronomeController metro;
  final List<String> sequence;
  final int durationSeconds;
  int beatsPerChord = 8, countdown = 4, expected = 0;
  final _confirmed = <int>{};
  bool started = false, finished = false;
  int? _origin, _activeOrigin;
  double _accumulated = 0;
  double? _activeAt;
  int get successful => _confirmed.length;
  String get current => sequence[expected % sequence.length];
  String get next => sequence[(expected + 1) % sequence.length];
  double get elapsed =>
      (_accumulated + (_activeAt == null ? 0 : metro.now - _activeAt!))
          .clamp(0, durationSeconds.toDouble());
  bool get canConfirm =>
      started &&
      !finished &&
      metro.playing &&
      countdown == 0 &&
      expected > 0 &&
      !_confirmed.contains(expected);
  PracticeSessionResult get result => PracticeSessionResult(
      sequence: sequence,
      elapsedMilliseconds: (elapsed * 1000).round(),
      expected: expected,
      successful: successful,
      beatsPerChord: beatsPerChord,
      bpm: metro.requested.bpm);
  void difficulty(PracticeDifficulty level) {
    if (started) return;
    beatsPerChord = level.beats;
    metro.configure(metro.requested.copyWith(bpm: level.bpm));
    notifyListeners();
  }

  Future<void> start() async {
    if (finished || sequence.length < 2) return;
    if (!started) {
      metro.stop();
      metro.configure(metro.requested.copyWith(mode: RhythmMode.normal));
      started = true;
    }
    await metro.start();
    notifyListeners();
  }

  void _transport() {
    if (!started || finished) return;
    if (metro.transport == MetronomeTransport.stopped) {
      _clear();
      notifyListeners();
      return;
    }
    if (!metro.playing) {
      if (_activeAt != null) {
        _accumulated = elapsed;
        _activeAt = null;
      }
    } else if (countdown == 0 && _activeAt == null) {
      _activeAt = metro.now;
    }
    notifyListeners();
  }

  void _beat() {
    final frame = metro.frame.value;
    if (!started || finished || frame == null || !metro.playing) return;
    _origin ??= frame.ordinal;
    final passed = frame.ordinal - _origin!;
    countdown = (4 - passed).clamp(0, 4);
    if (countdown == 0) {
      _activeOrigin ??= frame.ordinal;
      _activeAt ??= frame.at;
      if (elapsed >= durationSeconds) {
        finish();
        return;
      }
      expected = (frame.ordinal - _activeOrigin!) ~/ beatsPerChord;
    }
    refresh();
    notifyListeners();
  }

  void confirm() {
    if (canConfirm) {
      _confirmed.add(expected);
      notifyListeners();
    }
  }

  void pause() => metro.pause();
  void refresh() {
    if (started && !finished && elapsed >= durationSeconds) finish();
  }

  void finish() {
    if (!started || finished) return;
    _accumulated = elapsed;
    _activeAt = null;
    finished = true;
    metro.pause();
    notifyListeners();
  }

  void reset() {
    _clear();
    metro.stop();
    notifyListeners();
  }

  void _clear() {
    started = false;
    finished = false;
    _activeAt = null;
    _accumulated = 0;
    _origin = null;
    _activeOrigin = null;
    countdown = 4;
    expected = 0;
    _confirmed.clear();
  }

  @override
  void dispose() {
    metro.frame.removeListener(_beat);
    metro.removeListener(_transport);
    super.dispose();
  }
}

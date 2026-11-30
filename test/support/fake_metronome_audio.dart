import 'dart:async';
import 'package:guitar_learning/core/platform/metronome_audio_engine.dart';
import 'package:guitar_learning/features/practice/services/metronome_service.dart';

class FakeMetronomeAudio extends MetronomeAudioEngine {
  @override
  double now = 0;
  bool ready = true, closed = false;
  Completer<void>? pending;
  final scheduled = <ScheduledClick>[];
  final active = <ScheduledClick>[];
  int cancellations = 0, initializations = 0;
  @override
  bool get precise => true;
  @override
  bool get available => ready && !closed;
  @override
  String? get limitation => null;
  @override
  Future<void> initialize() async {
    initializations++;
    await pending?.future;
  }

  @override
  void schedule(ScheduledClick click) {
    scheduled.add(click);
    active.add(click);
  }

  @override
  void cancel() {
    cancellations++;
    active.clear();
  }

  @override
  Future<void> dispose() async {
    closed = true;
    cancel();
  }

  void advance(MetronomeController controller, double until) {
    while (now < until - .000001) {
      now = (now + .02).clamp(0, until);
      controller.pump();
    }
  }
}

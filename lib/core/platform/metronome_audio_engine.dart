import '../../features/practice/models/metronome_settings.dart';

class ScheduledClick {
  const ScheduledClick(this.at,
      {this.accent = false,
      this.secondary = false,
      this.gain = 1,
      this.sound = MetronomeSound.click});
  final double at, gain;
  final bool accent, secondary;
  final MetronomeSound sound;
}

abstract class MetronomeAudioEngine {
  double get now;
  bool get precise;
  bool get available;
  String? get limitation;
  void Function()? onInterruption;
  Future<void> initialize();
  void schedule(ScheduledClick click);
  void cancel();
  Future<void> dispose();
}

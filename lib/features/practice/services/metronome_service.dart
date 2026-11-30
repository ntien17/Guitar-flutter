import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/platform/metronome_audio_engine.dart';
import '../models/metronome_settings.dart';

enum MetronomeTransport { stopped, starting, playing, paused }

class BeatFrame {
  const BeatFrame(
      this.ordinal, this.beat, this.at, this.duration, this.settings,
      {int? patternOrdinal})
      : patternOrdinal = patternOrdinal ?? ordinal;
  final int ordinal, beat, patternOrdinal;
  final double at, duration;
  final MetronomeSettings settings;
}

class MetronomeController extends ChangeNotifier {
  MetronomeController(
      {required this.audio,
      MetronomeSettings? settings,
      this.automaticPump = true})
      : settings = settings ?? MetronomeSettings() {
    audio.onInterruption = () {
      error = 'Âm thanh bị gián đoạn. Bấm Tiếp tục để thử lại.';
      pause();
    };
  }
  final MetronomeAudioEngine audio;
  final bool automaticPump;
  MetronomeSettings settings;
  MetronomeSettings? _pending;
  MetronomeTransport transport = MetronomeTransport.stopped;
  final frame = ValueNotifier<BeatFrame?>(null);
  final _clicks = <ScheduledClick>[];
  final _markers = Queue<BeatFrame>();
  Timer? _wake;
  double _next = 0;
  int _ordinal = 0, _generation = 0, _patternOrigin = 0;
  bool _disposed = false;
  String? error;
  MetronomeSettings get requested => _pending ?? settings;
  bool get playing => transport == MetronomeTransport.playing;
  double get now => audio.now;
  void configure(MetronomeSettings value) {
    if (_disposed) return;
    if (playing) {
      _pending = value;
    } else {
      if (_patternChanged(settings, value)) _patternOrigin = _ordinal;
      settings = value;
      _pending = null;
    }
    notifyListeners();
  }

  Future<void> start() async {
    if (_disposed || playing || transport == MetronomeTransport.starting) {
      return;
    }
    final generation = ++_generation;
    transport = MetronomeTransport.starting;
    error = null;
    notifyListeners();
    try {
      await audio.initialize();
      if (_disposed || generation != _generation) {
        return;
      }
      settings = requested;
      _pending = null;
      transport = MetronomeTransport.playing;
      _next = audio.now + .04;
      pump();
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      audio.cancel();
      transport = MetronomeTransport.paused;
      error =
          'Không mở được âm thanh. Kiểm tra âm lượng/quyền trình duyệt rồi bấm Tiếp tục.';
      notifyListeners();
    }
  }

  void pause() {
    if (_disposed) return;
    ++_generation;
    _wake?.cancel();
    audio.cancel();
    _clicks.clear();
    _markers.clear();
    _ordinal = frame.value == null ? 0 : frame.value!.ordinal + 1;
    if (_patternChanged(settings, requested)) _patternOrigin = _ordinal;
    settings = requested;
    _pending = null;
    transport = MetronomeTransport.paused;
    notifyListeners();
  }

  bool _patternChanged(MetronomeSettings a, MetronomeSettings b) =>
      a.signatureIndex != b.signatureIndex ||
      a.mode != b.mode ||
      a.ratioIndex != b.ratioIndex ||
      !listEquals(a.meters, b.meters);

  void stop() {
    if (_disposed) return;
    pause();
    _ordinal = 0;
    _patternOrigin = 0;
    frame.value = null;
    transport = MetronomeTransport.stopped;
    notifyListeners();
  }

  /// Timer only fills the queue; timestamps come from audio/monotonic clock.
  void pump() {
    if (_disposed || !playing) return;
    if (!audio.available) {
      audio.onInterruption?.call();
      return;
    }
    final now = audio.now;
    final interval = 60 / settings.bpm;
    if (now - _next > interval) {
      final skipped = ((now - _next) / interval).floor();
      _ordinal += skipped;
      _next += skipped * interval;
    }
    while (_next <= now + .1) {
      if (_pending != null) {
        if (_patternChanged(settings, _pending!)) {
          _patternOrigin = _ordinal;
        }
        settings = _pending!;
        _pending = null;
        notifyListeners();
      }
      final duration = 60 / settings.bpm;
      final patternOrdinal = _ordinal - _patternOrigin;
      final beat = patternOrdinal % settings.signature.beats;
      _markers.add(BeatFrame(_ordinal, beat, _next, duration, settings,
          patternOrdinal: patternOrdinal));
      _plan(_next, patternOrdinal, duration);
      _next += duration;
      _ordinal++;
    }
    _clicks.sort((a, b) => a.at.compareTo(b.at));
    while (_clicks.isNotEmpty && _clicks.first.at <= now + .1) {
      final click = _clicks.removeAt(0);
      if (click.at >= now - .02) {
        try {
          audio.schedule(click);
        } catch (_) {
          audio.onInterruption?.call();
          return;
        }
      }
    }
    while (_markers.isNotEmpty && _markers.first.at <= now) {
      frame.value = _markers.removeFirst();
    }
    if (automaticPump) {
      _wake?.cancel();
      _wake = Timer(const Duration(milliseconds: 20), pump);
    }
  }

  void _plan(double at, int ordinal, double duration) {
    final s = settings;
    void click(double fraction, BeatAccent accent,
        {bool secondary = false, bool sub = false}) {
      if (s.muted || accent == BeatAccent.mute) return;
      _clicks.add(ScheduledClick(at + fraction * duration,
          accent: accent == BeatAccent.accent,
          secondary: secondary,
          gain: s.volume *
              (sub
                  ? .3
                  : accent == BeatAccent.accent
                      ? 1
                      : .6),
          sound: s.sound));
    }

    switch (s.mode) {
      case RhythmMode.normal:
        final accent = s.beatAccents[ordinal % s.signature.beats];
        for (var sub = 0; sub < s.subdivision.parts; sub++) {
          click(
              sub / s.subdivision.parts,
              sub == 0
                  ? accent
                  : accent == BeatAccent.mute
                      ? BeatAccent.mute
                      : BeatAccent.normal,
              sub: sub > 0);
        }
      case RhythmMode.polyrhythm:
        final (a, b) = PolyrhythmController.ratios[s.ratioIndex];
        final phase = ordinal % b;
        if (s.layerA) {
          for (final offset in PolyrhythmController.offsets(a, b, phase)) {
            click(
                offset,
                phase == 0 && offset == 0
                    ? BeatAccent.accent
                    : BeatAccent.normal);
          }
        }
        if (s.layerB) {
          click(0, phase == 0 ? BeatAccent.accent : BeatAccent.normal,
              secondary: true);
        }
      case RhythmMode.polymeter:
        for (var i = 0; i < s.meters.length; i++) {
          if (i == 0 && !s.layerA || i == 1 && !s.layerB) continue;
          click(
              0,
              ordinal % s.meters[i] == 0
                  ? BeatAccent.accent
                  : BeatAccent.normal,
              secondary: i.isOdd);
        }
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    stop();
    _disposed = true;
    audio.onInterruption = null;
    frame.dispose();
    unawaited(audio.dispose());
    super.dispose();
  }
}

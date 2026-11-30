import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:audio_session/audio_session.dart' as session;
import 'metronome_audio_engine.dart';
import '../../features/practice/models/metronome_settings.dart';

MetronomeAudioEngine createEngine() => NativeMetronomeAudioEngine();

class NativeMetronomeAudioEngine extends MetronomeAudioEngine {
  final _clock = Stopwatch()..start();
  final _timers = <Timer>{};
  final _players = <String, List<AudioPlayer>>{};
  final _subscriptions = <StreamSubscription<dynamic>>[];
  bool _disposed = false, _ready = false;
  int _generation = 0;
  final _voices = <String, int>{};
  session.AudioSession? _session;
  Future<void>? _initializing;
  @override
  double get now => _clock.elapsedMicroseconds / 1000000;
  @override
  bool get precise => false;
  @override
  bool get available => _ready && !_disposed;
  @override
  String? get limitation =>
      'Native: lịch monotonic best-effort qua audioplayers; chưa có sample-accurate scheduling. Có thể jitter ở BPM cao hoặc nhiều lớp; cần kiểm tra thiết bị thật.';
  @override
  Future<void> initialize() async {
    if (_initializing != null) return _initializing!;
    final future = _initialize();
    _initializing = future;
    try {
      await future;
    } catch (_) {
      if (!_ready) await _release();
      rethrow;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _initialize() async {
    if (_disposed) throw StateError('Audio disposed');
    if (!_ready) {
      _session = await session.AudioSession.instance;
      await _session!
          .configure(const session.AudioSessionConfiguration.music());
      if (_disposed) return;
      _subscriptions.add(_session!.interruptionEventStream.listen((event) {
        if (event.begin) {
          cancel();
          onInterruption?.call();
        }
      }));
      _subscriptions.add(_session!.becomingNoisyEventStream.listen((_) {
        cancel();
        onInterruption?.call();
      }));
      for (final sound in MetronomeSound.values) {
        for (final accent in [false, true]) {
          for (final secondary in [false, true]) {
            final pool = _players['${sound.name}:$accent:$secondary'] = [];
            for (var i = 0; i < 2; i++) {
              if (_disposed) return;
              final player = AudioPlayer();
              pool.add(player);
              await player.setReleaseMode(ReleaseMode.stop);
              await player.setSource(BytesSource(
                  _sample(sound, accent, secondary),
                  mimeType: 'audio/wav'));
            }
          }
        }
      }
      _ready = true;
    }
    if (_disposed) return;
    if (!await _session!.setActive(true)) {
      throw StateError('Audio focus denied');
    }
    if (_disposed) await _session!.setActive(false);
  }

  @override
  void schedule(ScheduledClick click) {
    if (!available || click.gain <= 0) return;
    final generation = _generation;
    late final Timer timer;
    timer = Timer(
        Duration(
            microseconds:
                ((click.at - now) * 1000000).round().clamp(0, 10000000)), () {
      _timers.remove(timer);
      if (_disposed || generation != _generation || now - click.at > .08) {
        return;
      }
      final key = '${click.sound.name}:${click.accent}:${click.secondary}';
      final pool = _players[key]!;
      final voice = _voices[key] ?? 0;
      _voices[key] = voice + 1;
      unawaited(_play(pool[voice % pool.length], click.gain, generation));
    });
    _timers.add(timer);
  }

  Future<void> _play(AudioPlayer player, double volume, int generation) async {
    try {
      await player.setVolume(volume.clamp(0, 1));
      if (_disposed || generation != _generation) return;
      await player.seek(Duration.zero);
      if (_disposed || generation != _generation) return;
      await player.resume();
      if (_disposed || generation != _generation) await player.stop();
    } catch (_) {
      if (!_disposed && generation == _generation) onInterruption?.call();
    }
  }

  @override
  void cancel() {
    _generation++;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    for (final pool in _players.values) {
      for (final player in pool) {
        unawaited(player.stop().catchError((Object _) {}));
      }
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    cancel();
    await _release();
    await _session?.setActive(false);
  }

  Future<void> _release() async {
    final subscriptions = [..._subscriptions];
    final players = _players.values.expand((pool) => pool).toList();
    _subscriptions.clear();
    _players.clear();
    for (final sub in subscriptions) {
      await sub.cancel();
    }
    for (final player in players) {
      await player.dispose();
    }
  }

  Uint8List _sample(MetronomeSound sound, bool accent, bool secondary) {
    const rate = 22050, count = 992;
    final view = ByteData(44 + count * 2);
    void ascii(int offset, String text) {
      for (var i = 0; i < text.length; i++) {
        view.setUint8(offset + i, text.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    view.setUint32(4, 36 + count * 2, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    view.setUint32(16, 16, Endian.little);
    view.setUint16(20, 1, Endian.little);
    view.setUint16(22, 1, Endian.little);
    view.setUint32(24, rate, Endian.little);
    view.setUint32(28, rate * 2, Endian.little);
    view.setUint16(32, 2, Endian.little);
    view.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    view.setUint32(40, count * 2, Endian.little);
    final hz = (sound == MetronomeSound.wood ? 650 : 1300) *
        (accent ? 1.6 : 1) *
        (secondary ? .65 : 1);
    final random = math.Random(7);
    for (var i = 0; i < count; i++) {
      final t = i / rate,
          wave = sound == MetronomeSound.hat
              ? (random.nextDouble() * 2 - 1) * math.sin(2 * math.pi * hz * t)
              : math.sin(2 * math.pi * hz * t);
      view.setInt16(
          44 + i * 2,
          (wave *
                  math.exp(-t * (sound == MetronomeSound.wood ? 110 : 180)) *
                  21000)
              .round(),
          Endian.little);
    }
    return view.buffer.asUint8List();
  }
}

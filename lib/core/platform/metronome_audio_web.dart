import 'dart:js_interop';
import 'metronome_audio_engine.dart';

@JS('GuitarMetronomeAudio')
extension type _Audio._(JSObject _) implements JSObject {
  external factory _Audio();
  external double get now;
  external bool get available;
  external JSPromise<JSAny?> resume();
  external void schedule(
      double at, String sound, double gain, bool accent, bool secondary);
  external void cancel();
  external void close();
}
MetronomeAudioEngine createEngine() => WebMetronomeAudioEngine();

class WebMetronomeAudioEngine extends MetronomeAudioEngine {
  _Audio? _audio;
  @override
  double get now => _audio?.now ?? 0;
  @override
  bool get precise => true;
  @override
  bool get available => _audio?.available ?? true;
  @override
  String? get limitation =>
      'Web Audio cần thao tác Bắt đầu để mở âm thanh. Tab nền hoặc mất audio focus sẽ tạm dừng; độ trễ đầu ra tùy thiết bị.';
  @override
  Future<void> initialize() async {
    _audio ??= _Audio();
    await _audio!.resume().toDart;
    if (!available) throw StateError('Web Audio suspended');
  }

  @override
  void schedule(ScheduledClick click) => _audio?.schedule(
      click.at, click.sound.name, click.gain, click.accent, click.secondary);
  @override
  void cancel() => _audio?.cancel();
  @override
  Future<void> dispose() async {
    _audio?.close();
    _audio = null;
  }
}

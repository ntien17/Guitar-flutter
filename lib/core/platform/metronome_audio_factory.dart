import 'metronome_audio_engine.dart';
import 'metronome_audio_native.dart'
    if (dart.library.js_interop) 'metronome_audio_web.dart' as platform;

MetronomeAudioEngine createMetronomeAudioEngine() => platform.createEngine();

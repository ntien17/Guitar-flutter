import 'microphone_input.dart';
import 'microphone_native.dart';

// record_web 1.3 supports mono PCM16 streaming through its mic delegate.
// Browsers require HTTPS/localhost and an explicit user gesture/permission.
MicrophoneInput createMicrophoneInput() => RecordMicrophoneInput();

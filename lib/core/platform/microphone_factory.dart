import 'microphone_input.dart';
import 'microphone_unsupported.dart'
    if (dart.library.io) 'microphone_native.dart'
    if (dart.library.js_interop) 'microphone_web.dart' as platform;

MicrophoneInput createMicrophoneInput() => platform.createMicrophoneInput();

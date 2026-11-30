import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import 'microphone_input.dart';

MicrophoneInput createMicrophoneInput() {
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    return RecordMicrophoneInput();
  }
  return const UnavailableMicrophoneInput(
      'Microphone chỉ được chuẩn bị cho Android và iOS.');
}

class RecordMicrophoneInput implements MicrophoneInput {
  AudioRecorder? _recorder;

  @override
  bool get isSupported => true;
  @override
  String? get unavailableReason => null;

  @override
  Future<Stream<Uint8List>> startPcm16({required int sampleRate}) async {
    final recorder = _recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) {
      throw StateError('Chưa được cấp quyền microphone.');
    }
    if (!await recorder.isEncoderSupported(AudioEncoder.pcm16bits)) {
      throw UnsupportedError('Thiết bị không hỗ trợ thu PCM16.');
    }
    return recorder.startStream(RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: sampleRate,
      numChannels: 1,
    ));
  }

  @override
  Future<void> stop() async {
    await _recorder?.stop();
  }

  @override
  Future<void> dispose() async {
    await _recorder?.dispose();
    _recorder = null;
  }
}

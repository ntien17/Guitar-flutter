import 'dart:typed_data';

/// A mono PCM16 stream; DSP does not depend on a recording plugin.
abstract interface class MicrophoneInput {
  bool get isSupported;
  String? get unavailableReason;
  Future<Stream<Uint8List>> startPcm16({required int sampleRate});
  Future<void> stop();
  Future<void> dispose();
}

class UnavailableMicrophoneInput implements MicrophoneInput {
  const UnavailableMicrophoneInput(this.unavailableReason);

  @override
  final String unavailableReason;
  @override
  bool get isSupported => false;
  @override
  Future<Stream<Uint8List>> startPcm16({required int sampleRate}) async {
    throw UnsupportedError(unavailableReason);
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

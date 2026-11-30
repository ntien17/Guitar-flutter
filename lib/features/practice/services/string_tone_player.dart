import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';

/// Tổng hợp và phát âm thanh mẫu của từng dây đàn guitar khi người dùng chạm vào dây.
class StringTonePlayer {
  StringTonePlayer({AudioPlayer? player}) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;
  final Map<double, Uint8List> _cache = {};
  bool _disposed = false;

  Future<void> playFrequency(double frequency) async {
    if (_disposed) return;
    final wav = _cache.putIfAbsent(
      frequency,
      () => buildPluckedGuitarWav(frequency),
    );
    try {
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.play(BytesSource(wav, mimeType: 'audio/wav'));
    } catch (_) {
      // Bỏ qua lỗi phát âm thanh trên môi trường không hỗ trợ audio output.
    }
  }

  /// Tạo buffer WAV 16-bit mono mô phỏng tiếng gảy dây đàn (fundamental + harmonics + decay).
  static Uint8List buildPluckedGuitarWav(
    double frequency, {
    int sampleRate = 22050,
    double durationSeconds = 1.35,
  }) {
    final sampleCount = (sampleRate * durationSeconds).round();
    final dataSize = sampleCount * 2;
    final buffer = ByteData(44 + dataSize);

    // RIFF header
    void writeAscii(int offset, String value) {
      for (int i = 0; i < value.length; i++) {
        buffer.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // PCM format
    buffer.setUint16(22, 1, Endian.little); // Mono
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little);
    buffer.setUint16(32, 2, Endian.little); // Block align
    buffer.setUint16(34, 16, Endian.little); // Bits per sample
    writeAscii(36, 'data');
    buffer.setUint32(40, dataSize, Endian.little);

    const attackSamples = 220; // ~10ms soft attack
    for (int i = 0; i < sampleCount; i++) {
      final t = i / sampleRate;
      final attack = i < attackSamples ? i / attackSamples : 1.0;
      final env = attack * math.exp(-3.2 * t);
      final w = 2.0 * math.pi * frequency * t;
      // Mô phỏng âm sắc dây đàn với hài bậc 1..4 suy giảm tự nhiên
      final raw = 0.62 * math.sin(w) +
          0.24 * math.sin(2 * w) * math.exp(-1.5 * t) +
          0.10 * math.sin(3 * w) * math.exp(-2.8 * t) +
          0.04 * math.sin(4 * w) * math.exp(-4.0 * t);
      final pcm = (raw * env * 28000).round().clamp(-32767, 32767);
      buffer.setInt16(44 + i * 2, pcm, Endian.little);
    }
    return buffer.buffer.asUint8List();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _player.dispose();
    } catch (_) {}
  }
}

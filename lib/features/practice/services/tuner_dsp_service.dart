// lib/features/practice/services/tuner_dsp_service.dart
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/platform/microphone_factory.dart';
import '../../../core/platform/microphone_input.dart';

class GuitarStringSpec {
  const GuitarStringSpec(this.stringNumber, this.noteName, this.frequency);
  final int stringNumber;
  final String noteName;
  final double frequency;
}

class TunerResult {
  final double detectedFrequency;
  final double targetFrequency;
  final double diffHz;
  final double toleranceHz;
  final double amplitude;
  final int? stringNumber;
  final String? noteName;
  final String status; // 'Thấp (Căng thêm)', 'Cao (Nới dây)', 'Đúng cao độ!'

  TunerResult({
    required this.detectedFrequency,
    required this.targetFrequency,
    required this.diffHz,
    this.toleranceHz = TunerDspService.defaultToleranceHz,
    this.amplitude = 0.0,
    this.stringNumber,
    this.noteName,
    required this.status,
  });

  bool get isInTune => diffHz.abs() <= toleranceHz;
}

class TunerDspService {
  TunerDspService({MicrophoneInput? microphone})
      : _microphone = microphone ?? createMicrophoneInput();

  static const double defaultToleranceHz = 1.2;
  static const double autoDetectMaxHzDiff = 20.0;
  static const List<GuitarStringSpec> standardStrings = [
    GuitarStringSpec(6, 'E2', 82.41),
    GuitarStringSpec(5, 'A2', 110.0),
    GuitarStringSpec(4, 'D3', 146.83),
    GuitarStringSpec(3, 'G3', 196.0),
    GuitarStringSpec(2, 'B3', 246.94),
    GuitarStringSpec(1, 'E4', 329.63),
  ];

  final MicrophoneInput _microphone;
  bool get isSupported => _microphone.isSupported;
  String? get unavailableReason => _microphone.unavailableReason;
  StreamSubscription<Uint8List>? _audioSub;
  final _resultController = StreamController<TunerResult>.broadcast();
  final _waveformController = StreamController<List<double>>.broadcast();

  Stream<TunerResult> get tunerStream => _resultController.stream;
  Stream<List<double>> get waveformStream => _waveformController.stream;
  static const int sampleRate = 44100;
  final List<double> _buffer = [];
  bool _disposed = false;
  int _generation = 0;
  double? _targetFrequency;
  double _toleranceHz = defaultToleranceHz;

  void setTargetFrequency(double? targetFrequency) {
    _targetFrequency = targetFrequency;
  }

  void setToleranceHz(double toleranceHz) {
    _toleranceHz = toleranceHz;
  }

  static GuitarStringSpec closestString(double frequency) {
    var best = standardStrings.first;
    var bestDist = (math.log(frequency / best.frequency)).abs();
    for (final s in standardStrings.skip(1)) {
      final dist = (math.log(frequency / s.frequency)).abs();
      if (dist < bestDist) {
        best = s;
        bestDist = dist;
      }
    }
    return best;
  }

  /// Xác định dây đàn gần nhất trong ngưỡng ±[maxHzDiff] Hz (mặc định ±20 Hz).
  static GuitarStringSpec? matchStringWithinHz(
    double frequency, {
    double maxHzDiff = autoDetectMaxHzDiff,
  }) {
    GuitarStringSpec? best;
    var bestDiff = double.infinity;
    for (final s in standardStrings) {
      final diff = (frequency - s.frequency).abs();
      if (diff < bestDiff) {
        best = s;
        bestDiff = diff;
      }
    }
    if (best != null && bestDiff <= maxHzDiff) return best;
    return null;
  }

  Future<void> startListening([
    double? targetFrequency,
    double toleranceHz = defaultToleranceHz,
  ]) async {
    if (_disposed) throw StateError('Tuner đã đóng.');
    if (!isSupported) throw UnsupportedError(unavailableReason!);
    await stopListening();
    _targetFrequency = targetFrequency;
    _toleranceHz = toleranceHz;
    final generation = _generation;
    final stream = await _microphone.startPcm16(sampleRate: sampleRate);
    if (_disposed || generation != _generation) {
      await _microphone.stop();
      return;
    }

    _audioSub = stream.listen((Uint8List bytes) {
      if (_disposed || generation != _generation) return;
      final pcm = _pcm16ToDouble(bytes);
      if (pcm.isNotEmpty) {
        _waveformController.add(_downsampleWaveform(pcm, 44));
      }
      _buffer.addAll(pcm);
      if (_buffer.length < 2048) return;
      final samples = _buffer.sublist(_buffer.length - 2048);
      _buffer.clear();
      final rms = _computeRms(samples);
      final freq = _estimatePitchYin(samples, sampleRate);

      if (freq != null && freq >= 55.0 && freq <= 400.0) {
        final matched = _targetFrequency == null
            ? matchStringWithinHz(freq)
            : standardStrings
                .where((s) => (s.frequency - _targetFrequency!).abs() < 0.5)
                .firstOrNull;
        final target = _targetFrequency ??
            matched?.frequency ??
            closestString(freq).frequency;
        final diff = freq - target;
        String status;
        if (_targetFrequency == null && matched == null) {
          status = 'Ngoài ngưỡng ±20 Hz các dây đàn';
        } else if (diff.abs() <= _toleranceHz) {
          status = 'Đúng cao độ!';
        } else if (diff < -_toleranceHz) {
          status = 'Dây đang thấp (Căng thêm)';
        } else {
          status = 'Dây đang cao (Nới dây)';
        }

        _resultController.add(TunerResult(
          detectedFrequency: double.parse(freq.toStringAsFixed(2)),
          targetFrequency: target,
          diffHz: double.parse(diff.toStringAsFixed(2)),
          toleranceHz: _toleranceHz,
          amplitude: rms.clamp(0.0, 1.0),
          stringNumber: matched?.stringNumber,
          noteName: matched?.noteName,
          status: status,
        ));
      }
    }, onError: (Object error) {
      if (!_disposed) _resultController.addError(error);
    });
  }

  List<double> _downsampleWaveform(List<double> samples, int pointCount) {
    if (samples.isEmpty || pointCount <= 0) {
      return List<double>.filled(pointCount, 0.0);
    }
    final step = math.max(1, samples.length ~/ pointCount);
    final result = <double>[];
    for (int i = 0; i < pointCount; i++) {
      final start = i * step;
      if (start >= samples.length) {
        result.add(0.0);
        continue;
      }
      final end = math.min(samples.length, start + step);
      double peak = 0.0;
      for (int j = start; j < end; j++) {
        if (samples[j].abs() > peak.abs()) {
          peak = samples[j];
        }
      }
      result.add((peak * 2.5).clamp(-1.0, 1.0));
    }
    return result;
  }

  double _computeRms(List<double> buffer) {
    if (buffer.isEmpty) return 0.0;
    double rms = 0;
    for (final s in buffer) {
      rms += s * s;
    }
    return math.sqrt(rms / buffer.length);
  }

  List<double> _pcm16ToDouble(Uint8List bytes) {
    final byteData = ByteData.sublistView(bytes);
    final length = bytes.length ~/ 2;
    final List<double> samples = List.filled(length, 0.0);
    for (int i = 0; i < length; i++) {
      samples[i] = byteData.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return samples;
  }

  /// Thuật toán YIN / Normalized Autocorrelation tìm tần số cơ bản f0
  double? _estimatePitchYin(List<double> buffer, int sampleRate) {
    if (buffer.length < 4) return null;
    // Kiểm tra ngưỡng năng lượng âm thanh (RMS) để lọc tiếng ồn nền
    double rms = 0;
    for (final s in buffer) {
      rms += s * s;
    }
    rms = math.sqrt(rms / buffer.length);
    if (rms < 0.015) return null; // Âm quá nhỏ

    final int halfLen = math.min(buffer.length ~/ 2, 1024);
    final List<double> yinBuffer = List.filled(halfLen, 0.0);

    // Bước 1: Hàm sai biệt (Difference function)
    for (int tau = 1; tau < halfLen; tau++) {
      double sum = 0;
      for (int i = 0; i < halfLen; i++) {
        final delta = buffer[i] - buffer[i + tau];
        sum += delta * delta;
      }
      yinBuffer[tau] = sum;
    }

    // Bước 2: Chuẩn hóa trung bình tích lũy (CMNDF)
    yinBuffer[0] = 1.0;
    double runningSum = 0;
    for (int tau = 1; tau < halfLen; tau++) {
      runningSum += yinBuffer[tau];
      yinBuffer[tau] = runningSum == 0 ? 1 : yinBuffer[tau] * tau / runningSum;
    }

    // Bước 3: Tìm ngưỡng cực tiểu đầu tiên (Threshold = 0.15)
    const double threshold = 0.15;
    int tauEstimate = -1;
    for (int tau = 2; tau < halfLen; tau++) {
      if (yinBuffer[tau] < threshold) {
        while (tau + 1 < halfLen && yinBuffer[tau + 1] < yinBuffer[tau]) {
          tau++;
        }
        tauEstimate = tau;
        break;
      }
    }

    if (tauEstimate == -1) return null;
    double betterTau = tauEstimate.toDouble();
    if (tauEstimate > 0 && tauEstimate + 1 < halfLen) {
      final s0 = yinBuffer[tauEstimate - 1];
      final s1 = yinBuffer[tauEstimate];
      final s2 = yinBuffer[tauEstimate + 1];
      final denom = 2 * (2 * s1 - s2 - s0);
      if (denom.abs() > 1e-9) {
        betterTau = tauEstimate + (s2 - s0) / denom;
      }
    }
    return sampleRate / betterTau;
  }

  Future<void> stopListening() async {
    _generation++;
    await _audioSub?.cancel();
    _audioSub = null;
    _buffer.clear();
    await _microphone.stop();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stopListening();
    await _resultController.close();
    await _waveformController.close();
    await _microphone.dispose();
  }
}

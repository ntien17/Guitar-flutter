import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/core/platform/microphone_factory.dart';
import 'package:guitar_learning/core/platform/metronome_audio_engine.dart';
import 'package:guitar_learning/core/platform/microphone_input.dart';
import 'package:guitar_learning/core/platform/reminder_factory.dart';
import 'package:guitar_learning/core/platform/reminder_scheduler.dart';
import 'package:guitar_learning/features/practice/services/string_tone_player.dart';
import 'package:guitar_learning/features/practice/services/tuner_dsp_service.dart';
import 'package:guitar_learning/features/practice/services/metronome_service.dart';
import 'package:guitar_learning/features/reminders/services/notification_service.dart';

void main() {
  test(
      'Tuner buffers short PCM chunks and detects low E without empty-frame errors',
      () async {
    final mic = _PcmMicrophone();
    final tuner = TunerDspService(microphone: mic);
    await tuner.startListening(82.41);
    final detected = tuner.tunerStream.first;
    mic.frames.add(Uint8List(0));
    for (var chunk = 0; chunk < 8; chunk++) {
      final bytes = Uint8List(512 * 2);
      final view = ByteData.sublistView(bytes);
      for (var i = 0; i < 512; i++) {
        view.setInt16(
            i * 2,
            (16000 * math.sin(2 * math.pi * 82.41 * (chunk * 512 + i) / 44100))
                .round(),
            Endian.little);
      }
      mic.frames.add(bytes);
    }
    expect(
        (await detected.timeout(const Duration(seconds: 2))).detectedFrequency,
        closeTo(82.41, 2));
    await tuner.dispose();
  });
  test(
      'Tuner auto-detects strings continuously across 6 strings with tolerance',
      () async {
    final mic = _PcmMicrophone();
    final tuner = TunerDspService(microphone: mic);
    await tuner.startListening(null, 1.5);
    final results = <TunerResult>[];
    final sub = tuner.tunerStream.listen(results.add);
    void feed(double freq) {
      for (var chunk = 0; chunk < 6; chunk++) {
        final bytes = Uint8List(512 * 2);
        final view = ByteData.sublistView(bytes);
        for (var i = 0; i < 512; i++) {
          view.setInt16(
              i * 2,
              (16000 * math.sin(2 * math.pi * freq * (chunk * 512 + i) / 44100))
                  .round(),
              Endian.little);
        }
        mic.frames.add(bytes);
      }
    }

    feed(82.41);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    feed(110.0);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(results.any((r) => r.stringNumber == 6 && r.isInTune), isTrue);
    expect(results.any((r) => r.stringNumber == 5 && r.isInTune), isTrue);
    await sub.cancel();
    await tuner.dispose();
  });
  test('Tuner matches strings within +/- 20 Hz and streams real-time waveform',
      () async {
    expect(TunerDspService.matchStringWithinHz(95.0)?.stringNumber, 6);
    expect(TunerDspService.matchStringWithinHz(315.0)?.stringNumber, 1);
    expect(TunerDspService.matchStringWithinHz(280.0), isNull);

    final wav = StringTonePlayer.buildPluckedGuitarWav(82.41);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');

    final mic = _PcmMicrophone();
    final tuner = TunerDspService(microphone: mic);
    await tuner.startListening();
    final waveFuture = tuner.waveformStream.first;
    final bytes = Uint8List(512 * 2);
    final view = ByteData.sublistView(bytes);
    for (var i = 0; i < 512; i++) {
      view.setInt16(
          i * 2,
          (12000 * math.sin(2 * math.pi * 82.41 * i / 44100)).round(),
          Endian.little);
    }
    mic.frames.add(bytes);
    final wave = await waveFuture.timeout(const Duration(seconds: 2));
    expect(wave.length, 44);
    expect(wave.any((v) => v.abs() > 0.1), isTrue);
    await tuner.dispose();
  });
  test(
      'Closing tuner during microphone permission wait does not attach a late stream',
      () async {
    final mic = _PcmMicrophone(delay: true);
    final tuner = TunerDspService(microphone: mic);
    final pending = tuner.startListening(110);
    await Future<void>.delayed(Duration.zero);
    await tuner.dispose();
    mic.permission.complete(mic.frames.stream);
    await pending;
    expect(mic.stops, greaterThanOrEqualTo(2));
  });
  test('Metronome initializes only on start and reports audio failure',
      () async {
    final audio = _FailingAudio();
    final metronome = MetronomeController(audio: audio);
    expect(audio.initialized, isFalse);
    expect(metronome.playing, isFalse);
    await metronome.start();
    expect(audio.initialized, isTrue);
    expect(metronome.playing, isFalse);
    expect(metronome.error, isNotNull);
    metronome.dispose();
  });
  test('Unavailable microphone rejects recording, emits no fake pitch',
      () async {
    final tuner = TunerDspService(
        microphone:
            const UnavailableMicrophoneInput('Microphone chưa hỗ trợ.'));
    final results = <Object>[];
    final subscription = tuner.tunerStream.listen(results.add);
    expect(tuner.isSupported, isFalse);
    await expectLater(tuner.startListening(82.41), throwsUnsupportedError);
    expect(results, isEmpty);
    await subscription.cancel();
    await tuner.dispose();
  });

  test('Unavailable notifications reject scheduling explicitly', () async {
    const scheduler = UnavailableReminderScheduler('Web chưa hỗ trợ.');
    await expectLater(scheduler.initialize(), throwsUnsupportedError);
    await expectLater(
        scheduler.scheduleWeeklyReminders(
            isEnabled: true,
            time: const TimeOfDay(hour: 18, minute: 0),
            daysOfWeek: [1]),
        throwsUnsupportedError);
  });

  test(
      'Web uses PCM microphone adapter and keeps native notifications unavailable',
      () async {
    final microphone = createMicrophoneInput();
    final scheduler = createReminderScheduler();
    expect(microphone.isSupported, isTrue);
    expect(scheduler.isSupported, isFalse);
    expect(NotificationService.isSupported, isFalse);
    // Actual permission/audio capture needs a browser gesture and hardware test.
    await expectLater(NotificationService.initialize(), throwsUnsupportedError);
    await microphone.dispose();
  }, skip: !kIsWeb);
}

class _PcmMicrophone implements MicrophoneInput {
  _PcmMicrophone({this.delay = false});
  final bool delay;
  final frames = StreamController<Uint8List>.broadcast();
  final permission = Completer<Stream<Uint8List>>();
  int stops = 0;
  @override
  bool get isSupported => true;
  @override
  String? get unavailableReason => null;
  @override
  Future<Stream<Uint8List>> startPcm16({required int sampleRate}) async =>
      delay ? permission.future : frames.stream;
  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> dispose() async {
    await frames.close();
  }
}

/// Test fixture only; never returned by production factories.
class _FailingAudio extends MetronomeAudioEngine {
  bool initialized = false;
  @override
  Future<void> initialize() async {
    initialized = true;
    throw StateError('Audio unavailable');
  }

  @override
  void schedule(ScheduledClick click) {}
  @override
  double get now => 0;
  @override
  bool get precise => false;
  @override
  bool get available => false;
  @override
  String? get limitation => 'Test';
  @override
  void cancel() {}
  @override
  Future<void> dispose() async {}
}

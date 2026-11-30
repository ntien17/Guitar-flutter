import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:guitar_learning/core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:guitar_learning/features/practice/models/metronome_settings.dart';
import 'package:guitar_learning/features/practice/services/metronome_service.dart';
import 'package:guitar_learning/features/practice/services/metronome_settings_store.dart';
import 'package:guitar_learning/features/practice/services/chord_switching_controller.dart';
import 'package:guitar_learning/features/practice/screens/metronome_screen.dart';
import 'package:guitar_learning/features/learning/models/lesson_content.dart';
import 'package:guitar_learning/features/learning/models/lesson_session.dart';
import 'support/fake_metronome_audio.dart';

void main() {
  for (final width in [360.0, 390.0, 768.0, 1200.0]) {
    testWidgets(
        'Practice Studio at $width with large text and expanded controls',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final audio = FakeMetronomeAudio();
      final router = GoRouter(initialLocation: '/metronome', routes: [
        GoRoute(
            path: '/metronome',
            builder: (_, __) =>
                MetronomeScreen(audio: audio, practiceMode: true))
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
          child:
              MaterialApp.router(theme: AppTheme.light, routerConfig: router)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bắt đầu luyện'));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Polyrhythm / Polymeter'));
      await tester.tap(find.text('Polyrhythm / Polymeter'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(audio.initializations, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }
  test(
      'signature change begins a new bar at safe boundary without resetting global beat count',
      () async {
    final audio = FakeMetronomeAudio();
    final c = MetronomeController(audio: audio, automaticPump: false);
    await c.start();
    audio.advance(c, .2);
    c.configure(c.requested.copyWith(signatureIndex: 5));
    audio.advance(c, .55);
    expect(c.frame.value!.ordinal, 1);
    expect(c.frame.value!.beat, 0);
    expect(c.frame.value!.settings.signature.label, '7/8');
    expect(audio.scheduled.last.accent, true);
    c.pause();
    c.configure(c.requested.copyWith(signatureIndex: 4));
    await c.start();
    audio.advance(c, .6);
    expect(c.frame.value!.beat, 0);
    c.dispose();
  });
  test('late first start does not cancel the newer start', () async {
    final audio = FakeMetronomeAudio()..pending = Completer<void>();
    final c = MetronomeController(audio: audio, automaticPump: false);
    final first = c.start();
    c.stop();
    final second = c.start();
    audio.pending!.complete();
    await Future.wait([first, second]);
    expect(c.playing, true);
    expect(audio.active, isNotEmpty);
    c.dispose();
  });
  test(
      'practice ends without counting an unplayable final transition; Stop resets its clock',
      () async {
    final audio = FakeMetronomeAudio();
    final c = MetronomeController(
        audio: audio,
        automaticPump: false,
        settings: MetronomeSettings(bpm: 60));
    final p =
        ChordSwitchingController(c, sequence: ['C', 'G'], durationSeconds: 4)
          ..beatsPerChord = 2;
    await p.start();
    audio.advance(c, 8.05);
    expect(p.finished, true);
    expect(p.result.elapsedMilliseconds, 4000);
    expect(p.result.expected, 1);
    p.reset();
    await p.start();
    audio.advance(c, 9);
    c.stop();
    expect(p.started, false);
    expect(p.expected, 0);
    expect(p.elapsed, 0);
    p.dispose();
    c.dispose();
  });
  test('tempo bounds, median tap and gap reset', () {
    expect(MetronomeSettings(bpm: 1).bpm, 20);
    expect(MetronomeSettings(bpm: 900).bpm, 300);
    final tap = TapTempo();
    expect(tap.tap(0), isNull);
    expect(tap.tap(.5), 120);
    tap.tap(1);
    tap.tap(1.1);
    tap.tap(1.6);
    expect(tap.tap(2.1), 120);
    expect(tap.tap(5), isNull);
    expect(tap.tap(5.5), 120);
    expect(TimeSignature.values.map((s) => s.label),
        ['2/4', '3/4', '4/4', '5/4', '6/8', '7/8']);
  });
  test('per-signature accents and all settings persist locally', () async {
    SharedPreferences.setMockInitialValues({});
    var settings = MetronomeSettings().cycleAccent(0).cycleAccent(1);
    expect(settings.beatAccents[0], BeatAccent.normal);
    expect(settings.beatAccents[1], BeatAccent.mute);
    settings = settings.copyWith(signatureIndex: 4).cycleAccent(2);
    expect(
        settings.copyWith(signatureIndex: 2).beatAccents[1], BeatAccent.mute);
    final store = MetronomeSettingsStore();
    await store.save(settings.copyWith(
        bpm: 174,
        sound: MetronomeSound.hat,
        mode: RhythmMode.polymeter,
        meters: [3, 4, 5]));
    final restored = await store.load();
    expect(restored.bpm, 174);
    expect(restored.meters, [3, 4, 5]);
    expect(restored.sound, MetronomeSound.hat);
    expect(restored.beatAccents[2], BeatAccent.mute);
    expect(restored.signature.grouping, '3 + 3');
    expect(MetronomeSettings.fromJson(restored.toJson()).toJson(),
        restored.toJson());
  });
  test(
      'clock scheduling, subdivisions and accent/mute match audible timestamps',
      () async {
    final audio = FakeMetronomeAudio();
    final c = MetronomeController(
        audio: audio,
        automaticPump: false,
        settings:
            MetronomeSettings(subdivision: Subdivision.sixteenth, accents: {
          '4/4': [
            BeatAccent.accent,
            BeatAccent.mute,
            BeatAccent.normal,
            BeatAccent.normal
          ]
        }));
    await c.start();
    expect(c.frame.value, isNull);
    expect(audio.scheduled.single.at, closeTo(.04, .00001));
    audio.advance(c, 1.1);
    expect(audio.scheduled.take(4).map((e) => e.at),
        orderedEquals([.04, .165, .29, .415]));
    expect(audio.scheduled.where((e) => e.at >= .54 && e.at < 1.04), isEmpty);
    expect(audio.scheduled.first.accent, true);
    expect(audio.scheduled[1].gain, lessThan(audio.scheduled.first.gain));
    expect(c.frame.value!.beat, 2);
    c.dispose();
    expect(audio.active, isEmpty);
  });
  test(
      'BPM changes only at next safe beat; pause/resume/stop cancel future clicks',
      () async {
    final audio = FakeMetronomeAudio();
    final c = MetronomeController(audio: audio, automaticPump: false);
    await c.start();
    audio.advance(c, .2);
    c.configure(c.requested.copyWith(bpm: 240));
    expect(c.settings.bpm, 120);
    expect(c.requested.bpm, 240);
    audio.advance(c, 1.1);
    final times = audio.scheduled.map((e) => e.at).toList();
    expect(times[1], closeTo(.54, .00001));
    expect(times[2], closeTo(.79, .00001));
    expect(times.toSet().length, times.length);
    c.pause();
    expect(audio.active, isEmpty);
    final count = audio.scheduled.length;
    audio.advance(c, 4);
    expect(audio.scheduled.length, count);
    await c.start();
    expect(c.playing, true);
    c.stop();
    expect(c.frame.value, isNull);
    expect(audio.active, isEmpty);
    c.dispose();
    expect(audio.closed, true);
  });
  test('stop and dispose while initializing cannot schedule late audio',
      () async {
    for (final dispose in [false, true]) {
      final audio = FakeMetronomeAudio()..pending = Completer<void>();
      final c = MetronomeController(audio: audio, automaticPump: false);
      final starting = c.start();
      if (dispose) {
        c.dispose();
      } else {
        c.stop();
      }
      audio.pending!.complete();
      await starting;
      expect(audio.scheduled, isEmpty);
      if (!dispose) c.dispose();
    }
  });
  test(
      'polyrhythm has A:B pulses on shared cycle and independently muted layers',
      () async {
    for (var ratio = 0; ratio < 4; ratio++) {
      final (a, b) = PolyrhythmController.ratios[ratio];
      final audio = FakeMetronomeAudio();
      final c = MetronomeController(
          audio: audio,
          automaticPump: false,
          settings: MetronomeSettings(
              bpm: 60, mode: RhythmMode.polyrhythm, ratioIndex: ratio));
      await c.start();
      audio.advance(c, b - .07);
      final events = audio.scheduled.where((e) => e.at < b + .039).toList();
      expect(events.where((e) => !e.secondary).length, a);
      expect(events.where((e) => e.secondary).length, b);
      expect(events.where((e) => e.accent).map((e) => e.at),
          everyElement(closeTo(.04, .00001)));
      c.dispose();
    }
    final audio = FakeMetronomeAudio();
    final c = MetronomeController(
        audio: audio,
        automaticPump: false,
        settings:
            MetronomeSettings(mode: RhythmMode.polyrhythm, layerA: false));
    await c.start();
    audio.advance(c, 1);
    expect(audio.scheduled.every((e) => e.secondary), true);
    c.dispose();
  });
  test('polymeter keeps independent bar lengths and LCM alignment', () async {
    expect(PolymeterController.alignment([3, 4, 5]), 60);
    final audio = FakeMetronomeAudio();
    final c = MetronomeController(
        audio: audio,
        automaticPump: false,
        settings: MetronomeSettings(
            bpm: 60, mode: RhythmMode.polymeter, meters: [3, 4]));
    await c.start();
    audio.advance(c, 12.05);
    final a = audio.scheduled
        .where((e) => e.accent && !e.secondary)
        .map((e) => e.at)
        .toList();
    final b = audio.scheduled
        .where((e) => e.accent && e.secondary)
        .map((e) => e.at)
        .toList();
    expect(a.length, 5);
    expect(b.length, 4);
    expect(a.last, closeTo(12.04, .0001));
    expect(b.last, closeTo(12.04, .0001));
    c.dispose();
  });
  test(
      'focus loss pauses and delayed scheduler drops stale audio without bursts',
      () async {
    final audio = FakeMetronomeAudio();
    final c = MetronomeController(audio: audio, automaticPump: false);
    await c.start();
    audio.now = 10;
    c.pump();
    expect(audio.scheduled.skip(1).every((e) => e.at >= 9.98), true);
    audio.onInterruption!();
    expect(c.playing, false);
    expect(audio.active, isEmpty);
    c.dispose();
  });
  test(
      'chord countdown, expected/manual/missed, pause exclusion and lesson result',
      () async {
    final audio = FakeMetronomeAudio();
    final c = MetronomeController(
        audio: audio,
        automaticPump: false,
        settings: MetronomeSettings(bpm: 60));
    final practice = ChordSwitchingController(c,
        sequence: ['C', 'G', 'Am', 'F'], durationSeconds: 10)
      ..beatsPerChord = 2;
    await practice.start();
    audio.advance(c, 3.1);
    expect(practice.countdown, 1);
    expect(practice.elapsed, 0);
    audio.advance(c, 6.05);
    expect(practice.current, 'G');
    expect(practice.result.expected, 1);
    practice.confirm();
    practice.confirm();
    expect(practice.successful, 1);
    practice.pause();
    final elapsed = practice.elapsed;
    audio.now += 20;
    expect(practice.elapsed, elapsed);
    await practice.start();
    audio.advance(c, audio.now + 2.1);
    practice.finish();
    expect(practice.result.missed, greaterThanOrEqualTo(1));
    expect(practice.result.elapsedMilliseconds, lessThan(5000));
    final session = LessonSession('l', [
      const PracticeLessonBlock('p', 0, 'Practice', 10, ['C', 'G'], 2, '')
    ]);
    session.practices['p']!.accept(practice.result);
    expect(session.result.chordChanges, 1);
    expect((session.result.toJson()['practice_results'] as Map)['p'],
        practice.result.toJson());
    practice.dispose();
    c.dispose();
  });
  testWidgets(
      'Studio fits 320px, presets stay stopped, shortcuts ignore text input',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final audio = FakeMetronomeAudio();
    await tester.pumpWidget(
        ProviderScope(child: MaterialApp(home: MetronomeScreen(audio: audio))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('DnB'));
    await tester.tap(find.text('DnB'));
    await tester.pumpAndSettle();
    expect(find.text('174'), findsNWidgets(2));
    expect(audio.initializations, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(find.text('175'), findsOneWidget);
    await tester.ensureVisible(find.text('Guitar Practice'));
    await tester.tap(find.text('Guitar Practice'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(find.text('175'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(audio.closed, true);
  });
}

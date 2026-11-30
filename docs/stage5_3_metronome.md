# Stage 5.3 — Metronome Studio

The existing `/metronome` route now opens the Studio. The Lesson Player's
Practice Block opens the same screen with its chord sequence and duration.
The dark layout follows the supplied screenshot's arrangement without using
its brand, source code, or audio assets. Percussion is synthesized locally.

## Timing and musical conventions

- BPM: 20–300, measured in the displayed/notated beat unit: quarter notes for
  `/4`, eighth notes for `/8`. Thus 6/8 at 120 has six eighth-note pulses per
  three-second bar, not two dotted-quarter pulses. Groupings are 3+3 and 2+2+3.
- Subdivision labels select pulse patterns **per notated beat**: 1/4 = one,
  1/8 = two, 1/8T = three, 1/16 = four clicks. In `/8`, these divide an eighth
  pulse; they are not literal quarter-note durations. This convention is also
  stated in the UI. First beat accents are editable, including Normal and Mute.
- Accent configuration is retained separately for each signature. A muted beat
  also mutes its subdivisions. Global mute/volume apply to all rhythm layers.
- Polyrhythm A:B distributes A and B clicks over one B-beat cycle. Polymeter
  keeps a common beat duration and independent bar lengths (2–4 layers, 2–9
  beats each). Their downbeats align after the least common multiple.
- Configuration changes apply at the next unscheduled beat boundary. Signature
  and pattern changes start a new pattern bar while preserving global beat
  ordinals for the practice controller. Pause cancels pending clicks; Resume
  starts the next beat after a short scheduling lead-in, without replaying a
  backlog. Stop resets the pattern. Late audio events are dropped, not burst.

Web uses `AudioContext.currentTime` and scheduled buffer-source starts, with a
100 ms lookahead replenished by one-shot wakeups. The wake-up timer is not the
audio clock. The visualizer repaints its own canvas, using the same clock.
Background/lost-focus playback pauses, and resume requires a user action.
See [Web Audio scheduling clock](https://developer.mozilla.org/en-US/docs/Web/API/BaseAudioContext/currentTime)
and [scheduled source starts](https://developer.mozilla.org/en-US/docs/Web/API/AudioScheduledSourceNode/start).

Native uses Stopwatch deadlines and preloaded synthesized WAV voices through
the existing audioplayers dependency. This is **best effort**, not sample-accurate
hardware scheduling. Audio-session interruptions and noisy-output events pause
playback. Exact jitter, high-BPM/multilayer reliability, and output latency still
require physical Android/iOS acceptance. Windows/Linux focus support depends
on the installed plugins; initialization failures are shown without fake playback.

## Guitar practice and results

Four count-in beats precede practice. Beginner/Intermediate/Advanced select
8/4/2 beats per chord and suggested 60/90/120 BPM; beats/chord can also be
chosen directly before practice. Sequences come from the Practice Block or
the Studio's comma-separated sequence field. Diagrams reuse the existing
CustomPainter, preferring lesson chord blocks and otherwise reading the
authenticated Backend chord library. Missing diagrams show an explicit state.

Each due chord transition can be manually confirmed once, only while active.
Unconfirmed due transitions count as missed. Countdown and pauses are excluded
from elapsed practice time. A transition exactly at the session's ending
boundary is not counted because there is no time to perform it. Stop/reset
starts a new practice attempt; no microphone or guitar accuracy inference exists.

`PracticeSessionResult` contains sequence, elapsed milliseconds, expected,
successful and missed changes, beats/chord, BPM, and `confirmation: manual`.
The Lesson Player accepts it through the Navigator result and includes it in
its in-memory `LessonSessionResult.practice_results`. An attempt only completes
a Practice Block if duration and the block's manual-change target are met.
Settings alone persist in SharedPreferences; practice history never goes to
Storage, Supabase, or Backend writes.

## Validation

- `flutter analyze`: PASS, no issues.
- `flutter test`: 123 PASS, 1 Web-only test skipped on the host VM.
- `node --test test/metronome_audio_web_test.cjs`: 2 PASS. These tests use a fake
  AudioContext and verify generated buffers, timestamps, mute/stale suppression,
  cancel and close; they do not establish real browser audio latency.
- Web Development debug build: PASS. Output: `build/web`.
- Live browser/audio acceptance: BLOCKED; browser inventory has no connected
  browser. Device audio, Bluetooth/output latency, audio-focus behavior on real
  hardware and actual browser autoplay recovery remain unverified.

Commands use the existing public Development config:

```powershell
flutter analyze
flutter test
node --test test/metronome_audio_web_test.cjs
flutter build web --debug --no-wasm-dry-run --dart-define-from-file=.dart_tool/flutter_dev.public.json
```

## File manifest

Created:

- `lib/core/platform/metronome_audio_engine.dart`
- `lib/core/platform/metronome_audio_factory.dart`
- `lib/core/platform/metronome_audio_native.dart`
- `lib/core/platform/metronome_audio_web.dart`
- `lib/features/practice/models/metronome_settings.dart`
- `lib/features/practice/models/practice_session_result.dart`
- `lib/features/practice/services/chord_switching_controller.dart`
- `lib/features/practice/services/metronome_settings_store.dart`
- `lib/features/practice/widgets/metronome_controls.dart`
- `lib/features/practice/widgets/chord_switching_practice.dart`
- `web/metronome_audio.js`
- `test/support/fake_metronome_audio.dart`
- `test/metronome_studio_test.dart`
- `test/metronome_audio_web_test.cjs`
- `docs/stage5_3_metronome.md`

Updated:

- `lib/features/practice/screens/metronome_screen.dart` (previously empty)
- `lib/features/practice/screens/practice_tools_screens.dart`
- `lib/features/practice/services/metronome_service.dart` (replaces old engine)
- `lib/core/router/app_router.dart`
- `lib/features/learning/models/lesson_session.dart`
- `lib/features/learning/screens/lesson_player_screen.dart`
- `pubspec.yaml`, `pubspec.lock` (existing audio_session becomes direct dependency)
- `web/index.html`
- `test/platform_services_test.dart`
- `test/lesson_player_test.dart`

# Stage 6.2 — Practice & Metronome UI

UI implementation complete for this pass; overall status PARTIAL pending real Edge/audio/account acceptance.

- Hub: larger quick actions, manual practice guidance and recent sessions from existing `/me/overview` API. Chord quick action opens `/metronome?practice=true`; legacy `/practice/chords` remains available unchanged.
- Studio: shared light theme/tokens, primary tempo/beat controls and secondary practice/preset/advanced region on desktop; stacked layout on mobile. Rhythm modes remain in advanced expansion. Scheduler, audio engine, rhythm algorithms and session controller are unchanged.
- Chord practice: phase badge, current/next chord, existing API-backed diagrams, BPM/beats, elapsed progress, manual success/missed counters, pause/resume/finish. Added protection against concurrent start clicks while the server clock is opening.
- Result panel: manual confirmation warning, local elapsed time, BPM/beats, saving/saved/pending/failed, error and retry, link to Progress. Initial save no longer briefly inherits an unrelated saved status; retry re-enqueues after local persistence failure. Server credited milliseconds are not fabricated or inferred from local elapsed time. Lesson-owned results still return to Player and use its existing persistence.
- Auth, Progress service, schema, RLS, RPC, gates and account status unchanged. No microphone recognition added; tuner untouched.

Files changed: `lib/features/practice/screens/metronome_screen.dart`, `practice_tools_screens.dart`; widgets `chord_switching_practice.dart`, `metronome_controls.dart`; `lib/core/router/app_router.dart` (initial practice expansion query only); `test/metronome_studio_test.dart`; this document.

Verification: Flutter analyze clean. Targeted Studio/Player/shell tests 31/31 PASS; includes Studio 360/390/768/1200 px at 150% text, count-in, pause/resume, tempo/signature/subdivision changes, poly modes, stale audio cancellation, manual confirmation, Player result return and keyboard input focus. These use fake audio/API and do not prove audible browser output or hosted saves. Flutter Web build with local resources succeeded. Backend Health and Flutter server HTTP 200 were observed.

Runtime: Edge runner restarted on port 8080 with current public Development config. No browser control connection available for visual/audio verification; no credentials available for hosted practice writes. No hosted test data created. Standalone practice retains existing 60-second duration; block duration continues to come from lesson content. Difficulty presets and old guided flow are preserved.

Manual acceptance: open http://localhost:8080/#/practice → Chuyển hợp âm → Bắt đầu luyện → count-in → confirm changes → pause/resume → Kết thúc luyện → wait for sync → Xem tiến độ/refresh. Also test standalone Metronome, live BPM/signature/subdivision changes and Studio opened from a published Practice block. Sound requires a user gesture and browser permission; verify actual clicks by listening. Inspect responsive layouts in Edge DevTools. Keep only one Flutter runner on 8080.

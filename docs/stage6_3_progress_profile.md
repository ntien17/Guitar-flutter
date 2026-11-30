# Stage 6.3 — Progress & Profile

Implementation PARTIAL until hosted Edge acceptance. No Backend/schema/RLS/RPC/Auth/credit algorithm changes.

- Dashboard consumes existing summary/daily/lesson/practice REST through ProgressService. Pending sync is shown separately; server totals never include local queued elapsed time. Existing completion percentage remains completed / started lessons, explicitly labelled; Backend exposes no whole-curriculum completion rate.
- Activity chart retains 7/30 UTC API data, adds date/minute tooltips, empty state and expandable daily detail. No generated chart rows.
- Learning list includes status, block counts, server time, Player navigation and independent paging.
- `/statistics/history` reuses the same screen/provider with history mode. Dashboard shows three recent sessions; full history uses Backend page/page_size. Rows distinguish credited_ms from elapsed_ms, show UTC date, BPM/beats/chords and manual counters when available. Legacy sessions are not labelled as manual/automatic evaluations without supporting fields.
- Profile retains GET/ensure/PATCH endpoints and allowlist full_name/avatar_url; adds initials, account level labels, join date, shared save button and logout confirmation. Existing reminder settings remain. No fake dark-theme setting or email/password editor added.
- History deep-link Back returns to Dashboard; desktop sidebar selects Progress for history paths. Existing other LearningScaffold callers retain their default back target.

Verification: Flutter analyze clean; Web build PASS with local resources; 31 targeted widget/unit tests PASS for Progress/Profile/queue/shell, including 360/390/768/1200 px at 150% text, zero server credit alongside positive local elapsed time, refresh/day filter, history navigation, profile round trip, confirmation cancellation and account-isolated queue retry. Tests use fake HTTP/audio fixtures, not hosted acceptance. Flutter and Backend HTTP 200 observed; no credentials file or connected Edge control session available for hosted reads/writes and A/B acceptance. No test records created or queues deleted.

Files: `lib/features/progress/screens/progress_stats_screen.dart`, `lib/features/profile/screens/{profile_screen,edit_profile_screen}.dart`, `lib/core/router/app_router.dart`, `lib/shared/widgets/learning_ui.dart`, `test/{progress_dashboard_test,profile_reminder_widget_test}.dart`, this document.

Manual acceptance: http://localhost:8080/#/statistics → 7/30 days → history → Player; complete a test session and refresh server metrics. Open Profile → edit name → save/reload, cancel and confirm logout; login B and verify no A rows. Verify pending/retry with test accounts while preserving queued UUIDs. Hosted verification remains BLOCKED until a usable session/browser is available.

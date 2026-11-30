# Stage 5.4 — Learning Progress Persistence

Implementation is ready for local validation; hosted persistence is BLOCKED
until the operator separately approves/applies the review-only migration.
No Supabase connection, SQL execution or Development seed was used this stage.

## Database and deployment boundary

`supabase/review/stage5_4_learning_progress.proposed.sql` retains
`review_approved=false` and final `ROLLBACK`. It is Development-specific for
project `tegpwgotenoqisbwigqv`. Do not run it as an approved deployment artifact.
It requires existing `user_access`, Stage 5.1 `lessons.content`, the original
`user_lesson_progress` owner policies/unique(user_id,lesson_id), and existing
`practice_sessions`. Existing columns, rows, PK/FK and quiz access are preserved.

The two original progress/practice tables are extended, not replaced. A small
`learning_sync_operations` journal is necessary for exact UUID replay detection,
atomic time accounting and server-issued clocks. It is not a second progress
table. Daily statistics are calculated from original rows plus finalized journal
events; no daily-statistics table or backfill is added.

Status is derived from existing `is_completed` rather than storing a second
possibly inconsistent status. Completion IDs are merged by set union against
the CURRENT canonical document; revision increases on each new accepted event.
Old completed lessons stay completed on their first block-aware save. Removed
block IDs are rejected with 422, requiring review/reload rather than silently
discarding pending data. New server progress never gets replaced by an older
offline snapshot. Replaying an operation does not re-add time or practice rows.
UUID reuse for another owner, lesson, kind or payload returns 409.

The supplied Development baseline has no single-active-practice index. This
revision creates it only after a duplicate check under ACCESS EXCLUSIVE locks,
excluding sessions with `completed_at`: completed offline sessions can have zero credited duration.
The old MVP active/finish API is adapted with a pre-migration fallback so these
rows cannot be mistaken for running sessions or credited a second time.

The proposal restricts client writes on the two existing tables and adds an
active-owner restrictive SELECT policy. These ACL/RLS changes are PROPOSED ONLY.
The server-only `stage54_progress` RPC has a fixed search_path, fixed relations,
and EXECUTE only for service_role. Backend obtains that client ONLY after the
existing JWT/active-user middleware; user_id comes from verified Auth context.
The RPC independently checks active status. New writes honor existing Stage3
read/write/schema gates and `MVP_SCHEMA_APPROVED`; no gate is automatically set.

Before approving SQL, run `stage5_4_progress.readonly.sql` separately in the
confirmed Development SQL Editor and compare existing policies, columns and
the legacy index. No live schema drift has been claimed checked by this task.
The migration transaction is all-or-nothing. After application, use real User A,
User B and blocked JWTs to accept read/write isolation, offline replay and totals.

## API contract

All paths are under `/api/v1/progress`, verified active User/Admin only.
Existing `/me/progress`, step-completion and practice start/finish endpoints stay
compatible; the new paths extend them for block documents rather than creating
new duplicate business tables. React Admin and authentication are unchanged.

| Method/path | Payload / response |
|---|---|
| POST /clock | operation_id UUID, kind lesson/practice, lesson_id nullable |
| GET /lessons | page/page_size (max50); recent progress with lesson titles |
| GET /lessons/:id | zero-or-one element array of own saved progress |
| PUT /lessons/:id | operation_id, completed_block_ids, elapsed_ms |
| POST /practice-sessions | operation_id, lesson_id, practice_block_id, chord_sequence, bpm, beats_per_chord, elapsed_ms, expected_changes, successful_changes, missed_changes, confirmation=manual |
| GET /practice-sessions | page/page_size (max50); own completed sessions |
| GET /daily | days 1..30 (default7); zero-filled UTC dates |
| GET /summary | all persisted completed/in-progress counts and time totals |

Responses use existing `{data: ...}` and error/requestId conventions. No
frontend user_id, aggregate total, completion status, score or timestamp is
accepted. total_blocks, completed_at, updated_at and revision come from server
state. Request UUID is also practice_sessions.id. Missing schema returns 503;
invalid blocks/counts 422, UUID conflicts 409, blocked 403 and missing JWT 401.
All five block kinds can be marked attempted/completed; quiz block completion
means answered, not correctly graded. No answer key is read or returned here.

## Time and manual results

The Flutter active stopwatch excludes pause/background/countdown. The server
never blindly credits that number: credited_ms is the minimum of the bounded
active claim (maximum4h) and elapsed time on its previously issued clock.
There is one credit lane per account/kind across devices. A later clock closes
the previous lane. Offline events without a prior server clock retain progress,
elapsed_ms and manual practice counts but receive ZERO credited_ms. The UI
explains this; it is a deliberate conservative policy, not verified offline time.
No timestamp reported by Flutter affects completion date or the daily bucket.

This is bounded manual activity reporting, not proof of human attention or
audio performance. Successful/missed counts must sum to expected. Studio BPM is
30..240, beats/chord 2/4/8/16; expected is bounded by active elapsed at maximum
supported tempo plus one transition. Studio permits tempo changes, so the final
BPM is not treated as the session average. Free manual practice uses null BPM AND beats/chord, with no
invented tempo or recognition score. score_percent remains zero for these rows.
The 7/30-day chart and history use UTC dates; the UI explicitly labels UTC.

## Flutter lifecycle and durable sync

SharedPreferences (Android/iOS/Web) stores a JSON outbox separately for each
account. No access token or secret is stored. IDs and payloads stay immutable
across retries and app restarts. Writes are serialized; an acknowledgment is
not considered Saved until removal from local storage succeeds. Account switch
never sends another owner's queue, and a late acknowledgment is safely retried
under the original owner. No network writes are sent while signed out.

Sync runs on login/application startup, explicit retry/refresh, and every15s
while the app is alive (including restored connectivity). States: Saving,
Saved, Pending Sync and Failed. Permanent 403/409/422 keeps the operation for
review; it is not silently dropped. Storage failure is shown as Failed. Queue
limit is1000 operations. Data created while the OS abruptly kills the app before
a checkpoint is not guaranteed saved; checkpoints occur on completed steps,
navigation, summary and background/exit. Cross-tab simultaneous editing of the
same browser local-storage queue is not transactionally coordinated.

The existing Lesson Player restores saved completion and queues new snapshots;
Metronome Studio saves manual results using stable IDs. The new Progress
Dashboard shows totals, completion ratio for started lessons, 7/30-day chart,
UTC daily history, recent lessons and paginated practice history. Loading,
empty, retry/error and refresh use the existing theme/router/API client.

## Files

- Backend: `src/modules/mvp/progress.schemas.ts`, `progress.routes.ts`,
  `src/services/learning-progress.service.ts`, `src/routes/index.ts`,
  `src/services/mvp.service.ts`, `tests/progress-persistence.test.ts`.
- Flutter: `lib/features/progress/services/progress_service.dart`,
  `lib/features/progress/screens/progress_stats_screen.dart`, `lib/app.dart`,
  `lib/core/router/app_router.dart`,
  `lib/features/learning/screens/lesson_player_screen.dart`,
  `lib/features/learning/models/lesson_session.dart` (snapshot documentation),
  `lib/features/practice/widgets/chord_switching_practice.dart`.
- Shared Flutter API messages: `lib/core/network/api_client.dart`.
- Tests: `test/progress_persistence_test.dart`, `test/progress_dashboard_test.dart`,
  `test/lesson_player_test.dart` (ProviderScope fixture adjustment).
- SQL: the proposed/readonly files above and
  `supabase/review/testing/stage5_4_progress.localtest.mjs`,
  `supabase/review/testing/stage5_4_legacy.fixture.mjs`.

Tests use fake HTTP/Auth transports or disposable PG17 fixtures. They are not
Supabase integration evidence. No migration, bucket, Admin, sample data, deploy
or Git commit/push was performed.

## Verification recorded

- Backend typecheck and build: PASS.
- Flutter analyze: PASS, no issues.
- Targeted Backend HTTP/unit tests: 17/17 PASS (new Progress plus the directly
  affected MVP compatibility tests).
- Targeted Flutter tests: 25/25 PASS (durable sync, Dashboard, Player lifecycle
  and Studio timing). This includes an empty HTTP-success acknowledgment test:
  the outbox is retained until a meaningful server receipt is received.
- Disposable PG17 SQL compatibility suite (revised baseline): 23/23 PASS, including rollback, clock bounds,
  multiple-device lane closure, idempotency, manual/free practice and blocked RLS.
- Hosted JWT/database acceptance: BLOCKED pending schema review/approval and
  application. No existing gates were enabled or bypassed for these tests.

Commands used: `npm run typecheck --prefix backend`, `npm run build --prefix backend`,
`node --import tsx --test tests/progress-persistence.test.ts tests/mvp.test.ts`
(from backend), `flutter analyze`,
`flutter test test/progress_persistence_test.dart test/progress_dashboard_test.dart test/lesson_player_test.dart test/metronome_studio_test.dart`,
`node supabase/review/testing/stage5_4_progress.localtest.mjs`.

## Development baseline compatibility fix — 2026-11-14

The supplied Development metadata confirms both original tables, the owner ALL
policies, validated-looking PK/unique index definitions and Stage5.1 content.
It also confirms the absence of `current_step`, `practice_config` and
`mvp_one_active_practice`. The earlier fixture incorrectly pre-created the first
column/index; that fixture evidence alone did not establish Development compatibility.

Exact compatibility contracts were taken from local source, not inferred:

| Object | Source and required contract |
|---|---|
| current_step | `mvp_completion.proposed.sql`: integer NOT NULL DEFAULT0, CHECK>=0. MvpService.saveStep reads, conditionally updates and inserts it; lessonProgress selects it. |
| practice_config | `practice_guided.proposed.sql`: nullable JSONB, no default, NULL or JSON object. Guided practice validates 2..8 distinct catalog chord UUIDs, target30..1800 seconds and interval1..30 seconds; finishPractice caps duration by target_seconds. |
| active index | Original MVP: UNIQUE(user_id) WHERE duration_seconds=0 AND user_id IS NOT NULL. Stage5.4 adds completed_at IS NULL so finished offline sessions with zero credited seconds do not become active. |

The revised proposal adds precisely these compatibility columns. Existing
practice rows, notes, counters and timestamps are not repaired or classified.
Adding current_step initializes its NEW field to0; existing progress fields and
completion are preserved. The index is never dropped. Multiple existing
zero-duration sessions for one non-null owner cause an exception BEFORE index creation, rolling back all
column additions, under locks held through the transaction. The operator
must classify any conflict separately; the migration does not choose rows.

Required existing UNIQUE(user_id,lesson_id), postgres table ownership, ordinary
unforced RLS-enabled tables and the supplied single owner ALL policy are asserted.
An unexpected pre-existing compatibility column/index stops this one-shot revision
instead of silently accepting a different definition. Only the two scoped tables
receive the original MVP service SELECT/INSERT/UPDATE grants; no service DELETE
is granted or existing server privilege removed. Client writes remain revoked;
the active-owner restrictive reads and server-only RPC stay in place.

The SELECT-only preflight now includes column type/default/nullability, constraints,
valid/unique index predicates, table owner/RLS flags, policy expressions, table
and column EFFECTIVE privileges for all three roles, schema USAGE, role attributes
and outgoing membership flags. It reports duplicate group/row counts, not user
IDs or session data. These fields include inherited privileges. The postcondition
rejects effective client writes even when obtained through inherited column grants.

The revised PG17 baseline has the original columns/defaults/nullability and
PK/FKs, with no pre-created compatibility columns/index. Existing completion and
a zero-duration practice row are kept and compared before/after migration and
after rollback. The compiled MvpService and LearningProgressService run against
the same PG17 fixture through a TEST-ONLY local query adapter: old step saves,
guided configuration, start/finish retry, zero-credit finalized sessions and new
progress reads all pass. The adapter is not hosted PostgREST or real-JWT evidence.
Build Backend before running this SQL suite because the adapter imports dist.

Current status: BLOCKED for Development release/execution pending the NEW
preflight result, especially active-practice duplicate counts, actual RLS flags,
owner and effective grants. No release artifact is created. The proposal remains
gate=false / ROLLBACK. No Flutter/Auth/Admin/Metronome source was changed in this
compatibility fix, and no Flutter test suite was rerun.

Final targeted correction: duplicate checking uses the exact new index predicate
after completed_at is added, under the same transaction/table locks. The readonly
query uses to_jsonb(row) to treat an absent completed_at as NULL without a parser
error on the legacy baseline, and excludes finalized rows after migration.
PG17 SQL: 24/24 PASS; Backend targeted tests: 17/17 PASS. Missing-clock offline
free practice, pending clocks and finalized UUID replay all pass without RPC
logic changes. Still blocked for release pending expanded Development preflight.

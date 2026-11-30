# Stage 7.4 — Development handoff

Status: **PARTIAL; hosted SQL execution/import BLOCKED by unavailable SQL connection**.
The operator authorized Development execution/import. This run used GET-only requests
to `tegpwgotenoqisbwigqv.supabase.co`; no hosted mutations, migration or import ran.
No Auth, Song, Progress, gates or secrets were changed.

## Current evidence and count

- Fresh GET: seven chords (C, G, Am, Em, D, F, G/B), valid existing defaults.
- Voicings endpoint: 404/PGRST205; RPC absent from OpenAPI. These observations
  cannot establish physical catalog absence versus stale PostgREST cache.
- No connected SQL executor is available. Do not claim the hosted schema passed
  the 17 catalog postconditions. The operator's earlier 15/15 preflight is historical.
- Revised review manifest: **0 APPROVED, 188 NEEDS_REVIEW, 0 REJECTED**.
  No voicings will be imported. MIDI validation is not physical approval.
- There are 180 canonical non-slash identities; six already exist. Preserving G/B
  gives **181 total rows**, with **174 new identities**, not 180 total rows.
- New identities use empty `positions`/`fingers` arrays, representing no verified
  default. No diagram is invented, and no NOT NULL requirement is relaxed.
  Backend/Flutter/Admin explicitly handle this state. An Admin can draw, validate,
  and save a genuine voicing through the existing RPC afterward.

## SQL Editor: manual execution on the authorized Development project

Confirm the Dashboard project ref **tegpwgotenoqisbwigqv**; the SQL text cannot
cryptographically attest the Dashboard project. Do not execute on another project.
Keep application chord writes idle while executing the following separate files.

1. Run `supabase/review/stage7_3_chord_preflight.readonly.sql`. Require fresh
   **15/15 PASS**, seven-row MD5 `b61e3c116c86478c2c89e4ee7510e2bc`, PG17 and correct
   operator/session. If drift/new tables exist, STOP; do not rerun the one-shot migration.
2. Execute **once** `supabase/review/execution/stage7_4_chord_schema.development.execute.sql`.
   It has the approved gate true and final COMMIT. No import or Song DDL is present.
3. Before any import or Admin writes, run
   `supabase/review/stage7_3_3_chord_postconditions.readonly.sql` and require **17/17 PASS**.
   Stop on failure. On timeout/connection loss, inspect readonly state instead of retrying.
4. Only after schema verification, execute
   `supabase/review/execution/stage7_4_chord_identities.development.execute.sql`.
   This inserts identities/aliases only. It locks the relevant tables, verifies the seven
   baseline rows, rejects ambiguous identities/UUID/alias conflicts and unfamiliar rows,
   and preserves every existing default/voicing. Repetition is idempotent.
5. Run `supabase/review/stage7_4_chord_import_verify.readonly.sql`. Require all_pass=true:
   181 total, 180 canonical identities without duplication, seven originals intact,
   aliases resolved. `normalized_voicing_count` is actual hosted data, not an approval count.
   Do not run the pre-import empty-table postcondition as an after-import acceptance check.

The review import remains at `supabase/review/stage7_4_chord_identities.proposed.sql`
with false/ROLLBACK. **Do not run the old `stage7_1_chord_import.proposed.sql`**:
it includes unapproved voicings. Do not apply the full Stage 7 Song migration.
Any changed baseline must be reviewed, never restored automatically to satisfy a hash.
No automated cleanup/deletion is supplied.

## Pins and exact migration diff

| Artifact | SHA-256 raw bytes |
|---|---|
| Reviewed candidate (unchanged) | `0817dd5d8351d755a0ab5a8f1c3ba654ccf301b66358a1870339b6f12b4aaed2` |
| Schema execution | `7a072581a7f81919439000f5e73b3f5e9a9ed4e6c0e9a3b7aeba80c0ff055950` |
| Identity review | `d83ffd747c1f8605b23ada9c43b475d1f56862164b4c099f082efc37adfc48c9` |
| Identity execution | `a2c651fda475f3e71f001d6fd11cd8c4398896521fc12211e73f00854d706fc7` |

```diff
-DECLARE review_approved boolean := false; confirmed_project_ref text := 'tegpwgotenoqisbwigqv';
+DECLARE review_approved boolean := true; confirmed_project_ref text := 'tegpwgotenoqisbwigqv';
@@ final statement @@
-ROLLBACK;
+COMMIT;
```

`node tool/prepare_chords_stage74.mjs --check` verifies the candidate pin,
reverse byte equality and generated artifact bytes. Source/pending/candidate remain unchanged.
The identity execution also differs from its review by only false→true and final ROLLBACK→COMMIT.

## Application acceptance after operator execution

- Restart the existing Backend with its unchanged Development configuration; refresh
  Admin/Flutter. `GET /api/v1/chords` returns all identities (limit 500).
- Optional API filters: `?root=10&quality=maj7&q=Bbmaj7`; root is pitch class 0–11.
  Search checks name/enharmonic identity and stored aliases; list response stays `{data:[]}`.
- Empty identity detail returns `voicings:[]`; Flutter disables practice selection until
  a valid diagram exists. Admin initializes an empty drawing canvas, not a fake shape.
  If an Admin saves an alternative without promoting it to the default, the list returns
  a validated `preview_voicing` and Flutter can display/select it without altering the
  stored empty legacy default. Existing list fields are preserved.
- Admin create/edit/default uses existing endpoints/RPC. New
  `DELETE /api/v1/admin/chords/:id/voicings/:voicingId` deletes only alternatives,
  after confirmation; default and referenced voicings return 409. No chord is deleted.
- With an authorized Admin test session, add a valid alternative to a dedicated test
  identity, reload and inspect the corresponding Flutter detail/flip/Practice flow.
  Test User read and denied Admin writes. No valid session/browser acceptance occurred here.
- Existing `chords` broad legacy ALL grants remain unchanged. RLS/API restrict current
  application writes, but the existing SQL-level TRUNCATE grant is a retained risk;
  this run does not assert that legacy ACL has been hardened.

## Local verification

- PG17 candidate/security/rollback tests: **30/30 PASS**.
- PG17 identity import/rollback/idempotency tests: **11/11 PASS**.
- Backend targeted Chord tests: **10/10 PASS**; TypeScript/build PASS.
- Admin targeted Chord/horizontal tests: **12/12 PASS**; typecheck/build PASS.
- Flutter targeted library/horizontal/music tests: **18/18 PASS**; analyze and Web build PASS.
- UI HTTP fixtures and local PG17 are not hosted CRUD/Edge runtime evidence.

## Files for this stage

Backend: `src/services/library.service.ts`, `src/controllers/library.controller.ts`,
`src/modules/library/library.routes.ts`, `src/modules/library/library.schemas.ts`,
`tests/chords-stage74.test.ts`.
Admin: `src/pages/Chords.tsx`, `src/lib/api.ts`, `tests/chords-stage74.test.tsx`.
Flutter: `lib/features/chords/screens/chord_library_screen.dart`,
`lib/features/chords/widgets/chord_lookup.dart`, `test/library_widgets_test.dart`.
Preparation: `tool/prepare_chords_stage74.mjs`, the four new SQL files above,
`supabase/review/testing/stage7_4_chords.localtest.mjs`, and this document.

# Stage 7.5 — review and publishing

Status: **PARTIAL — code/local tests implemented; hosted persistence/publishing requires separate DDL approval.**

## Current Development evidence

GET-only `backend/scripts/stage75-chords-readonly.mjs` confirmed project
`tegpwgotenoqisbwigqv`, **181 chord identities**, unchanged seven full legacy rows,
and **one** existing Admin voicing (A, UUID `f832bd6f-884b-4aca-95f9-f2a067541bc6`).
This differs from the earlier zero-voicing baseline. It is captured in
`supabase/review/data/stage7_5_existing_admin_voicings.json`; its normalized source
SHA-256 is `dccd9671c443ad84636cdd37e92b49b7769238ffacbcac0bbb989ac1d7af1be3`.
The review table returns 404/PGRST205. Data API evidence does not replace a fresh
SQL catalog preflight or prove why an object is unavailable.

The queue includes **188 manifest candidates + the one existing Admin alternative**.
All start NEEDS_REVIEW. Existing source UUIDs, corrected-source references, original
fingerings and notes are preserved. An Admin-entered voicing is not automatically approved.
No migration, identity import, voicing import or hosted test mutation ran in this stage.

## Using Admin

Run the existing Backend/Admin, open Chords, then **Duyệt 188 thế bấm ứng viên**.
The page shows per-state counts, filters, original source, audit events and a shared
horizontal editor/preview. Low E remains on top, X/O and labels remain right;
Flip only changes display orientation. Readonly editor Undo/Reset is also protected.

1. Inspect/correct a candidate and save a new review revision. Invalid musical drafts
   may be retained for correction; malformed structure cannot be saved.
2. Backend checks standard E2 A2 D3 G3 B3 E4 tuning, strings, absolute frets 0–12,
   fingers/barres, required tones, slash bass and the existing shared music validator.
3. Record physical fingering/playability observations and explicitly confirm human
   review. MIDI/valid pitch classes alone never approve a record.
4. Approve or reject with confirmation. Saving corrections clears approval.
5. Publish an unchanged approved revision; publishing as an alternative is the default.
   Replacing the legacy default requires an explicit checkbox/confirmation.
6. Unpublish retains the normalized row/FKs but hides it from Users. If it was the
   default, the prior legacy diagram is restored. Switching defaults transfers that
   recovery snapshot instead of losing it.

Before schema approval, queue inspection/local draft editing and validation work;
**Save/Approve/Reject/Publish/Unpublish are disabled** with an explicit explanation.
Local editor drafts are not claimed to be durably saved. Navigation warns before
discarding changes; request failure retains the current editor payload.

## Backend and storage

Existing Auth, role middleware and feature gates are reused. New review routes are
restricted to the authorized Development environment (test environment only in local tests).

- `GET /api/v1/admin/chords/reviews`: local manifest overlaid with persisted decisions,
  plus existing Admin alternatives; no implicit insert/seed.
- `POST /api/v1/admin/chords/reviews/validate`: structural/musical result and explicit
  human-review requirement.
- `PATCH /api/v1/admin/chords/reviews/:id`: action `save`, `approve`, `reject`, `publish`,
  `unpublish`, or `default`; expected version is mandatory.

Actor and source are computed server-side, never accepted from the browser. Ordinary
or blocked users cannot use these routes. The private service-role-only RPC verifies
active Admin again. One transaction handles version checks, duplicate prevention,
review state, publication, default projection and audit append. It rejects stale or
invalid transitions. No automatic retry occurs after an ambiguous write result.

Approved payload integrity is checked in SQL; musical validation runs in Backend
before approval/publishing. Service role is a trusted server credential, not a student API.
Existing manual voicing APIs remain draft tools; reviewed rows/default changes must
use this workflow. Trigger conflicts return CHORD_REVIEW_REQUIRED instead of a silent failure.

## Proposed DDL — NOT EXECUTED

Review `supabase/review/stage7_5_chord_review.proposed.sql` before separately approving
any execution. It remains **review_approved=false / ROLLBACK**, with no execution release.
Do not rerun Stage 7.3/7.4 schema or identity import.

- One private `chord_voicing_reviews` table: immutable source/hash, edited payload,
  status/version, human observation, approved actor/hash, recovery snapshot and audit.
- Two columns on existing `chord_voicings`: `review_id`, `is_published` (false by default).
- Restrictive authenticated SELECT policy for published rows. Existing active-user RLS
  still applies. Private review/audit data is not readable by anon/authenticated.
- One service-role-only SECURITY DEFINER RPC with fixed `search_path=pg_catalog`, plus
  guards against bypassing reviewed writes through the old draft/default RPC.
- No identity changes, no candidate seed, no Song/Auth/Progress schema or policy changes.
  Existing grants on unrelated objects remain unchanged.
- The migration pins 181 identities, the seven-row MD5 and the exact one-voicing
  snapshot. Further Admin edits are drift: stop/review them, never overwrite/delete them.

Before execution, an operator must confirm the Dashboard project, fresh SQL catalog
dependencies/ACL, and exact baseline. DDL execution needs separate approval. Do not
manually flip gates or apply partial statements to make application checks pass.
After migration, verify the private table/RLS, published-only policy, restricted RPC
EXECUTE, unchanged old IDs/diagrams/notes and no preapproved/published candidate rows.
Then use authorized Admin/User test sessions for actual publish/unpublish acceptance.

## Flutter

All 181 identities remain visible. Backend excludes unpublished normalized voices and
unverified legacy projections; the seven preserved legacy diagrams remain available.
Flutter additionally ignores unpublished preview/alternative DTOs. Published alternatives
can be selected, flipped and passed to existing Practice/Metronome; refresh reloads the API.
No Auth, Song or Progress business logic was changed.

## Verification and boundaries

Final local results: **PG17 21/21**, **Backend 18/18**, **Admin 15/15**,
**Flutter 19/19**. Backend/Admin typecheck/build and Flutter analyze/Web build PASS.
The final Admin run used one worker. A parallel run hit two initial-render wait
timeouts; the complete targeted set passed with `--maxWorkers=1`. This is not Edge
runtime evidence.

- PG17 RAM tests: review save/read, version conflicts, approve/reject, publish/unpublish,
  duplicate rollback, default recovery/transfer, original Admin voice adoption only after
  human approval, private RLS/ACL, blocked actors, 181-row preservation and outer rollback.
- Backend targeted review/Chord service and HTTP tests.
- Admin targeted review/Chord/horizontal editor tests, typecheck and build.
- Flutter targeted library/music/horizontal tests, analyze and Web compile.
- Hosted CRUD and Edge runtime acceptance remain BLOCKED: no approved Stage 7.5 DDL
  execution or usable authenticated test session was available. GET diagnostics and
  mock HTTP tests are not reported as hosted publishing acceptance.

Run targeted tests from the repository root:

```powershell
node supabase/review/testing/stage7_5_chord_review.localtest.mjs
cd backend
node --import tsx --test tests/chord-review-stage75.test.ts tests/chords-stage71.test.ts tests/chords-stage74.test.ts
cd ..
npm run test --prefix admin -- tests/chord-review-stage75.test.tsx tests/chords-stage71.test.tsx tests/chords-stage74.test.tsx tests/horizontal-fretboard.test.tsx --maxWorkers=1
flutter test test/library_widgets_test.dart test/horizontal_fretboard_test.dart test/music_contract_test.dart
```

No Production, deployment, commit/push, account changes or additional hosted imports occurred.

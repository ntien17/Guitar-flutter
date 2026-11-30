# Stage 7.1 chord diagnostic and execution review

**Status: PARTIAL. Hosted writes BLOCKED; no migration/import/execution approval is inferred.**

## Readonly hosted evidence

Confirmed target host: `tegpwgotenoqisbwigqv.supabase.co`. Backend-local credentials were used only for GET requests; neither keys nor JWTs were printed. `backend/scripts/stage71-chords-readonly.mjs` can repeat these GET probes.

- `chords` HTTP 200, exact count **1**, name **C**, distinct theory identity count **1**. The existing default passes the pitch/finger validator.
- Exposed columns: id, name, level, positions, fingers, base_fret, audio_url, image_url, alternative_chords.
- `chord_voicings` HTTP **404 / PGRST205**. Its hosted count is **UNKNOWN**, not zero. It is unavailable in the exposed Data API schema.
- OpenAPI does not expose `/rpc/stage70_save_voicing`. No RPC was invoked to check this.
- READ, WRITE and MVP configuration flags were true. No gate/env change was made.
- Admin configuration targets local Backend and the confirmed Development project, `VITE_MOCK_AUTH` is not true. Live local Health returned 200; Admin chord GET without a token returned 401. This proves the unauthenticated route boundary, not a successful Admin write.
- No SQL connection was available. Physical table/function existence, effective INSERT/UPDATE grants and schema-cache drift require the operator's catalog result, not assumptions based on REST 404.

Run only `supabase/review/stage7_1_chords.readonly.sql` in the confirmed Development SQL Editor and supply its JSON. It reads catalogs, counts and effective grants, ending ROLLBACK; it neither invokes RPC nor writes data.

## Why adding appeared blocked

The previous new-chord form started with C, which is already the only hosted identity. Changing just its name leaves the C diagram; a different root/quality may correctly fail pitch validation and disable Save. This explains concrete UI paths, but does **not** prove the error code of an unobserved hosted POST. No Admin JWT/browser write session was available in this run, so hosted identity INSERT/RBAC is not marked PASS.

Legacy `POST/PATCH chords` uses the existing table and **does not require Stage 7 voicing schema**. Additional voicings use `stage70_save_voicing` and cannot work while its relation/RPC are unavailable. A full Stage 7 Song migration must not be applied merely to fix this chord path.

## Changes

- Backend rejects existing enharmonic identities (A#/Bb etc.) and canonicalizes new names so alias requests use the existing unique-name constraint. Existing normalized defaults still use the atomic voicing RPC. No RLS or schema was changed hosted.
- Admin root/quality selection, duplicate warning/open-existing action, diagram validation and explicit missing-schema message. Missing schema disables adding alternatives but permits editing the legacy default. Editing retains position/notes; a new alternative does not silently inherit the default flag. Server errors remain visible and form input is retained.
- Flutter's refresh invalidates only chord list/detail providers and reloads API data. Existing shared ChordDiagram and Practice engine are reused.

## Separate proposals, NOT execution artifacts

1. `supabase/review/stage7_1_chord_schema.proposed.sql`: an **alternative chord-only proposal**, extracting voicing/alias DDL and save-voicing RPC from the existing Stage 7 proposal. Adds normalized active-user SELECT policies on new relations and service-only writes/RPC; existing chord RLS/policies are untouched. No Song tables, policies or RPC are modified. Do not apply this together with the full Stage 7 migration; one-shot guards stop partial/prior deployment. Fresh metadata and separate operator approval are required before any release preparation.
2. `supabase/review/data/stage7_1_chord_import.json`: **180 identities / 188 voicings**, twelve pitch classes × fifteen supported qualities, with sharp/flat aliases. Five priority quality families have complete movable-shape coverage; eight common open shapes are additional choices.
3. `supabase/review/stage7_1_chord_import.proposed.sql`: separate data-import proposal, requiring the chord schema first and separate data-write approval. Stable names/UUIDs, exact physical-shape matching and insert-only behavior prevent rerun duplicates or overwriting Admin edits/defaults. Ambiguous enharmonic rows, alias conflicts or UUID conflicts stop the transaction for review. It does not call a random fingering solver or update existing rows.

Both SQL proposals keep `review_approved=false`, a project-confirmation placeholder, and final `ROLLBACK`. **Neither has been executed on Supabase.** The full Stage 7 source proposal is unchanged.

The import's voicings come from named open/movable shapes transposed along the fretboard. Every row passes current pitch, finger, barre, fret-window and constituent-note validation. This is not a claim of human ergonomic acceptance: higher-fret, wide-stretch, two-barre and extended forms need playing review before any import is approved. Unsupported/omitted-note forms are not invented. Runtime Flutter continues to read hosted data, not this manifest.

Rebuild/check review artifacts locally with `node tool/prepare_chord_schema_review.mjs --check` and `node tool/prepare_chord_import.mjs --check`; these commands perform no network or database action.

## Verification / files

Targeted Backend tests: `tests/chords-stage71.test.ts`, `tests/library.test.ts`, `tests/mvp.test.ts`. Targeted Admin: `tests/chords-stage71.test.tsx`, `tests/library.test.tsx`. Flutter: `test/library_widgets_test.dart`, `test/music_contract_test.dart`, scoped analyze. SQL RAM: `supabase/review/testing/stage7_1_chords.localtest.mjs`, including false gates, template validation, idempotent import, preserving Admin shapes/defaults, client ACL, blocked user reads and outer rollback. These are local/mock tests, not hosted CRUD evidence.

Results: Backend 21 targeted PASS; Admin 9 distinct targeted PASS (8-test group plus the added valid-create case); Flutter 10 targeted PASS; SQL RAM 13/13 PASS. Backend/Admin builds and scoped Flutter analyze passed. Generator `--check` confirms both artifacts match their prepared source/template data. No full suite or hosted mutation ran.

Application files changed: `backend/src/services/library.service.ts`, `admin/src/pages/Chords.tsx`, `lib/features/chords/screens/chord_library_screen.dart`, `test/library_widgets_test.dart`. New diagnostics/tests/artifacts are named above; no Song source was modified.

Next action: operator supplies the readonly catalog JSON. Then approve the required chord-only schema plan (or resolve cache/permissions if catalog proves it exists); approve import separately after reviewing the manifest and fingerings. Hosted Admin create/edit/default and Flutter refresh acceptance still require a permitted Admin test session and explicit test-data writes.

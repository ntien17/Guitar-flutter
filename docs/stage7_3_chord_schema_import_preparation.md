# Stage 7.3 — chord schema and import preparation

Status: **PARTIAL / hosted preflight and physical review BLOCKED**. No execution artifact was created, no migration/import ran on Supabase, and no gate, secret, Auth, Progress or Song source was changed.

## Fresh readonly evidence

`backend/scripts/stage73-chords-readonly.mjs` used GET requests only against `tegpwgotenoqisbwigqv.supabase.co`. It never invokes a mutating RPC and never prints/writes API keys or JWTs. Captured library-only evidence: `supabase/review/data/stage7_3_hosted_chords.snapshot.json`.

- Seven identities: C, G, Am, Em, D, F, G/B. All existing default diagrams pass the current validator. Snapshot includes IDs, every current chord column, per-row SHA-256 and a combined fingerprint.
- Combined canonical row SHA-256: `95e577fced02415da5a124aa86a95222a73d995f24961c7cf1e70ee071435994`.
- `chord_voicings` and `chord_aliases`: HTTP 404, PGRST205; normalized counts UNKNOWN, not zero. `stage70_save_voicing` is absent from OpenAPI. These are Data API observations, not a fresh SQL-catalog proof of physical absence or effective ACL.
- Current catalog connection is unavailable. Earlier operator evidence said the objects were absent, but fresh SQL ownership/role membership/default ACL/RLS verification is still required before release preparation.

The seven-row snapshot is for comparison, **not a restore/seed payload**. If an Admin changes a chord later, stop/review the new baseline; never overwrite it to make a test pass.

## Chord-only migration and preflight

Only `supabase/review/stage7_1_chord_schema.proposed.sql` is in scope. Do not apply the full Stage 7 Song migration. Both the source and existing pending artifact remain byte-identical to their reviewed hashes:

| Artifact | SHA-256 |
| --- | --- |
| Source | `b059cce0ca5ab176eae16c481c52cd048c938b1ccbbdb88617c7a9e8aa219471` |
| Existing pending | `0817dd5d8351d755a0ab5a8f1c3ba654ccf301b66358a1870339b6f12b4aaed2` |

They retain `review_approved=false` and final `ROLLBACK`. No new COMMIT-capable or import execution SQL was prepared. The previous preflight's “one C” condition is obsolete: the current seven-row baseline correctly fails it.

New **readonly** file: `supabase/review/stage7_3_chord_preflight.readonly.sql`. It derives from the earlier preflight, replacing only the one-C baseline check with exact comparison of all seven captured IDs/full rows and the nine-column layout; its result key is `stage73_chord_preflight`. It retains checks for PG17/session, required column types/PK/UNIQUE, missing new objects/indexes/RPC, migration grant options, client role attributes/membership, default-grant recipients, service BYPASSRLS and Auth/user_access read dependencies. It also returns catalog/policy/ACL details for review. SQL project ref remains an operator assertion; confirm the Dashboard project separately. Run this immediately before any later approved execution, and do not treat SELECT PASS as execution approval or a lock against concurrent drift.

Migration verification remains PG17 RAM-only (PGlite 17.5, not hosted 17.11). New tables use active-user SELECT RLS and server-only writes; RPC uses SECURITY INVOKER, fixed pg_catalog search path and server-only EXECUTE. Existing chords ALL grants/RLS/policies are preserved. Their broad client privileges remain a separately documented risk; no ACL hardening was silently added. Migration itself updates no legacy chord/default/admin field. Later explicit Admin default changes intentionally synchronize legacy diagram fields through the RPC.

## Voicing classification

Machine-readable decisions, fingerprints, fret/finger/barre data, reasons and evidence fields: `supabase/review/data/stage7_3_voicing_review.json`.

| Manifest | APPROVED | NEEDS_REVIEW | REJECTED |
| --- | ---: | ---: | ---: |
| Original Stage 7.1, 180 identities / 188 voicings | 0 | 159 | 29 |
| Proposed Stage 7.2 correction, 180 identities / 188 voicings | 0 | 188 | 0 |

REJECTED here means **not eligible for the requested 1–12 import policy**, not “musically false” or “impossible to play.” All original 188 pass the pitch/finger validator, but 29 exceed fret 12. All revised 188 are within 1–12 and validator-valid; the 29 replacements have new UUIDs and source links. Neither dataset contains duplicate identities or same-identity physical voicings under the current checks.

No actual physical/fingering review record or playing acceptance was supplied. Therefore neither a successful MIDI check, a familiar chord name, an existing hosted save nor a template note automatically yields APPROVED. The 29 rewritten forms particularly need review for new finger assignments, reaching frets, barre pressure/muting, open strings and difficulty. Difficulty tags are not proof of ergonomic suitability.

For each approval, record exact voicing UUID/hash, reviewer, review date, method (played review or documented physical/fingering review), reach/barre/muting observations and decision. The planner rejects an APPROVED record without these fields or with a different voicing hash. A current in-memory unit fixture demonstrates that branch; **it is not a real approval record**. These statuses do not authorize database execution.

References to inform human review, not substitute for it: [Musopen open-chord instruction](https://musopen.org/education/instrument/guitar/guitar-chords/how-to-play-chords-how-to-read-chord-boxes/essential-open-chords/) discusses alternative fingerings, stretching and avoiding accidental muting; [Fender C chord instruction](https://www.fender.com/articles/chords/learn-how-to-play-c-guitar-chord) gives concrete finger/string/fret placement and variants. No lyrics, diagrams or bulk copyrighted content were imported from these pages.

## Idempotent import plan — not executable

`supabase/review/data/stage7_3_import_plan.json` is a review plan, not SQL or a write script. Current approved subset is empty: **zero voicings and zero new identities are eligible for import**. Six canonical identities resolve to existing IDs; 174 new canonical identities are deferred because the old chords schema requires an actual approved default diagram. Existing G/B is preserved as an additional slash identity. If all canonical identities are approved later, the resulting count would be 181 including G/B, not an instruction to delete it to reach 180.

Future separately approved implementation must:

1. Recheck hosted schema/RPC and effective ACL, exact baseline and reviewed source/manifest hashes. Reject unreviewed default privileges, ambiguous aliases, duplicate identity keys or partial migration. No full Song migration.
2. Select only APPROVED, hash-matching voicings. Reuse every matching existing identity UUID, including enharmonic names. Never UPDATE existing identity/default/notes/audio/image/alternate-name data. Stop on ambiguity.
3. Insert a missing identity only when an approved default exists. Do not use empty/fake diagrams to force 180 rows. Keep all unmatched existing identities.
4. Skip matching existing physical shape (absolute frets/fingers/barres/base) and deterministic import UUID. Existing UUID rows edited by Admin are never overwritten, even if different from the manifest. New corrected UUIDs do not mean permission to replace old rows.
5. Keep existing normalized default flags; legacy defaults remain unchanged for preexisting identities. Only a newly inserted identity can receive the selected approved import default. An alias/default/UUID conflict stops and rolls back for review.
6. Record inserted IDs and pre/post snapshots for exactly this run. Reruns must add no duplicates and not alter edited Admin content. Do not reset/delete unrelated rows. No automatic corrective SQL or retry after ambiguous network outcome.

The prior Stage 7.1 import SQL is not an approved execution payload: it references all original entries, including the 29 REJECTED entries. It was tested only in RAM to validate insert-only preservation/idempotency against seven existing rows; that does not approve running it. A future execution artifact must be prepared **only after hosted preflight PASS**, explicit schema approval and the approved data subset are available. Actual migration execution and data import require separate authorization.

## Acceptance after separately approved schema/import

Use permitted Admin/User test sessions and a specifically labeled test identity/voicing. Snapshot existing IDs/defaults first. Admin selects an existing chord, creates an alternative, saves/reloads, checks the horizontal physical arrays/fingers/barres and switches default explicitly. Verify the exact Backend response and corresponding database relation; the new default should match legacy columns. Then Flutter refreshes Library/Detail, reads the same default/alternatives, flips/zooms without data mutation, searches sharp/flat aliases and passes the chosen sequence to existing Practice. Do not create test data in this preparation task.

Check active student dictionary access; deny student Admin mutations, invalid JWT and blocked account APIs. Verify private server credentials remain server-only. Capture actual response/status/IDs and distinguish local vs hosted evidence. Repeat only the **approved-subset** import and compare all seven original rows, Admin-modified voices and inserted-ID ledger. Cleanup only isolated authorized test rows when doing so cannot erase shared references/evidence; never delete imported/shared chord content automatically.

If execution times out or disconnects, stop: inspect catalog and fingerprints readonly, never auto-rerun. Before COMMIT the transaction rollback restores the baseline; after a real COMMIT, recovery needs a reviewed forward plan, not an assumed ROLLBACK or destructive drop.

## Targeted verification / files

`node supabase/review/testing/stage7_3_chords.localtest.mjs`: **17/17 PASS**, PG17 RAM only. Covers pinned source/pending, seven full-row fingerprints, zero MIDI-only approvals, physical-review/hash requirements, new seven-row preflight, detection of stale one-C preflight and changed Admin data, closed pending gate, full chord DDL preservation, structural import idempotency and Admin defaults/notes, active/blocked RLS, client write/RPC ACL, service RPC and failed-write rollback, final restoration of all seven rows and removal of new objects.

`node tool/review_chords_stage73.mjs --check` verifies generated classifications/plan/preflight. Existing source generator `--check` and PG17 release tests verify reviewed payload/pins remain unchanged. No full test suite or Flutter/Admin application regression suite was run because no application source was changed.

New files only: Backend readonly capture script; `tool/review_chords_stage73.mjs`; snapshot, voicing-review and import-plan JSONs; seven-row readonly preflight; PG17 Stage 7.3 fixture test; this document. No new execution artifact or modifications to previously reviewed SQL, source manifests, API/Flutter/Admin code, env or gates.

Next actions: operator runs the seven-row readonly preflight on the confirmed Development project and supplies catalog output; a qualified reviewer supplies physical review decisions; then approve release preparation/execution and the selected import separately. Until then, schema readiness is conditional and hosted import/CRUD acceptance remains BLOCKED.

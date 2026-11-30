# Stage 7.3.3 — chord-only execution candidate

Status: **CANDIDATE_PREPARED_FOR_SEPARATE_EXECUTION_APPROVAL**. The disk candidate remains closed and rollback-only. No Supabase connection or SQL execution, migration, import, deployment, Git commit/push or application/gate/secret change occurred.

## Evidence and scope

Operator reports the latest corrected Development preflight **15/15 PASS, all_pass=true**, with seven existing chords and MD5 `b61e3c116c86478c2c89e4ee7510e2bc`. This is operator-provided hosted evidence; it is not presented as an agent-run hosted preflight. The saved seven-row snapshot independently produces that exact PostgreSQL JSONB aggregate MD5 in PG17 RAM.

Reviewed input: `supabase/review/stage7_1_chord_schema.proposed.sql`; preflight: `supabase/review/stage7_3_chord_preflight.readonly.sql`, including the corrected column-level Auth read dependency check. Full Stage 7 Song SQL is excluded. Earlier source/pending SQL, Auth/Progress/Song code, manifests and import SQL are unchanged.

## Candidate / exact diff

Path: `supabase/review/execution/stage7_3_3_chord_schema.development.candidate.sql`.

| Artifact | Raw-byte SHA-256 |
| --- | --- |
| Proposal | `b059cce0ca5ab176eae16c481c52cd048c938b1ccbbdb88617c7a9e8aa219471` |
| Candidate | `0817dd5d8351d755a0ab5a8f1c3ba654ccf301b66358a1870339b6f12b4aaed2` |

```diff
--- supabase/review/stage7_1_chord_schema.proposed.sql
+++ supabase/review/execution/stage7_3_3_chord_schema.development.candidate.sql
@@ -4,7 +4,7 @@
 SET LOCAL lock_timeout='5s';
 SET LOCAL statement_timeout='60s';
 DO $guard$
-DECLARE review_approved boolean := false; confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__';
+DECLARE review_approved boolean := false; confirmed_project_ref text := 'tegpwgotenoqisbwigqv';
 BEGIN
  IF NOT review_approved OR confirmed_project_ref <> 'tegpwgotenoqisbwigqv' THEN RAISE EXCEPTION 'Chord schema approval gate closed'; END IF;
  IF current_database()<>'postgres' OR current_user<>'postgres' OR current_setting('server_encoding')<>'UTF8' OR current_setting('client_encoding')<>'UTF8' OR current_setting('session_replication_role')<>'origin' THEN RAISE EXCEPTION 'Wrong Development session'; END IF;
```

Exactly one project-ref declaration changed, with byte-for-byte reversal verified. Candidate matches the prior rollback-only pending bytes under its new filename. DDL, constraints, RPC body, policies, grants, one-shot guard, lock/statement timeouts and transaction order did not change. It has one top-level BEGIN and final ROLLBACK, `review_approved=false`, and no top-level COMMIT. No import statements or test-data payload were added.

## Compatibility / security review

- Ten voicing columns and two alias columns, NOT NULL/default/type contracts, PKs/FKs, scalar/array/JSON checks and both indexes are preserved. FKs reference existing chord UUIDs with RESTRICT; the partial unique index permits at most one normalized default. Full note/fingering/barre validation remains in the existing Backend; DB shape checks are not claimed to duplicate the musical validator.
- RPC remains SECURITY INVOKER, owned by the guarded `postgres` operator, `search_path=pg_catalog`, JSONB return and service-only EXECUTE. Backend must still authenticate and authorize Admin before using service_role. It locks the chord parent, checks update ownership, and performs default and legacy-diagram changes atomically. No function is invoked by the migration itself.
- Existing seven rows, IDs, default diagrams, additional legacy fields, PK/UNIQUE, old RLS/policies and existing ACL are unchanged by the DDL in fixtures. A future explicit default-save operation intentionally updates legacy diagram columns; that is not performed by this candidate.
- New relations enable active-user SELECT RLS. authenticated receives SELECT only; anon receives no new-table access; client writes, column writes, grant options and RPC EXECUTE are denied. service_role receives required DML/EXECUTE. Existing ALL on legacy chords is retained; its known broad-ACL risk is not silently repaired.
- Default grants are materialized at object creation. Fixture cases include ordinary PostgreSQL defaults and broad PUBLIC/anon/authenticated/service_role table/function defaults, including client grant options. Explicit REVOKE removes the client defaults before authenticated SELECT is granted. Actual hosted default/role state must remain the reviewed preflight baseline. Recognized service_role defaults may retain extra server privileges; no claim of stripping them is made. Unknown grantees/inherited client rights must cause verification to stop.
- No database schema, role permissions or function ownership was altered on Development in this task. No library identity/voicing import ran, including in this candidate test. Only minimal synthetic RPC rows are created transiently in RAM to test behavior.

## PG17 targeted verification

Command: `node supabase/review/testing/stage7_3_3_chord_candidate.localtest.mjs`.

**30/30 PASS**, PGlite PostgreSQL 17.5 / 170005. This tests major-version behavior and does not claim hosted patch/platform runtime acceptance.

Coverage: exact hashes/one-line reverse diff/closed gate/BEGIN–ROLLBACK; readonly postcondition structure; corrected preflight and exact seven-row MD5; source C/default/admin/catalog preservation; all postconditions on an empty schema; default-grant removal; negative tests for column-level writes, inherited writes, public RPC EXECUTE, policy/RPC security/constraint drift; service RPC create/update and failed-default rollback; active/blocked RLS with Stage3 column grants and no authenticated auth-schema USAGE; detection of intervening writes; full rollback restores all seven original rows and removes new tables/RPC. No full suite was run and no COMMIT executed, even in RAM.

The harness opens the approval gate only in a RAM string and omits the final rollback temporarily for assertions. Postcondition SELECT bodies run inside that uncommitted fixture transaction; their wrapper is independently checked to be BEGIN READ ONLY / ROLLBACK with no mutation statements. Disk source/candidate gates stay false. Fixture tampering is rolled back via savepoints and is never applied to hosted data.

## Readonly postconditions prepared

`supabase/review/stage7_3_3_chord_postconditions.readonly.sql` contains BEGIN READ ONLY, metadata/data SELECT, final ROLLBACK; no RPC call. After a future approved migration, run it **before import or application writes**. It returns `stage733_chord_postconditions` with 17 checks and raw ACL/definition evidence:

1. Development session/PG17, exact seven-row MD5, legacy PK/UNIQUE/RLS.
2. All new columns/types/defaults/NOT NULL, constraint fingerprint, both valid/ready index definitions.
3. New owner/RLS flags and exact active-read policy fingerprint/roles/command.
4. Client role attributes/membership and effective table/column/grant-option privileges on **both** tables.
5. Required service DML/BYPASSRLS and allowed table grantees.
6. RPC signature/owner/INVOKER/search path/body MD5 and effective EXECUTE; no PUBLIC/unexpected function grantees.
7. Correct Auth policy dependencies and empty new relations (no import/intervening writes).

Raw RPC body MD5 is `8a4a71a31052131b846975a5adfa9601`; normalized policy MD5 `d6afe5cf7e1288f42e9e3a0f9b70ab61`; constraint contract MD5 `565df348440a716f9be16ceff6483828`. Hash mismatches mean stop/review, not automatic replacement. The lookup-index check uses physical attribute numbers rather than formatting-sensitive quoting of `position`.

The postcondition file also returns legacy ACL/policies and default ACL for comparison with preflight. Those historical definitions were not fully supplied as pinned JSON in this request, so a raw comparison remains an operator check rather than a fabricated hosted PASS. Missing objects produce a readonly error: stop and inspect execution outcome. If legitimate application writes occurred before this check, the empty/snapshot checks may fail; preserve the rows and investigate rather than deleting/restoring them.

## Separate execution approval still required

Before a future execution: confirm Dashboard Development project, recheck pinned candidate/source hashes and current baseline, and ensure no concurrent migration/import/application writes invalidate the preflight. The reported 15/15 is not a permanent lock or authorization. If environment or data changed, rerun the corrected readonly preflight and review differences; do not reset data.

Only a separate approval can authorize preparing the final COMMIT-capable version and executing it. The future change would be exactly false→true at the approval declaration and final ROLLBACK→COMMIT, with a new diff/hash review. Those changes have not been made. Import remains separately blocked on its own schema/data/physical-review approvals.

On timeout/disconnect or ambiguous outcome, do not retry automatically. Inspect catalog and baseline readonly. Before COMMIT, rollback restores the original state; after a real COMMIT, recovery requires a reviewed forward plan, not an assumed transaction rollback or destructive DROP. No corrective/reversal SQL is generated here.

New files only: candidate SQL, this review, readonly postconditions, PG17 candidate test. No existing proposal/preflight/pending, application module, gate or secret was modified.

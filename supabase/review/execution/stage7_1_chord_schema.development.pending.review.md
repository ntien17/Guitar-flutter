# Stage 7.1.2 — chord-only Development release preparation

Status: **PREPARED_PENDING_FRESH_PREFLIGHT_AND_EXPLICIT_APPROVAL**.

Target: `tegpwgotenoqisbwigqv`. No Supabase connection, migration, import, application/env gate change, deployment, commit or push was performed in this task. Only a closed-gate pending artifact, readonly preflight, local fixture test and this report were created.

## Inputs and evidence boundary

The operator reports a readonly catalog baseline: `public.chords` exists with one C; `chord_voicings`, `chord_aliases` and `stage70_save_voicing` are absent; chords RLS is enabled; anon/authenticated/service_role have ALL; PK(id) and UNIQUE(name) exist. This is **operator-supplied baseline evidence**, not a fresh hosted preflight performed by this agent. The earlier Stage 7.1 GET/OpenAPI probe is consistent with it. A full new catalog JSON was not attached to this request.

The isolated fixture matches those reported facts and the previously confirmed nine-column chord layout. Its legacy SELECT policy and own-row `user_access` policy are fixture assumptions consistent with the earlier project metadata; fresh policy definitions/default ACL/role membership must still be compared on Development. No SQL connector is available to run that catalog check directly.

## Artifact and exact diff

Source: `supabase/review/stage7_1_chord_schema.proposed.sql`

Pending: `supabase/review/execution/stage7_1_chord_schema.development.pending.sql`

SHA-256, raw bytes:

| File | SHA-256 |
| --- | --- |
| Source | `b059cce0ca5ab176eae16c481c52cd048c938b1ccbbdb88617c7a9e8aa219471` |
| Pending | `0817dd5d8351d755a0ab5a8f1c3ba654ccf301b66358a1870339b6f12b4aaed2` |

```diff
--- supabase/review/stage7_1_chord_schema.proposed.sql
+++ supabase/review/execution/stage7_1_chord_schema.development.pending.sql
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

Only that project declaration changed. Reversing it recreates source bytes exactly. Source is unchanged; DDL, constraints, RPC, grants, RLS, checks and timeouts are identical. Pending has one top-level BEGIN, final ROLLBACK, no top-level COMMIT, and `review_approved=false`. It is **not a COMMIT-capable release**. No such release was generated because gates must remain unchanged and execution has not been approved separately.

## SQL/RPC/permissions review

- PostgreSQL 17 syntax and PL/pgSQL execute successfully in isolated PGlite **17.5 / 170005**. This validates the major-version implementation, not hosted patch/build/provider behavior.
- New tables/functions are owned by `postgres` when the guarded operator is `postgres`. Required migration privileges are CREATE on public, USAGE on plpgsql, REFERENCES on chords and grant options for the existing SELECT/INSERT/UPDATE grants; no new operator grants are requested or issued.
- Voicing and alias PK/FKs, scalar ranges, six-element arrays, JSON-array barres, difficulty/position and one-default partial unique index match the reviewed design. FK deletion is RESTRICT. Full musical/finger/barre semantics and one-dimensional non-null arrays are enforced by Backend DTO/validator; the DB checks are not a replacement for that validator. Only the trusted server can invoke the mutating RPC.
- RPC is SECURITY INVOKER with `search_path=pg_catalog`; application relations are schema-qualified. Backend JWT/Admin checks remain required before using service_role. The function does not independently infer an Admin from auth metadata. service_role must retain BYPASSRLS and required DML; otherwise its writes to tables without write policies would fail.
- RPC locks the chord parent, verifies the update UUID belongs to that chord, changes default and writes the legacy diagram in the same transaction. A constraint failure restores the previous default/legacy diagram. The row lock/unique index support the intended concurrent-default behavior; the RAM test is not a multi-process concurrency acceptance test.
- Both new tables enable RLS. Active authenticated users can read the shared dictionary; blocked users cannot read normalized data. anon has no new-table access; authenticated has SELECT only; service_role has required SELECT/INSERT/UPDATE/DELETE. PUBLIC/anon/authenticated cannot EXECUTE the RPC; owner and service_role can. Effective table and column permissions are checked in the fixture.
- Existing `chords` RLS/policies and ACL are not revoked/replaced; the service_role SELECT/INSERT/UPDATE grant is redundant on the supplied ALL baseline. Adding the FK restricts future physical deletion of referenced identities, as intended. Current API has no chord physical-delete operation.
- Migration itself invokes no RPC, seed or backfill and updates no existing chord. A later explicit Admin default change intentionally updates existing diagram fields. Source/proposal and pending contain no Song schema/content changes.

## Separate existing ACL risk

`ALL` on chords gives client roles more rights than required, including TRUNCATE/REFERENCES/TRIGGER. RLS governs normal row DML; it does **not** govern TRUNCATE or REFERENCES. This does not establish an HTTP TRUNCATE endpoint, but is an existing database privilege risk. Public SELECT of legacy chord data also remains governed by the old policies, not the new active-user policy. No automatic REVOKE/policy edit was added. If hardening is desired, approve a separate narrowly scoped change after checking legacy consumers.

Official references: [PostgreSQL 17 row security](https://www.postgresql.org/docs/17/ddl-rowsecurity.html), [CREATE FUNCTION ownership/security modes](https://www.postgresql.org/docs/17/sql-createfunction.html).

Supabase default privileges can add permissions before these explicit REVOKEs. The fresh preflight reports default ACL and rejects unknown default grantees; recognized service_role extras must still be reviewed. Do not equate this fixture's ACL result with actual hosted effective privileges or unknown inherited roles.

## Local verification

Command: `node supabase/review/testing/stage7_1_2_chord_release.localtest.mjs` — **20/20 PASS**.

Coverage: pinned hashes/identity-only diff/closed transaction boundary; PG17 version; readonly preflight on reported fixture; incompatible-column drift detection and rollback; closed source/pending gates; full DDL/PLpgSQL; C snapshot, old RLS/policies/ACL/PK/unique preservation; new ownership/ACL/RLS; service-only EXECUTE; invalid constraints/FKs; RPC create/update/default sync; failed default atomic rollback; unique-default conflict; active/blocked access; one-shot object drift; existing broad ACL retained; outer rollback restores full baseline and removes both tables/RPC. Gate opening occurs only in a RAM string for fixture testing; no disk gate changed. No import artifact was executed, even locally in this release test.

## Required sequence before any execution

1. Operator confirms Dashboard project ref is exactly `tegpwgotenoqisbwigqv` and ensures no concurrent schema deployment. SQL's project literal is an operator assertion, not an independently verified Dashboard identity.
2. Immediately before the approved execution window, run `supabase/review/stage7_1_2_chord_preflight.readonly.sql` in SQL Editor. It uses BEGIN READ ONLY / SELECT / ROLLBACK only. Require all checks PASS and compare returned columns, constraints, policies, table/column/default ACL with the reviewed baseline. Record C's snapshot MD5 for post-execution comparison. Check actual version, role attributes/membership, user_access/auth.uid dependencies, migration grant options, object absence and expected one-C baseline. An intentional new chord before this window changes that baseline and must be reviewed rather than erased.
3. Any failure, unknown catalog field, hash mismatch or changed baseline means STOP. The preflight does not lock out later drift; don't run another deployment between it and execution. Existing in-file one-shot/session guards remain, but do not fully fingerprint the hosted schema.
4. Obtain separate approval for preparing a COMMIT-capable artifact (if desired) and execution. The future release would change only `review_approved=false` to true and the final ROLLBACK to COMMIT in the pinned pending file, followed by exact diff/hash verification. Those changes have **not** been made here. Do not use the full Stage 7 proposal alongside this chord-only alternative.
5. After separately approved execution, use readonly catalogs to verify owner/RLS, policy definitions, constraints/index validity, RPC body/ACL, client effective table/column permissions, service permissions, unchanged C snapshot/legacy schema and old ACL/policies. New tables should be empty if no permitted application write happened. Importing the library remains a separate approval.

## Rollback / ambiguous outcome

Before COMMIT, guard/constraint/permission/lock timeout failures abort the transaction; rollback should leave C and prior catalog untouched, as tested locally. If timeout/disconnect makes outcome ambiguous, do not retry automatically: inspect readonly table/function/index presence, verify source hash and C snapshot first. After COMMIT, an SQL ROLLBACK cannot undo the deployment; freeze further writes and review a forward fix/recovery plan, preserving any newly created content. No DROP/reversal/destructive recovery script is prepared.

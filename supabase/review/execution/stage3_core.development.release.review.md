# Stage 3 Core Development - Release artifact review

Date: 14 November 2026.

**Status: RELEASE_ARTIFACT_READY_FOR_EXECUTION_APPROVAL**

The operator explicitly authorized creating this artifact with exactly two changes. **Execution is NOT authorized.** This file now contains an open approval declaration and an executable final COMMIT; creating it does not permit running it on any database.

## Paths and raw-byte SHA-256

| Artifact | Path | SHA-256 |
|---|---|---|
| Source, unchanged | `supabase/review/stage3_core.proposed.sql` | `8f4be87ca7e7ba0f518709e766ba359776f179f01e802a106622bcdfadcec2ea` |
| Pending, unchanged | `supabase/review/execution/stage3_core.development.pending.sql` | `1c28a04020c5a08a0f4579a09f56fd7c8206d9e06254618d936e3e95f9fd5299` |
| New release, NOT EXECUTED | `supabase/review/execution/stage3_core.development.release.sql` | `170093dda03e6c50717f966ef8359d9756dbd458c1f247895ad0b87697423357` |

Only the release SQL and this new report were created. No existing file was edited. Original encoding/BOM (if any), line endings, whitespace, comments and order were retained outside the two approved token substitutions. Raw size changes by exactly three bytes: false -> true (-1), ROLLBACK -> COMMIT (-2).

## Development identity

| Parameter / guard | Value |
|---|---|
| target_environment | development |
| confirmed_project_ref | tegpwgotenoqisbwigqv |
| expected_database | postgres |
| expected_operator | postgres |
| expected_server_version_num | 170011 (PostgreSQL 17.11) |
| expected_system_identifier | 7692130048193495360 |
| server/client encoding guards | UTF8 / UTF8 |
| replication-role guard | origin |
| review_approved, line 22 | true, only in new release declaration |
| final transaction terminator, line 412 | COMMIT, only in new release |

Source and pending still have review_approved=false and their original final ROLLBACK. Project ref is an operator Dashboard attestation; this static task did not reverify the live server identity.

## Exact unified diff

```diff
--- supabase/review/execution/stage3_core.development.pending.sql
+++ supabase/review/execution/stage3_core.development.release.sql
@@ -19,7 +19,7 @@
 
 DO $review$
 DECLARE
-  review_approved boolean := false;
+  review_approved boolean := true;
   target_environment text := 'development';
   confirmed_project_ref text := 'tegpwgotenoqisbwigqv';
   expected_database text := 'postgres';
@@ -409,4 +409,4 @@
 -- Do not enable a real role provider or upload endpoint until reviewed core,
 -- private bucket and Stage 3 Storage policy are all applied AND integration tested.
 -- ROLLBACK is intentional. Replacing it with COMMIT requires explicit approval.
-ROLLBACK;
+COMMIT;
```

Reversing exactly the line-22 and line-412 token replacements reproduces the pending raw bytes. No global replacement was used. The input tokens were required to appear once at the specified lines before creation; output files were required not to exist.

## Mandatory checks

| Check | Result |
|---|---|
| 1. Source and pending raw-byte hashes match pinned values before creation | PASS |
| 2. Current Final Release Review and recorded local PG17 result match protected inputs; no fixture rerun | PASS |
| 3. Unique gate at line 22 and unique final ROLLBACK at line 412 confirmed | PASS |
| 4. Exactly two line-scoped replacements; reversing them reproduces every pending byte | PASS |
| 5. Approval true occurs exactly once in the authorized declaration | PASS |
| 6. All six Development declarations and UTF8/origin guards unchanged; no identity placeholder | PASS |
| 7. Source/pending/release SQL and PLpgSQL parsed by PostgreSQL major 17 parser (39 SQL / 6 PLpgSQL units) | PASS |
| 8. AST: exactly one initial BEGIN READ COMMITTED and one final COMMIT; no top-level ROLLBACK or nested PLpgSQL transaction terminator | PASS |
| 9. 37 other top-level AST statements and all 5 non-review PLpgSQL units identical; DDL/ACL/RLS/trigger/backfill/assertions unchanged | PASS |
| 10. Written release read back byte-identically; post-creation hashes and parser checks pass | PASS |
| 11. All 43 existing review/docs files unchanged, including source and pending | PASS |
| 12. Unified diff contains exactly two removed lines and two approved replacement lines | PASS |
| 13. No database connection, SQL execution, fixture rerun, Supabase CLI/SQL Editor/psql, deployment or Git commit/push used | PASS |

Parser: pglast v7.22, PostgreSQL grammar 17.7, major 17. These are static parsing/AST checks, **not SQL execution**. The two changed AST nodes are the review DO (gate literal only) and final transaction terminator. Every other top-level statement and all non-review PLpgSQL units remain identical. Byte reversal independently protects the entire payload, including the rest of the review DO.

## Evidence and limitations

- Current Final Release Review is READY_FOR_EXPLICIT_APPROVAL. Source/pending hashes match its pins and the recorded local PG17 result.
- Previous isolated tests recorded 25/25 PASS, all 39 Core statements, 375 ACL cells and rollback tests. They used PGlite PostgreSQL 17.5 with a superuser local operator, not hosted/native 17.11. They were not rerun in this task, and this COMMIT-capable release has never been executed on any database.
- Development preflight 11/11 PASS is the operator-supplied prior result. No live catalog/permissions/schema drift, platform event behavior, lock timing, Auth signup or two-user JWT safety was checked here.
- Original review comments referring to ROLLBACK remain verbatim as required. The executable release terminator is COMMIT; do not treat the preserved comments as a safe-run guard.
- No Supabase connection, SQL execution, table/grant/Admin/bucket/data creation, configuration change, deployment, Git commit or push occurred. AST parsing did not execute the SQL.

## Before requesting separate execution approval

1. Review this exact two-line diff and pin the release SHA-256 above. Obtain explicit permission to execute this exact artifact; the current authorization covers creation only.
2. Operator must reconfirm Development ref, database/operator, version 170011, system identifier, UTF8/origin and current preflight/state. If anything drifted or Core was already applied, stop; do not rerun or weaken a guard.
3. Confirm a fresh dedicated connection, no outer transaction, whole-file execution, quiet signup/write/administrative-DDL window and accepted Development recovery plan. Keep lock/statement/idle timeouts unchanged.
4. Reconfirm accepted effects: existing lessons become draft; existing users receive user/active access; no Admin/bucket/content publication is created by Core.
5. Plan separate approved postflight and ACL verification after execution. A successful COMMIT alone does not prove JWT/RLS safety. Bucket/Storage/Admin/MVP changes and enabling real application access require their own approvals.
6. Any pre-COMMIT error requires ROLLBACK and review. After a successful COMMIT there is no automatic reverse migration; use the reviewed recovery/forward-fix plan, never DROP/reset or grant broad privileges to bypass failure.

**Artifact creation complete. Do not execute the release without a separate operator approval.**

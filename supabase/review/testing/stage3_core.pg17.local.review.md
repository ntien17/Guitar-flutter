# Stage 3 Core - full isolated PostgreSQL 17 test

14 November 2026. **PASS_LOCAL_PG17_ONLY: 25 checks.** Operator permission was
limited to an in-memory-only approval gate and fake local identity. No approval
was given or inferred for a Supabase migration or COMMIT-capable release file.

## What ran

- Engine measured with SQL: PostgreSQL **17.5 / 170005**, PGlite **0.4.5**,
  in-memory WebAssembly, postgres database/operator, UTF8/origin.
- No `.env`, service key, external database URL or Supabase connection was used.
- Source: `supabase/review/stage3_core.proposed.sql`, current repository bytes.
- Only five declarations were changed in RAM: approval true, environment,
  dummy project ref, actual local version, actual local system identifier.
  Reversing the substitutions exactly reproduced the original source.
- First positive run executed the **whole Core in one exec: 39 top-level
  results**, ending with the original ROLLBACK. No statement was omitted,
  reordered, or replaced in the DDL/ACL/RLS/trigger/backfill/assertion payload.
- Second run paused immediately before the original ROLLBACK for additional
  observations and fake functional tests, then issued that original ROLLBACK.
- Third positive run injected an exception after all original Core assertions,
  before the final rollback, to verify transaction abort and explicit recovery.

## Results

| Area | Result |
|---|---|
| Unchanged Development pending with gate false | Rejected before DDL; aborted transaction returns 25P02; rollback restores baseline |
| Whole Core / internal postconditions | All 39 statements PASS with original final ROLLBACK |
| Exact ACL contract | All 375 cells, grant options and runtime/membership checks PASS |
| Standalone postflight | All Core contract checks PASS before rollback |
| Backfill | Three existing fake users receive only user/active |
| Old lessons | Both become draft; old data retained |
| Preservation | Old users/profiles/reminders/progress and handle_new_user source unchanged |
| ACL fault injection | Extra UPDATE(role) detected by actual Core assertion; savepoint rollback restores ACL |
| RLS / roles | Active user sees published only, blocked sees none, fake Admin sees draft + published |
| Mutation restrictions | User cannot edit role/status; service role cannot edit role; backend-equivalent status update/filter/RETURNING succeeds |
| Signup | Original profile/reminder trigger and new access trigger both run; basic/20:00/days 1-5 and user/active retained |
| Successful full-file rollback | No new tables/helper remain; baseline rows, table ACL/RLS metadata, constraints, policies and signup bindings restored |
| Injected post-DDL failure | P0001 then 25P02; explicit rollback restores baseline |
| Files | All five protected input hashes unchanged; source/pending remain false and final ROLLBACK |
| Supabase / explicit COMMIT | 0 connections / 0 COMMIT statements issued |

## Protected SHA-256

Source, unchanged:

```text
8f4be87ca7e7ba0f518709e766ba359776f179f01e802a106622bcdfadcec2ea
```

Development pending, unchanged:

```text
1c28a04020c5a08a0f4579a09f56fd7c8206d9e06254618d936e3e95f9fd5299
```

The complete machine-readable check list and local in-memory SQL hash are in
`stage3_core.pg17.local.result.json`. The open-gate SQL itself was never saved.

## Limits and next boundary

- This is PostgreSQL 17.5 WASM, not native PostgreSQL 17.11 or hosted Supabase.
  PGlite protects its built-in postgres role from demotion (0A000), so the local
  operator remains superuser. Client/service privileges were exercised under
  their actual fixture roles. Hosted operator permission equivalence is not proven.
- The fixture emulates the known signup schema and auto-RLS event trigger;
  Supabase platform services/event triggers, multi-connection locking, real JWT
  verification and Storage HTTP behavior are not reproduced.
- No assertion of real two-user JWT/RLS safety or Production readiness is made.
- The Development pending is ready for a separate release review. It is still
  blocked: review_approved=false and ROLLBACK. Preparing an open-gate/COMMIT
  Development release copy and applying it each require explicit approval;
  isolated-test consent does not authorize either action.

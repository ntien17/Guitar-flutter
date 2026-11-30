# Stage 3 Core - isolated PostgreSQL 17 runner

This directory contains local test artifacts, not deployment scripts. Never paste
the fixture SQL into Supabase. It creates fake roles/schema/data solely inside a
fresh, in-memory PGlite instance. No `.env`, credentials, network database URL or
Supabase client is read by the runner.

## Engine

PGlite `0.4.5`, installed only in `%TEMP%/guitar-stage3-pg17`, was measured with
`SELECT version()` as **PostgreSQL 17.5 / 170005**, UTF8/origin. It is an actual
embedded PostgreSQL engine, not the PostgreSQL 18.6 fixture used previously and
not the hosted PostgreSQL 17.11 target. Docker/native PostgreSQL binaries were
not available on PATH when this runner was prepared.

PGlite protects its built-in `postgres` role against `ALTER ROLE ... NOSUPERUSER`
(SQLSTATE `0A000`). The operator in this fixture therefore remains superuser;
client/service roles use their own explicit ACLs. Do not infer hosted operator
permission equivalence or real-JWT safety from this test.

## Current result

See `stage3_core.pg17.local.result.json` for measured engine identity, protected
source/pending SHA-256 and individual checks. On 14 November 2026 the operator
explicitly allowed an in-memory-only open gate for this isolated test.
**Full Core execution PASS: 25 checks**, including all 39 Core statements in one
exec with original ordering/settings/assertions and final ROLLBACK. Before the
final rollback of a second run, all 375 ACL cells and standalone postflight
checks passed. An injected error after all Core assertions also rolled back to
the complete fixture baseline. This is not a Supabase release approval.

```powershell
node supabase/review/testing/stage3_core.pg17.localtest.mjs --allow-in-memory-approval
```

The flag was authorized only for this local test mechanism. Without the flag,
the runner tests the unchanged closed gate only (four checks) and reports full
Core NOT_RUN; it never constructs open-gate SQL.
With consent, it substitutes only the gate and local identity declarations in
RAM, reverses those substitutions to prove the remaining source is identical,
and keeps the original final ROLLBACK. It never writes an open-gate SQL file.

The full test plan runs the entire Core with one exec, verifies final rollback,
then pauses a second execution immediately before its original rollback for
ACL/postcondition/data/signup/RLS observations. Finally it injects an error after
all Core assertions and verifies transaction abort plus explicit rollback. No
COMMIT is used. Test role/claim switching is not Supabase JWT verification.

## Protected inputs and deployment boundary

- Core source and Development pending remain byte-for-byte unchanged, gate false
  and final ROLLBACK intact. Their hashes are checked at runner exit.
- All schema/data mutations occur inside the embedded fixture, which is closed
  at the end. No bucket, hosted Admin or Supabase data is created.
- Do not prepare a COMMIT-capable Development copy merely because local tests
  pass. A separate operator approval is still required for that release artifact.

# Stage 5.4 release candidate review

Status: READY_FOR_EXPLICIT_EXECUTION_APPROVAL
Target: Development tegpwgotenoqisbwigqv.

Source: `supabase/review/stage5_4_learning_progress.proposed.sql`
Candidate: `supabase/review/execution/stage5_4_learning_progress.development.candidate.sql`
Source and candidate SHA-256: `5a349e8f8a772f0d62239311ac5e21eeb3ec1ed9fa81d9de5aed0f762bdb928a`
Diff: EMPTY; candidate is byte-for-byte identical to proposed.
Gate remains false; final terminator remains ROLLBACK. No executable COMMIT artifact was authorized or generated.

## Supplied preflight

PASS: postgres database/operator; PostgreSQL170011; cluster7692130048193495360;
UTF8 server/client; origin replication role; Stage5.1 JSONB present; Stage5.4 RPC absent.
PASS: ordinary postgres-owned tables, RLS enabled/unforced, two authenticated owner ALL policies;
validated PK/FKs and UNIQUE(user_id,lesson_id); valid/ready indexes; expected missing compatibility columns/index.
PASS: no outgoing memberships; client roles lack SUPERUSER/BYPASSRLS; service_role has BYPASSRLS.
PASS: zero conflicting active-practice users/sessions. All reported table/column grants and schema USAGE inspected.
Existing broad client privileges are migration inputs to remove, not post-migration permissions.
Evidence is the operator-supplied JSON snapshot; no live Supabase connection was used.

## ACL/RLS changes

PUBLIC/anon/authenticated lose table and column privileges on the two scoped tables;
authenticated receives SELECT only, filtered by retained owner policies plus new restrictive active-owner policies.
The server retains existing rights; migration guarantees service SELECT/INSERT/UPDATE, without granting new DELETE.
Observed existing service ALL rights are preserved, including DELETE/TRUNCATE. Fixture now models those actual grants.
The journal is RLS-enabled and inaccessible directly to clients. RPC EXECUTE is revoked from PUBLIC/anon/authenticated and granted to service_role.
Existing PK/FKs and old fields/rows remain intact. New compatibility fields get their reviewed defaults.

## Validation

PG17/PGlite compatibility suite: 24/24 PASS, including no-clock/offline/free NULL-BPM sessions,
unfinalized clocks, UUID retries, cross-account/blocked access, inherited-column ACL rejection,
legacy compiled services sharing fixture data, before/after legacy rows and complete rollback.
Backend targeted HTTP/unit tests: 17/17 PASS. Backend typecheck/build: PASS.
Only test fixture privileges changed this round; proposed SQL logic was preserved.

## Limits and approval boundary

No Supabase SQL execution, migration, seed, gate enablement, deployment or Git commit/push.
Local PG17 and mocked HTTP are not hosted JWT acceptance. Supplied metadata is a snapshot;
confirm Dashboard target and recheck drift/duplicate counts near actual execution.
Existing service_role ALL rights remain powerful; no client receives that key.
The migration locks both tables; a busy Development connection may cause timeout and rollback.
Offline sessions without a server clock retain manual results but receive zero time credit.
Cross-tab browser outbox coordination remains outside this SQL candidate.
Separate approval is needed to produce gate=true/COMMIT execution SQL and to execute it.

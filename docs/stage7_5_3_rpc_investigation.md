# Stage 7.5.3 — Stage70 RPC postcondition investigation

Status: **LINE-ENDINGS-ONLY CONFIRMED; readonly check corrected; hosted rerun pending.**

The operator reports 26/27 postconditions, with only `rpc_definition` failing.
The first attachment contained the SQL query itself, not its result JSON. The
subsequent `stage753_rpc_diagnostic` JSON supplies the actual hosted definition.
Its body is exactly the reviewed baseline after CRLF/CR is canonicalized to LF;
no other character difference exists. Metadata and intended EXECUTE ACL flags pass.
No safe SQL connector is available in this session. No hosted SQL, RPC invocation,
approve/publish action, migration replay or data mutation occurred.

## Exact failing contract

The readonly check targets `public.stage70_save_voicing(uuid,uuid,jsonb)` and requires:

- exactly one function with this name in public;
- owner postgres; SECURITY INVOKER; ordinary function (`prokind=f`);
- VOLATILE (`provolatile=v`); returns jsonb;
- exactly `search_path=pg_catalog` in function settings;
- `md5(prosrc) = 8a4a71a31052131b846975a5adfa9601`.

It hashes **the stored body `prosrc`**, not the wrapper returned by
`pg_get_functiondef`. A change from CREATE FUNCTION to CREATE OR REPLACE FUNCTION
in the displayed wrapper alone does not explain failure. Any listed metadata
condition, not just the MD5, can make this check fail.

## Baseline comparison

Stage 7.1 proposal and Stage 7.4 execution artifact contain identical RPC bodies
(1,506 UTF-8 bytes, LF endings). Both match the expected MD5 above.
Stage 7.5 adds review protection triggers and the separate Stage75 review RPC;
it does not redefine Stage70. No incorrect expected baseline hash was found.

The supplied hosted body has CRLF endings and MD5
`b95f3eefec49c2ea40eca14df612c163`; its LF-canonical MD5 is the expected
`8a4a71a31052131b846975a5adfa9601`. An independent comparison against both repository
baselines confirms exact equality after line-ending conversion only. Owner is
postgres, SECURITY INVOKER, VOLATILE, jsonb return, one overload, fixed search_path;
EXECUTE is limited to postgres/service_role. No functional/security drift was
identified in the supplied RPC evidence. Other 26 PASS checks remain operator evidence.

The diagnostic reported EXACT_BASELINE_MATCH because SQL Editor also converted its
embedded expected-body literal to CRLF. That label previously checked literal equality
without requiring the pinned raw hash. The diagnostic classifier now requires both
for EXACT; canonical-only equality to the pinned baseline reports LINE_ENDINGS_ONLY.

## Smallest safe next step

On the confirmed Development Dashboard `tegpwgotenoqisbwigqv`, rerun only:

`supabase/review/stage7_5_chord_review.postconditions.readonly.sql`

Require **27/27 PASS**, `all_pass=true`, and send its JSON. Do not rerun migration,
preflight/identity import or perform approve/publish actions to resolve this failure.
The postconditions still assume the post-installation, pre-review-write baseline.

The only acceptance expression changed is:

```sql
-- Before
md5(prosrc) = '8a4a71a31052131b846975a5adfa9601'
-- After: normalize line endings only; preserve spaces, literals and comments.
md5(replace(replace(prosrc, E'\r\n', E'\n'), E'\r', E'\n'))
  = '8a4a71a31052131b846975a5adfa9601'
```

Every original owner/security/signature/volatility/return/search_path/overload
condition and the separate EXECUTE check remains unchanged. No actual RPC, migration,
schema, ACL/RLS or application data was modified. No corrective DDL is needed.
The generator was updated so regeneration retains the corrected readonly expression.

The optional diagnostic file remains available for future failures:
`supabase/review/stage7_5_3_stage70_rpc_diagnostic.readonly.sql`. It never invokes the
target RPC; its embedded body is a comparison string in BEGIN READ ONLY / SELECT / ROLLBACK.

Interpretation:

| Classification | Required response |
|---|---|
| EXACT_BASELINE_MATCH | Compare the operator's original JSON/query version and failed metadata flags; do not repair RPC. |
| LINE_ENDINGS_ONLY | If all metadata/ACL flags pass, revise only readonly verification to canonicalize CRLF/CR to LF; retain every owner/security/signature/ACL condition. |
| BODY_DIFFERENCE_REQUIRES_REVIEW | Compare actual source line by line before proposing any corrective SQL. Do not accept the new hash automatically. |
| METADATA_OR_SECURITY_MISMATCH | Identify the failed subcondition and prepare a separate minimal reviewed correction if needed. No automatic repair. |
| MISSING_RPC | Inspect catalog/target identity; never replay the migration as a diagnostic. |

Do not remove arbitrary whitespace or comments to force equality: whitespace
inside SQL literals may be meaningful. The historical preflight and migration
artifacts remain unchanged. A hosted **27/27 rerun is still required**; local test
success does not substitute for that result or for Admin/Flutter acceptance.

## Targeted local verification

`node supabase/review/testing/stage7_5_3_rpc_diagnostic.localtest.mjs`: **14/14 PASS**,
isolated PG17. Covers exact baseline, CRLF-only mismatch, real locking drift,
changed literal whitespace, SECURITY DEFINER, search_path, volatility, excess
EXECUTE, overloads, SQL Editor CRLF conversion of the expected literal, supplied
hosted evidence and missing target. The target RPC is never called.

`node supabase/review/testing/stage7_5_chord_review.localtest.mjs`: **28/28 PASS**,
including all 27 corrected postconditions on a CRLF RPC body, continued rejection
of locking/literal-text drift, existing RLS/ACL/audit/default/rollback cases.

Generator: `node tool/diagnose_stage753_rpc.mjs --check` validates the diagnostic
artifact against both reviewed baseline bodies. No hosted acceptance is claimed.

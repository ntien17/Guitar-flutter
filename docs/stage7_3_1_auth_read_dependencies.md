# Stage 7.3.1 — auth read dependency correction

Scope: readonly preflight and fixture correction only. No proposal/pending migration edit, hosted ACL/RLS update, Auth/Progress/Song application change, gate/secret change or database connection was performed.

## Confirmed preflight defect versus unknown hosted flag

The reported 14/15 result identifies the combined `auth_read_dependencies` AND expression, but does **not** identify which hosted subcondition is false. Do not claim a particular hosted flag until the diagnostic JSON is returned.

Original expression in `supabase/review/stage7_3_chord_preflight.readonly.sql`:

```sql
has_schema_privilege('authenticated','public','USAGE')
AND has_schema_privilege('authenticated','auth','USAGE')
AND has_function_privilege('authenticated','auth.uid()','EXECUTE')
AND has_table_privilege('authenticated','public.user_access','SELECT')
```

Two checks can reject a working stored-policy dependency:

1. Stage 3 source explicitly revokes table-level privileges and grants `SELECT(user_id,role,status)` on `user_access` to authenticated/service_role (lines 186–196 in `stage3_core.proposed.sql`). `has_table_privilege(...,'SELECT')` can therefore be false while the exact referenced columns are readable. The chord-only active-read policy references only `user_id` and `status`, not `SELECT *` or `role`.
2. The owner creates `stage70_active_read` and the existing own-access policy with resolved references to `auth.uid()`. When these stored expressions run, caller EXECUTE is required, but a new name lookup in schema auth is not performed. PG17 fixture proves an authenticated role without auth-schema USAGE can read through those policies while a direct `SELECT auth.uid()` correctly raises 42501. Operator rights to resolve auth.uid when creating a policy remain a separate migration prerequisite; this task does not grant them.

Fixed expression:

```sql
has_schema_privilege('authenticated','public','USAGE')
AND has_function_privilege('authenticated','auth.uid()','EXECUTE')
AND has_column_privilege('authenticated','public.user_access','user_id','SELECT')
AND has_column_privilege('authenticated','public.user_access','status','SELECT')
```

This accepts either legitimate table SELECT or sufficient column SELECT through effective privileges, including inherited grants. It does **not** grant either. Missing public USAGE, auth.uid EXECUTE or either required column remains a preflight failure and was shown to break actual stored-policy reads in RAM.

ACL success is not proof of row visibility. `user_access` RLS, applicable permissive/restrictive policies, the authenticated own-row SELECT condition, function dependencies and role inheritance still require catalog review. A missing own-read policy returns no visible access row and consequently no active chord rows even when the fixed ACL check is true. Nonstandard auth.uid/policy dependencies must be investigated from the diagnostic rather than assumed equivalent.

## Operator readonly diagnostic

New file: `supabase/review/stage7_3_1_auth_dependencies.readonly.sql`.

In the confirmed Development SQL Editor:

1. Run the complete diagnostic file in its BEGIN READ ONLY / ROLLBACK transaction. The final cell `stage731_auth_dependencies` repeats every flag and includes table/column ACL, effective SELECT, RLS/forced flags, complete policy expressions/roles/dependencies, auth.uid definition/EXECUTE ACL and effective inherited role paths. It reads no Auth/user_access rows and sets no JWT or role.
2. To isolate a flag, select/run each numbered SELECT separately. The first four match the original conjuncts; queries 5/6 show the two actually required column privileges; query 7 reports role SELECT for Stage3 comparison only.
3. Return the final JSON. Expected compatible Stage3 pattern may have `table_select=false` and/or `auth_usage=false`, with `public_usage=true`, `uid_execute=true`, `user_id_select=true`, `status_select=true`. Do not demand that informational flags become true.
4. If any required flag is false or the RLS/policy/function metadata differs, stop for a narrowly scoped diagnosis. Do not issue GRANT SELECT on the whole table, grant auth-schema USAGE, disable RLS or edit policies to make a badge pass.
5. Rerun the corrected `supabase/review/stage7_3_chord_preflight.readonly.sql`. Require the seven-chord snapshot and all other checks to remain valid. A new preflight PASS is not migration/import approval; no release or write is authorized by this correction.

## Files and tests

Changed: `tool/review_chords_stage73.mjs` fixes only the generated auth-dependency predicate; generated `stage7_3_chord_preflight.readonly.sql` has the corresponding single check-line replacement. Stage 7.3 fixture now uses the real Stage3 column grants, own-access RLS and no authenticated auth-schema USAGE, instead of masking the defect with table-wide grants. New narrow diagnostic SQL and `supabase/review/testing/stage7_3_1_auth_dependencies.localtest.mjs` provide the isolated cases. This document is the remaining file.

PG17 RAM results: **11/11** dependency tests and **17/17** Stage7.3 compatibility tests PASS. Cases cover column-only success, lack of caller auth-schema USAGE with stored-policy success, direct lookup denial, missing-column/function/public-schema failures, blocked status, missing own-policy visibility, no anon expansion and readonly diagnostic parsing. The Stage7.3 group checks seven-row preservation, RPC/RLS, source pins and rollback. No full test suite was run.

Migration source SHA-256 remains `b059cce0ca5ab176eae16c481c52cd048c938b1ccbbdb88617c7a9e8aa219471`; pending remains `0817dd5d8351d755a0ab5a8f1c3ba654ccf301b66358a1870339b6f12b4aaed2`. Their DDL/RPC/RLS/ACL logic, `review_approved=false` and final ROLLBACK are unchanged. No proposal correction is needed for the demonstrated false-negative predicate.

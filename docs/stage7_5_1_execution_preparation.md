# Stage 7.5.1 — Development execution preparation

Status: **READY_FOR_EXPLICIT_STAGE75_APPROVAL locally; hosted SQL preflight and acceptance BLOCKED.**
Target: `tegpwgotenoqisbwigqv`. Stage 7.4 authorization is not Stage 7.5 DDL approval.
No hosted SQL/RPC mutation, approval, publication, migration or reimport was executed.

## Prepared files

| File | Purpose |
|---|---|
| `supabase/review/stage7_5_chord_review.preflight.readonly.sql` | 21 checks, BEGIN READ ONLY / SELECT / ROLLBACK |
| `supabase/review/execution/stage7_5_chord_review.development.execute.sql` | **Pending, not armed**: Development identity filled; gate false, final ROLLBACK |
| `supabase/review/stage7_5_chord_review.postconditions.readonly.sql` | 27 checks immediately after DDL, before application review writes |

The execution filename is reserved for the requested handoff. It is deliberately
non-executable at its approval gate until the operator grants separate Stage 7.5
approval. Do not run it as-is and interpret the expected gate failure as a migration failure.

Source SHA-256 (unchanged):
`8521301dcb7e94ff6934a1e021c99d6d06f541e8de67029ebe5df6a8287ffb56`

Pending execution SHA-256:
`67a35f25a15228eec8546bbba4ebe074628d23e5b6fbe5dedc6be43e865af3da`

The only raw-byte difference from the proposal is:

```diff
-DECLARE review_approved boolean := false; confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__';
+DECLARE review_approved boolean := false; confirmed_project_ref text := 'tegpwgotenoqisbwigqv';
```

DDL, constraints, RLS, ACL, RPC, triggers, transaction settings and guards are unchanged.
`node tool/prepare_chord_review_stage751.mjs --check` verifies source pin, reverse
identity substitution and all generated files. No COMMIT artifact was created.

## Current hosted evidence

The GET-only Development probe reconfirmed:

- 181 identities; all seven captured legacy chord rows unchanged.
- Exactly one existing normalized Admin voicing; its captured fingerprint matches
  `dccd9671c443ad84636cdd37e92b49b7769238ffacbcac0bbb989ac1d7af1be3`.
- `chord_voicing_reviews` returned HTTP 404 / PGRST205.

There is no connected SQL executor. A REST 404 is not SQL-catalog proof of absence
(schema cache can be stale), and GET evidence is not hosted preflight PASS.
The existing private queue is 188 manifest candidates plus the existing Admin voicing;
none was approved in this run. No usable Admin/User test session or actual physical
playability observation was supplied for hosted acceptance.

## Exact SQL Editor order

1. Confirm the Dashboard project is **tegpwgotenoqisbwigqv** and no schema migration
   is running. The project ref printed by readonly SQL is an operator assertion,
   not independent database proof of the Dashboard project.
2. Run the complete `supabase/review/stage7_5_chord_review.preflight.readonly.sql`.
   Require **21/21 PASS**, `all_pass=true` and the expected postgres/PG17/UTF8/origin
   session. This is permitted now because it is readonly. Send its JSON for comparison.
   Any FAIL/error means STOP. Do not change or restore data to satisfy the baseline.
3. Obtain **separate explicit approval for Stage 7.5 Development DDL**. Until then,
   do not open the execution gate, change the terminator or execute hosted DDL.
4. After that approval, arm the already pinned execution copy with exactly two changes:
   `review_approved boolean := false;` → `true;`, and its final `ROLLBACK;` → `COMMIT;`.
   Record the new SHA-256 and verify the diff has no other changes. The pending hash
   above will intentionally no longer match an armed copy; preserve its review evidence.
   Keep the source proposal unchanged. Rerun the readonly preflight if state/time has changed.
5. Execute the armed file **once** on the confirmed project. On timeout, connection
   loss or uncertain outcome, STOP and inspect catalog state; never automatically retry.
6. Before any review/approval/publish action, run the complete
   `supabase/review/stage7_5_chord_review.postconditions.readonly.sql`. Require
   **27/27 PASS** and `all_pass=true`. Missing objects/errors or failed postconditions
   mean STOP; do not automatically apply corrective SQL.

Do not run Stage 7.3/7.4 migrations or identity import again. If SQL verifies the new
objects but REST still cannot see them, investigate PostgREST cache separately;
do not replay migration or invoke publishing RPCs as a connectivity probe.

## What the checks cover

Preflight verifies the complete captured 181-row baseline, all legacy diagrams and
the existing Admin voicing, old columns/constraints/indexes/RPC, RLS/policy read
dependencies, effective table/column ACL and memberships, necessary migration
ownership/permissions, known default grants, and absence of partial Stage 7.5 objects.
It neither grants permissions nor locks the baseline against later application writes.

Postconditions verify the new private table/defaults, effective private ACL (including
column and inherited permissions), published-only policy, RPC identity/body/owner/
search_path/EXECUTE, protection function/triggers and new PK/FK/unique relationships.
They also preserve the old Stage 7.1 contracts, all original data, zero review rows
and no implicitly published normalized voicing. Existing legacy chords grants are
reported, not expanded or hardened outside scope.

**The postconditions file is a schema-installation check, not an after-acceptance
cleanup check.** It intentionally expects an empty review table and no publication.
Do not rerun it after legitimate review actions and erase evidence to make it pass.

## Hosted acceptance after approval and successful DDL

Use a real authorized Admin/User session and one genuine voicing. Prefer the existing
A alternative outside the seven legacy defaults to avoid modifying those seven.
Validate it, physically test it, record the operator's real observations and only then
approve. Do not copy synthetic PG17 fixture notes as a human playability review.

Publish as an alternative first. Read back the review/audit and normalized row, then
verify the Student API and Flutter show the same published diagram. Check alternative
selection and Flip; explicitly confirm any default promotion. Unpublish and verify
ordinary Users no longer receive that normalized row/preview; confirm prior defaults
are restored and the seven legacy rows remain intact. Keep the audit evidence.
An APPROVED-but-unpublished row must remain invisible. A User/blocked account must
not be able to approve or publish. Never mass-approve the manifest.

## Local verification

`node supabase/review/testing/stage7_5_chord_review.localtest.mjs`: **26/26 PASS** on
isolated PG17. The suite covers the prepared readonly queries, pending diff/gates,
complete migration in an uncommitted RAM transaction, column-ACL tampering, approval
states, duplicate rollback, audit, default restoration/transfer, original Admin-voice
adoption and source drift, 181-row preservation, and successful preflight after rollback.

The unchanged migration source is opened only in RAM for these local tests. No disk
execution gate was opened, no COMMIT was run, and local fixtures are not hosted evidence.
No application source, Auth/Song/Progress logic, secrets, gates, account, bucket or
Production state was changed. No deployment or Git commit/push occurred.

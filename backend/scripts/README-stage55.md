# Development API acceptance (no browser)

Run from the repository root with Node24 and the existing Backend running:

```powershell
node backend/scripts/stage55-acceptance.mjs
```

Create `backend/.env.acceptance.local` locally (already excluded by `.env.*` in
the root gitignore). Do not commit it, paste it into chat or attach credentials
to a command line. Use these variable names with your real TEST values:

```dotenv
ACCEPTANCE_A_EMAIL=
ACCEPTANCE_A_PASSWORD=
ACCEPTANCE_A_USER_ID=
ACCEPTANCE_B_EMAIL=
ACCEPTANCE_B_PASSWORD=
ACCEPTANCE_B_USER_ID=
ACCEPTANCE_C_EMAIL=
ACCEPTANCE_C_PASSWORD=
ACCEPTANCE_C_USER_ID=
ACCEPTANCE_LESSON_ID=
ACCEPTANCE_PRACTICE_BLOCK_ID=
ACCEPTANCE_ALLOW_WRITES=true
ACCEPTANCE_API_BASE_URL=http://127.0.0.1:3000
```

UUID expectations are optional but recommended. A/B must be distinct active
ordinary users. C must have a real Auth session that Backend rejects with
ACCOUNT_BLOCKED. A Supabase Auth rejection alone is reported BLOCKED for the
blocked-JWT scenario, never misrepresented as that API test passing.

Provide a published **test** lesson and a practice block belonging to it. This
is explicit fixture selection, not discovery of an arbitrary published lesson.
The script refuses existing A progress, never edits a lesson, never creates
accounts and never changes status. Run without concurrent activity on these
test accounts. No service-role key is used. Existing `backend/.env` provides
only the selected URL/public Auth key; alternatively override SUPABASE_URL and
SUPABASE_PUBLIC_KEY in the local acceptance file or process environment.
An alternate local credential file may be set via ACCEPTANCE_ENV_FILE.

JWTs obtained by `signInWithPassword` stay in memory. API calls retain each
user's Bearer token and validate Backend identity before testing. Redirects
are refused; project and loopback-Backend guards prevent accidental Production
targets. Credentials/response records are never printed. Output contains only
scenario status/reasons and non-secret run/operation UUIDs. Exit0=all PASS,
exit1=at least one FAIL, exit2=BLOCKED/dependency missing.

Successful writes create one lesson progress row, two operation journal rows
(lesson clock/finalization and offline practice), and one practice session.
The practice has no server clock and must get zero time credit; the lesson
clock gets at most1000ms, and retries must not change counters/revision/time.
No automatic write retry after an ambiguous network failure: the intentional
UUID-replay scenario runs only after confirmed initial successful writes.

Cleanup is deliberately not attempted: there is no safe existing REST DELETE
for progress/journal/practice. Attempted operation UUIDs are printed even on
ambiguous outcomes for operator reconciliation. Do not broadly delete by user,
lesson, timestamp or email. Keep the test receipts and use separately reviewed
operator cleanup if needed. A later run on the same A/lesson is BLOCKED while
progress exists; select another approved unused test fixture instead.

Local tests (mocked transports, not hosted evidence):

```powershell
node --test backend/scripts/stage55-acceptance.test.mjs
```

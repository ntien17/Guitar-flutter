// LOCAL ONLY: embedded in-memory PostgreSQL. Never reads .env or uses a DB URL.
// Without explicit consent flag, tests the closed gate only. Never exports SQL
// with an open gate, never changes the source/pending, and never issues COMMIT.
import { createRequire } from 'node:module';
import { readFile, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';

const root = new URL('../../../', import.meta.url);
const here = new URL('./', import.meta.url);
const inputs = [
  'supabase/review/stage3_core.proposed.sql',
  'supabase/review/execution/stage3_core.development.pending.sql',
  'supabase/review/stage3_preflight.readonly.sql',
  'supabase/review/stage3_verify.readonly.sql',
  'supabase/review/stage3_acl_contract.readonly.sql',
];
const hashes = new Map();
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
for (const path of inputs) hashes.set(path, sha(await readFile(new URL(path, root))));
const core = await readFile(new URL(inputs[0], root), 'utf8');
const pending = await readFile(new URL(inputs[1], root), 'utf8');
const allowMemoryApproval = process.argv.includes('--allow-in-memory-approval');
assert.match(core, /review_approved boolean := false;/);
assert.match(pending, /review_approved boolean := false;/);
assert.match(core, /ROLLBACK;\s*$/);
assert.match(pending, /ROLLBACK;\s*$/);
const require = createRequire(join(tmpdir(), 'guitar-stage3-pg17', 'package.json'));
const { PGlite } = require('@electric-sql/pglite');
const db = new PGlite(); // No path, URL, connection string or persisted data dir.
const result = {
  scope: 'LOCAL PostgreSQL 17 ONLY; fake data; no Supabase connection or release approval',
  full_core_run: 'NOT_RUN', checks: [], source_sha256: hashes.get(inputs[0]),
  pending_sha256: hashes.get(inputs[1]), in_memory_approval_explicitly_allowed: allowMemoryApproval,
};
const A = '00000000-0000-0000-0000-000000000001';
const B = '00000000-0000-0000-0000-000000000002';
const C = '00000000-0000-0000-0000-000000000003';
const D = '00000000-0000-0000-0000-000000000004';
function pass(name) { result.checks.push({ name, status: 'PASS' }); console.log('PASS', name); }
async function scalar(sql) { return (await db.query(sql)).rows[0]; }
async function snapshot() {
  return scalar(`SELECT jsonb_build_object(
    'users',(SELECT jsonb_agg(to_jsonb(u) ORDER BY id) FROM auth.users u),
    'profiles',(SELECT jsonb_agg(to_jsonb(p) ORDER BY id) FROM public.profiles p),
    'reminders',(SELECT jsonb_agg(to_jsonb(r) ORDER BY user_id) FROM public.reminders r),
    'lessons',(SELECT jsonb_agg(to_jsonb(l) ORDER BY id) FROM public.lessons l),
    'progress',(SELECT jsonb_agg(to_jsonb(p) ORDER BY id) FROM public.user_lesson_progress p),
    'tables',(SELECT jsonb_agg(jsonb_build_array(c.oid,c.relname,c.relowner,c.relacl,c.relrowsecurity)
      ORDER BY c.oid) FROM pg_class c WHERE c.relnamespace IN ('public'::regnamespace,'auth'::regnamespace)),
    'constraints',(SELECT jsonb_agg(to_jsonb(k) ORDER BY k.oid) FROM pg_constraint k
      WHERE k.connamespace IN ('public'::regnamespace,'auth'::regnamespace)),
    'policies',(SELECT jsonb_agg(to_jsonb(p) ORDER BY p.oid) FROM pg_policy p),
    'triggers',(SELECT jsonb_agg(to_jsonb(t) ORDER BY t.oid) FROM pg_trigger t
      WHERE t.tgrelid IN ('auth.users'::regclass,'public.lessons'::regclass,'public.profiles'::regclass,'public.reminders'::regclass)),
    'signup',pg_get_functiondef('public.handle_new_user()'::regprocedure)
  ) AS baseline`);
}
async function restored(baseline, name) {
  await db.exec('RESET ROLE;');
  assert.deepEqual(await snapshot(), baseline);
  assert.deepEqual(await scalar("SELECT to_regclass('public.user_access') AS access,to_regclass('public.media_assets') AS media,to_regprocedure('public.stage3_create_user_access()') AS helper"),
    { access: null, media: null, helper: null });
  pass(name);
}
async function as(role, uid = A) {
  assert.ok(['authenticated', 'anon', 'service_role', 'supabase_auth_admin', 'postgres'].includes(role));
  await db.exec(`RESET ROLE; SELECT set_config('request.jwt.claim.sub','${uid}',false); SET ROLE ${role};`);
}
async function rejected(sql, code, name) {
  await db.exec('SAVEPOINT expected_error;');
  let error;
  try { await db.exec(sql); } catch (e) { error = e; }
  await db.exec('ROLLBACK TO SAVEPOINT expected_error; RELEASE SAVEPOINT expected_error;');
  assert.equal(error?.code, code, name); pass(name);
}
try {
  result.engine = await scalar("SELECT version(),current_setting('server_version_num')::integer AS version_num,current_database() AS database,current_user AS operator,(SELECT system_identifier::text FROM pg_control_system()) AS system_identifier");
  assert.equal(Math.floor(result.engine.version_num / 10000), 17);
  pass('Actual running engine is PostgreSQL major 17');
  await db.exec(await readFile(new URL('stage3_core.pg17.fixture.sql', here), 'utf8'));
  result.operator_limit = 'PGlite built-in postgres remains superuser; ALTER ROLE NOSUPERUSER is unsupported (0A000). This is not exact hosted operator equivalence.';
  const baseline = await snapshot();
  let closedError;
  try { await db.exec(pending); } catch (e) { closedError = e; }
  assert.equal(closedError?.code, 'P0001');
  assert.match(closedError.message, /Review not approved/);
  pass('Whole unchanged pending stops at false gate before migration DDL');
  let aborted;
  try { await db.query('SELECT 1'); } catch (e) { aborted = e; }
  assert.equal(aborted?.code, '25P02'); pass('Closed gate leaves transaction aborted');
  await db.exec('ROLLBACK;');
  await restored(baseline, 'Closed-gate rollback preserves complete fixture baseline');
  if (!allowMemoryApproval) {
    result.status = 'WAITING_FOR_EXPLICIT_LOCAL_IN_MEMORY_APPROVAL';
    result.reason = 'Full Core cannot pass review_approved=false. No open-gate SQL was generated or executed.';
  } else {
    const replacements = [
      ['review_approved boolean := false;', 'review_approved boolean := true;'],
      ["target_environment text := '__development_or_production__';", "target_environment text := 'development';"],
      ["confirmed_project_ref text := '__CONFIRMED_TARGET_PROJECT_REF__';", "confirmed_project_ref text := 'aaaaaaaaaaaaaaaaaaaa';"],
      ['expected_server_version_num integer := 0;', `expected_server_version_num integer := ${result.engine.version_num};`],
      ["expected_system_identifier text := '__TARGET_SYSTEM_IDENTIFIER__';", `expected_system_identifier text := '${result.engine.system_identifier}';`],
    ];
    let memoryCore = core;
    for (const [before, after] of replacements) {
      assert.equal(memoryCore.split(before).length - 1, 1); memoryCore = memoryCore.replace(before, after);
    }
    let reversed = memoryCore;
    for (const [before, after] of replacements) reversed = reversed.replace(after, before);
    assert.equal(reversed, core); pass('RAM-only test changes exactly gate + four fixture identity declarations');
    result.memory_sql_sha256 = sha(memoryCore);
    // First run: the COMPLETE Core in ONE exec, final ROLLBACK intact.
    const fullResults = await db.exec(memoryCore);
    assert.equal(fullResults.length, 39);
    result.full_core_run = 'PASS'; result.full_core_top_level_results = fullResults.length;
    pass('Complete Core: all 39 statements, original ordering/settings/postconditions and final ROLLBACK');
    await restored(baseline, 'Complete successful Core rollback restores rows, metadata, policies, keys, ACLs and signup');

    // Second run pauses before the original final ROLLBACK for observations.
    // No Core statement is reordered/replaced; additional test queries run in
    // its open transaction. The original ROLLBACK is always issued afterward.
    const end = memoryCore.lastIndexOf('ROLLBACK;');
    const prefix = memoryCore.slice(0, end), rollback = memoryCore.slice(end);
    await db.exec(prefix);
    const aclText = await readFile(new URL(inputs[4], root), 'utf8');
    const aclQuery = aclText.slice(aclText.indexOf('WITH acl_runtime'), aclText.lastIndexOf('ROLLBACK;'));
    const acl = (await scalar(aclQuery)).stage3_acl_contract;
    assert.equal(acl.status, 'PASS'); assert.equal(acl.checks, 375);
    pass('375 effective ACL cells, grant options and runtime/membership checks PASS before rollback');
    const verifyText = await readFile(new URL(inputs[3], root), 'utf8');
    const verifyQuery = verifyText.slice(verifyText.indexOf('WITH expected'), verifyText.lastIndexOf('ROLLBACK;'));
    const verification = (await scalar(verifyQuery)).stage3_verification_metadata;
    assert.ok(verification.core_contract_checks.every(c => c.status === 'PASS'));
    pass('All standalone postflight Core contract checks PASS on PostgreSQL 17');
    assert.deepEqual(await scalar("SELECT count(*)::integer AS n,bool_and(role='user' AND status='active') AS defaults FROM public.user_access"), { n: 3, defaults: true });
    pass('Backfill creates only user/active for all three existing fake users');
    assert.deepEqual(await scalar("SELECT count(*)::integer AS n,bool_and(status='draft' AND description='' AND cover_media_id IS NULL) AS defaults FROM public.lessons"), { n: 2, defaults: true });
    pass('All old lessons become draft with original rows retained');
    const oldNow = await snapshot();
    for (const key of ['users', 'profiles', 'reminders', 'progress', 'signup']) assert.deepEqual(oldNow.baseline[key], baseline.baseline[key]);
    pass('Old users/profiles/reminders/progress and handle_new_user definition unchanged');
    const aclDo = memoryCore.match(/DO \$acl_contract\$[\s\S]*?\$acl_contract\$;/)[0];
    await db.exec('SAVEPOINT acl_fault; GRANT UPDATE(role) ON public.user_access TO service_role;');
    await rejected(aclDo, 'P0001', 'Actual Core ACL postcondition catches injected role-update grant');
    await db.exec('ROLLBACK TO SAVEPOINT acl_fault; RELEASE SAVEPOINT acl_fault;');
    assert.equal((await scalar(aclQuery)).stage3_acl_contract.status, 'PASS');
    pass('Savepoint rollback removes injected ACL privilege');
    await db.exec(`UPDATE public.user_access SET role='admin' WHERE user_id='${C}';
      UPDATE public.user_access SET status='blocked' WHERE user_id='${B}';
      UPDATE public.lessons SET status='published' WHERE id='10000000-0000-0000-0000-000000000001';`);
    await as('authenticated', A);
    assert.deepEqual(await scalar('SELECT count(*)::integer AS n FROM public.lessons'), { n: 1 }); pass('Active user sees only published lesson');
    await rejected(`UPDATE public.user_access SET role='admin' WHERE user_id='${A}'`, '42501', 'User cannot self-promote');
    await rejected(`UPDATE public.user_access SET status='active' WHERE user_id='${A}'`, '42501', 'User cannot edit access status');
    await as('authenticated', B);
    assert.deepEqual(await scalar('SELECT count(*)::integer AS n FROM public.lessons'), { n: 0 }); pass('Blocked user sees no lessons');
    await as('authenticated', C);
    assert.deepEqual(await scalar('SELECT count(*)::integer AS n FROM public.lessons'), { n: 2 }); pass('Admin JWT-equivalent role sees draft and published');
    await as('service_role');
    assert.deepEqual(await scalar(`UPDATE public.user_access SET status='blocked' WHERE user_id='${A}' AND role='user' RETURNING user_id,role,status`), { user_id: A, role: 'user', status: 'blocked' }); pass('Backend-equivalent status UPDATE WHERE role=user RETURNING succeeds');
    await rejected(`UPDATE public.user_access SET role='admin' WHERE user_id='${A}'`, '42501', 'Service role cannot update role');
    await as('supabase_auth_admin', D);
    await db.exec(`INSERT INTO auth.users(id,email) VALUES('${D}','new-fixture@example.invalid');`);
    await as('postgres');
    assert.deepEqual(await scalar(`SELECT a.role,a.status,p.level,r.reminder_time,r.days_of_week FROM public.user_access a JOIN public.profiles p ON p.id=a.user_id JOIN public.reminders r ON r.user_id=a.user_id WHERE a.user_id='${D}'`), { role: 'user', status: 'active', level: 'basic', reminder_time: '20:00', days_of_week: [1,2,3,4,5] });
    pass('Both real fixture signup triggers run and preserve profile/reminder defaults');
    await db.exec(rollback);
    await restored(baseline, 'Probe run rolls back all Core DDL and additional fake user/content/access changes');

    // Failure after ALL Core postconditions but before the final ROLLBACK.
    let failure;
    try { await db.exec(prefix + "\nDO $$ BEGIN RAISE EXCEPTION 'isolated rollback injection'; END $$;\n" + rollback); }
    catch (e) { failure = e; }
    assert.equal(failure?.code, 'P0001'); assert.match(failure.message, /isolated rollback injection/);
    pass('Injected post-DDL failure aborts complete Core transaction');
    let failedTransaction;
    try { await db.query('SELECT 1'); } catch (e) { failedTransaction = e; }
    assert.equal(failedTransaction?.code, '25P02');
    await db.exec('ROLLBACK;');
    await restored(baseline, 'Explicit rollback after injected failure restores all baseline rows/metadata/ACLs');
    result.status = 'PASS_LOCAL_PG17_ONLY';
  }
} catch (e) {
  result.status = 'FAIL'; result.error = { code: e.code, message: e.message, where: e.where };
  console.error('FAIL', result.error); process.exitCode = 1;
} finally {
  try { await db.exec('ROLLBACK; RESET ROLE;'); } catch {}
  await db.close();
  result.inputs_unchanged = true;
  for (const [path, hash] of hashes) {
    if (sha(await readFile(new URL(path, root))) !== hash) result.inputs_unchanged = false;
  }
  if (!result.inputs_unchanged) { result.status = 'FAIL_INPUT_CHANGED'; process.exitCode = 1; }
  result.supabase_connections = 0; result.commit_statements_issued = 0;
  await writeFile(new URL('stage3_core.pg17.local.result.json', here), JSON.stringify(result, null, 2) + '\n');
  console.log(JSON.stringify({ status: result.status, engine: result.engine?.version_num, full_core_run: result.full_core_run, passed: result.checks.length, inputs_unchanged: result.inputs_unchanged }));
}

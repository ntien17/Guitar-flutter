// Manual Development test runner. Never run automatically against any backend.
// Uses built-in fetch; receives public key + real A/B access JWTs through env.
// Prints check labels/status only; never response data, tokens or raw errors.
// Default READ ONLY. Write probes require explicit test-account-only opt-in.
import assert from 'node:assert/strict';

const env = process.env;
const required = (name) => {
  if (!env[name]) throw new Error(`Missing setting: ${name}`);
  return env[name];
};
const profileCols = 'id,full_name,avatar_url,level,created_at,updated_at';
const reminderCols = 'user_id,is_enabled,reminder_time,days_of_week,updated_at';
let failures = 0;
const check = async (label, run) => {
  try { await run(); console.log(`PASS ${label}`); }
  catch { failures++; console.error(`FAIL ${label}`); }
};

async function main() {
  const base = new URL(required('SUPABASE_DEV_URL'));
  const ref = required('SUPABASE_DEV_PROJECT_REF');
  assert.equal(base.protocol, 'https:');
  assert.equal(base.hostname, `${ref}.supabase.co`);
  assert.equal(base.pathname, '/');
  assert.equal(base.search, '');
  assert.equal(base.hash, '');
  assert.equal(base.username, '');
  assert.equal(base.password, '');
  assert.equal(required('GUITAR_RLS_DEV_CONFIRMED'), 'yes');
  const key = required('SUPABASE_DEV_PUBLIC_KEY');
  assert.ok(!key.startsWith('sb_secret_'));
  if (key.split('.').length === 3) {
    assert.equal(JSON.parse(Buffer.from(key.split('.')[1], 'base64url')).role, 'anon');
  } else {
    assert.ok(key.startsWith('sb_publishable_'));
  }
  const tokens = [required('GUITAR_RLS_JWT_A'), required('GUITAR_RLS_JWT_B')];
  assert.notEqual(tokens[0], tokens[1]);
  const request = async (path, {token, method = 'GET', body, representation = false} = {}) => {
    const headers = {apikey: key, 'Content-Type': 'application/json'};
    if (token) headers.Authorization = `Bearer ${token}`;
    // Legacy anon key is itself a JWT; publishable keys must not be Bearer tokens.
    else if (key.split('.').length === 3) headers.Authorization = `Bearer ${key}`;
    if (representation) headers.Prefer = 'return=representation';
    const response = await fetch(new URL(path, base), {
      method, headers, body: body === undefined ? undefined : JSON.stringify(body),
      redirect: 'error', signal: AbortSignal.timeout(15000),
    });
    const text = await response.text();
    let data = null;
    if (text) { try { data = JSON.parse(text); } catch { /* status assertion will fail */ } }
    return {status: response.status, data};
  };
  const users = [];
  for (const token of tokens) {
    const claims = JSON.parse(Buffer.from(token.split('.')[1], 'base64url'));
    assert.equal(claims.role, 'authenticated');
    const auth = await request('/auth/v1/user', {token});
    assert.equal(auth.status, 200);
    assert.match(auth.data.id, /^[0-9a-f-]{36}$/i);
    assert.equal(auth.data.id, claims.sub);
    users.push(auth.data.id);
  }
  assert.notEqual(users[0], users[1]);
  const write = env.GUITAR_RLS_WRITE_TESTS === 'approved-test-accounts-only';
  // Read each target through its OWN JWT before any probes. Cross-user writes
  // submit the existing values so a failed security boundary does not change
  // a schedule/name; timestamps may still advance on dedicated test accounts.
  const baseline = [];
  for (let i = 0; i < 2; i++) {
    const profile = await request(`/rest/v1/profiles?id=eq.${users[i]}&select=${profileCols}`, {token: tokens[i]});
    const reminder = await request(`/rest/v1/reminders?user_id=eq.${users[i]}&select=${reminderCols}`, {token: tokens[i]});
    assert.equal(profile.status, 200); assert.equal(profile.data.length, 1);
    assert.equal(reminder.status, 200); assert.equal(reminder.data.length, 1);
    baseline.push({profile: profile.data[0], reminder: reminder.data[0]});
    if (env.GUITAR_RLS_EXPECT_SIGNUP_DEFAULTS === 'yes') {
      assert.equal(profile.data[0].level, 'basic');
      assert.equal(reminder.data[0].is_enabled, true);
      assert.equal(reminder.data[0].reminder_time, '20:00');
      assert.deepEqual(reminder.data[0].days_of_week, [1,2,3,4,5]);
    }
  }
  const own = [];
  for (let i = 0; i < 2; i++) {
    const token = tokens[i], id = users[i], other = users[1-i];
    const label = i === 0 ? 'A' : 'B';
    const read = async (table, cols, filter) => {
      const result = await request(`/rest/v1/${table}?select=${cols}${filter ? `&${filter}` : ''}`, {token});
      assert.equal(result.status, 200);
      assert.ok(Array.isArray(result.data));
      return result.data;
    };
    await check(`${label}: profile list contains only own existing row`, async () => {
      const rows = await read('profiles', profileCols);
      assert.equal(rows.length, 1); assert.equal(rows[0].id, id);
      own[i] = rows[0];
    });
    await check(`${label}: reminders list contains only own existing row`, async () => {
      const rows = await read('reminders', reminderCols);
      assert.equal(rows.length, 1); assert.equal(rows[0].user_id, id);
    });
    for (const [table, cols, pk] of [['profiles', profileCols, 'id'], ['reminders', reminderCols, 'user_id']]) {
      await check(`${label}: cannot read other ${table}`, async () => {
        assert.deepEqual(await read(table, cols, `${pk}=eq.${other}`), []);
      });
    }
    if (!write) continue;
    // A successful forbidden write is a security failure. Only dedicated accounts!
    const denied = async (table, method, filter, body) => {
      const result = await request(`/rest/v1/${table}${filter ? `?${filter}` : ''}`,
        {token, method, body});
      assert.equal(result.status, 403);
      assert.equal(result.data?.code, '42501');
    };
    for (const [field, value] of [['id', id], ['level', 'basic'],
      ['created_at', '2026-11-12T00:00:00Z'], ['updated_at', '2026-11-12T00:00:00Z']]) {
      await check(`${label}: profile UPDATE ${field} denied`, () =>
        denied('profiles', 'PATCH', `id=eq.${id}`, {[field]: value}));
    }
    for (const [field, value] of [['level', 'basic'], ['created_at', '2026-11-12T00:00:00Z'],
      ['updated_at', '2026-11-12T00:00:00Z']]) {
      await check(`${label}: profile INSERT ${field} denied`, () =>
        denied('profiles', 'POST', '', {id, [field]: value}));
    }
    await check(`${label}: cannot INSERT other profile`, () =>
      denied('profiles', 'POST', '', {id: other}));
    await check(`${label}: cannot INSERT other reminders`, () =>
      denied('reminders', 'POST', '', {user_id: other}));
    await check(`${label}: reminders UPDATE user_id denied`, () =>
      denied('reminders', 'PATCH', `user_id=eq.${id}`, {user_id: id}));
    await check(`${label}: reminders UPDATE updated_at denied`, () =>
      denied('reminders', 'PATCH', `user_id=eq.${id}`, {updated_at: '2026-11-12T00:00:00Z'}));
    await check(`${label}: reminders INSERT updated_at denied`, () =>
      denied('reminders', 'POST', '', {user_id: id, updated_at: '2026-11-12T00:00:00Z'}));
    for (const [table, cols, pk, body] of [
      ['profiles', profileCols, 'id', {full_name: baseline[1-i].profile.full_name}],
      ['reminders', reminderCols, 'user_id', {is_enabled: baseline[1-i].reminder.is_enabled}],
    ]) {
      await check(`${label}: other ${table} UPDATE affects zero rows`, async () => {
        const result = await request(`/rest/v1/${table}?${pk}=eq.${other}&select=${cols}`,
          {token, method: 'PATCH', body, representation: true});
        assert.equal(result.status, 200); assert.deepEqual(result.data, []);
      });
      // Never target any real row for DELETE, even if security is broken.
      await check(`${label}: DELETE ${table} permission denied (nonexistent target)`, () =>
        denied(table, 'DELETE', `${pk}=eq.00000000-0000-0000-0000-000000000000`));
    }
    await check(`${label}: own name/avatar write works; protected fields stay stable`, async () => {
      assert.ok(own[i]);
      const before = own[i];
      const result = await request(`/rest/v1/profiles?id=eq.${id}&select=${profileCols}`,
        {token, method: 'PATCH', body: {full_name: before.full_name, avatar_url: before.avatar_url}, representation: true});
      assert.equal(result.status, 200); assert.equal(result.data.length, 1);
      for (const field of ['id','full_name','avatar_url','level','created_at']) {
        assert.deepEqual(result.data[0][field], before[field]);
      }
      assert.ok(result.data[0].updated_at);
    });
    await check(`${label}: own reminders settings write works; timestamp is server-managed`, async () => {
      const [before] = await read('reminders', reminderCols, `user_id=eq.${id}`);
      assert.ok(before);
      const result = await request(`/rest/v1/reminders?user_id=eq.${id}&select=${reminderCols}`,
        {token, method: 'PATCH', body: {is_enabled: before.is_enabled,
          reminder_time: before.reminder_time, days_of_week: before.days_of_week}, representation: true});
      assert.equal(result.status, 200); assert.equal(result.data.length, 1);
      for (const field of ['user_id','is_enabled','reminder_time','days_of_week']) {
        assert.deepEqual(result.data[0][field], before[field]);
      }
      assert.ok(result.data[0].updated_at);
    });
  }
  for (const [table, cols] of [['profiles', profileCols], ['reminders', reminderCols]]) {
    await check(`anon cannot read ${table}`, async () => {
      const result = await request(`/rest/v1/${table}?select=${cols}`);
      assert.ok([401, 403].includes(result.status)); assert.equal(result.data?.code, '42501');
    });
  }
  console.log(write ? 'Mode: dedicated-account write probes (no row deletions).' : 'Mode: READ ONLY; write probes SKIPPED.');
  console.log(`Failures: ${failures}. No SQL TRUNCATE or RPC invocation was attempted.`);
  if (failures) process.exitCode = 1;
}
main().catch(() => { console.error('FAIL setup/transport; verify dev settings, JWT validity and dedicated accounts locally.'); process.exitCode = 1; });

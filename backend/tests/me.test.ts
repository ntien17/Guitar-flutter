import { test } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { parseEnv } from '../src/config/env.js';
import { SupabaseClientFactory } from '../src/lib/supabase.js';

const a = '11111111-1111-4111-8111-111111111111';
const b = '22222222-2222-4222-8222-222222222222';
const token = (id: string) => `e30.${Buffer.from(JSON.stringify({ sub: id })).toString('base64url')}.signature`;
const config = parseEnv({ NODE_ENV: 'test', SUPABASE_URL: 'https://mock.supabase.co',
  SUPABASE_PUBLIC_KEY: 'sb_publishable_mock_only', CORS_ORIGINS: 'http://localhost:5173' });
const profile = (id: string) => ({ id, full_name: 'Default learner', avatar_url: null, level: 'basic', created_at: null });
const reminder = (id: string) => ({ user_id: id, is_enabled: true, reminder_time: '20:00', days_of_week: [1, 2, 3, 4, 5], updated_at: null });
function fixture(options: { deny?: boolean; raceProfile?: boolean; raceReminder?: boolean; invisible?: boolean; outage?: boolean } = {}) {
  const profiles = new Map<string, Record<string, unknown>>();
  const reminders = new Map<string, Record<string, unknown>>();
  const writes: { table: string; body: Record<string, unknown> }[] = [];
  const json = (value: unknown, status = 200) => new Response(JSON.stringify(value), {
    status, headers: { 'content-type': 'application/json', 'x-supabase-api-version': '2024-01-01' },
  });
  const transport: typeof fetch = async (input, init) => {
    const url = new URL(String(input));
    const headers = new Headers(init?.headers);
    const id = headers.get('authorization') === `Bearer ${token(a)}` ? a : headers.get('authorization') === `Bearer ${token(b)}` ? b : null;
    assert.equal(headers.get('apikey'), config.supabasePublicKey);
    if (url.pathname === '/auth/v1/user') return id ? json({ id }) : json({ code: 'bad_jwt' }, 401);
    assert.ok(id, 'Only verified user-context can access mock DB');
    if (url.pathname === '/rest/v1/user_access') {
      assert.equal(url.searchParams.get('user_id'), `eq.${id}`);
      return json([{ user_id: id, role: 'user', status: 'active' }]);
    }
    if (options.deny) return json({ code: '42501', message: 'PRIVATE DB detail' }, 403);
    if (options.outage) return json({ code: '08006', message: 'PRIVATE connection' }, 503);
    const table = url.pathname.split('/').at(-1)!;
    assert.ok(['profiles', 'reminders'].includes(table));
    const records = table === 'profiles' ? profiles : reminders;
    const key = table === 'profiles' ? 'id' : 'user_id';
    const method = init?.method ?? 'GET';
    if (method !== 'POST') assert.equal(url.searchParams.get(key), `eq.${id}`, 'Every read/update must filter own JWT id');
    assert.ok(!url.searchParams.get('select')?.includes('profiles.updated_at'));
    if (table === 'profiles') assert.ok(!url.searchParams.get('select')?.includes('updated_at'));
    if (method === 'GET') return json(records.has(id) ? [records.get(id)] : []);
    const body = JSON.parse(String(init?.body)) as Record<string, unknown>;
    writes.push({ table, body });
    if (method === 'POST') {
      assert.equal(body[key], id);
      const race = table === 'profiles' ? options.raceProfile : options.raceReminder;
      if (race || records.has(id)) {
        if (race && !options.invisible) records.set(id, table === 'profiles' ? profile(id) : { ...reminder(id), reminder_time: '21:00' });
        return json({ code: '23505', message: 'duplicate' }, 409);
      }
      records.set(id, { ...(table === 'profiles' ? profile(id) : reminder(id)), ...body });
      return url.searchParams.has('select') ? json(records.get(id), 201) : new Response(null, { status: 201 });
    }
    assert.equal(method, 'PATCH');
    if (!records.has(id)) return json([]);
    records.set(id, { ...records.get(id), ...body });
    return json(records.get(id));
  };
  const clients = new SupabaseClientFactory(config, transport);
  return { app: createApp(config, { clients }), profiles, reminders, writes };
}
const base = '/api/v1/me';

test('all me endpoints require valid JWT including expired/rejected tokens', async () => {
  const { app } = fixture();
  for (const path of ['/profile', '/reminders']) {
    await request(app).get(base + path).expect(401);
    await request(app).patch(base + path).send({}).expect(401);
    await request(app).get(base + path).auth(token('expired'), { type: 'bearer' }).expect(401);
  }
  await request(app).post(base + '/profile/ensure').expect(401);
});

test('profile GET is read-only; ensure is idempotent and preserves signup data', async () => {
  const { app, profiles, writes } = fixture();
  const missing = await request(app).get(base + '/profile').auth(token(a), { type: 'bearer' }).expect(200);
  assert.equal(missing.body.data, null);
  assert.equal(writes.length, 0);
  await request(app).post(base + '/profile/ensure').auth(token(a), { type: 'bearer' }).expect(200);
  assert.deepEqual(writes[0]?.body, { id: a });
  profiles.set(a, { ...profile(a), full_name: 'From signup' });
  const again = await request(app).post(base + '/profile/ensure').auth(token(a), { type: 'bearer' }).expect(200);
  assert.equal(again.body.data.full_name, 'From signup');
  assert.equal(writes.length, 1);
});

test('concurrent profile ensures use PK conflicts safely and never overwrite fields', async () => {
  const { app, profiles } = fixture({ raceProfile: true });
  await Promise.all(Array.from({ length: 8 }, () => request(app).post(base + '/profile/ensure').auth(token(a), { type: 'bearer' }).expect(200)));
  assert.equal(profiles.size, 1);
  const hidden = fixture({ raceProfile: true, invisible: true });
  await request(hidden.app).post(base + '/profile/ensure').auth(token(a), { type: 'bearer' }).expect(409);
});

test('profile PATCH accepts only name/avatar and persists reads; missing profile is 404', async () => {
  const { app, profiles } = fixture();
  await request(app).patch(base + '/profile').auth(token(a), { type: 'bearer' }).send({ full_name: 'Name' }).expect(404);
  profiles.set(a, profile(a));
  await request(app).patch(base + '/profile').auth(token(a), { type: 'bearer' }).send({ full_name: '  An  ', avatar_url: 'https://example.test/a.png' }).expect(200);
  const result = await request(app).get(base + '/profile').auth(token(a), { type: 'bearer' }).expect(200);
  assert.equal(result.body.data.full_name, 'An');
  for (const body of [{}, { full_name: '' }, { full_name: ' ' }, { full_name: 'x'.repeat(101) },
    { avatar_url: 'javascript:alert(1)' }, { avatar_url: 'http://example.test' }, { avatar_url: 'not-a-url' }, { avatar_url: 'https://' },
    { id: b }, { level: 'expert' }, { created_at: null }, { updated_at: null }, { full_name: 'An', role: 'admin' }]) {
    await request(app).patch(base + '/profile').auth(token(a), { type: 'bearer' }).send(body).expect(422);
  }
  await request(app).patch(base + '/profile').auth(token(a), { type: 'bearer' }).send({ avatar_url: null }).expect(200);
});

test('reminder GET returns virtual defaults; PATCH creates missing row with DB defaults', async () => {
  const { app, reminders, writes } = fixture();
  const initial = await request(app).get(base + '/reminders').auth(token(a), { type: 'bearer' }).expect(200);
  assert.deepEqual(initial.body, { data: reminder(a), meta: { persisted: false } });
  assert.equal(writes.length, 0);
  const saved = await request(app).patch(base + '/reminders').auth(token(a), { type: 'bearer' }).send({ is_enabled: false }).expect(200);
  assert.equal(saved.body.meta.persisted, true);
  assert.equal(saved.body.data.reminder_time, '20:00');
  assert.deepEqual(reminders.get(a)?.days_of_week, [1, 2, 3, 4, 5]);
  assert.deepEqual(writes.at(-1)?.body, { user_id: a, is_enabled: false });
});

test('reminder insert conflict retries partial update without clobbering winner settings', async () => {
  const { app, reminders } = fixture({ raceReminder: true });
  await request(app).patch(base + '/reminders').auth(token(a), { type: 'bearer' }).send({ is_enabled: false }).expect(200);
  assert.equal(reminders.get(a)?.reminder_time, '21:00');
  assert.equal(reminders.get(a)?.is_enabled, false);
});

test('reminder time/day/boolean/allowlist validation and round-trip', async () => {
  const { app } = fixture();
  for (const body of [{}, { reminder_time: '24:00' }, { reminder_time: '7:00' }, { reminder_time: '12:60' },
    { reminder_time: '20:00:00' }, { days_of_week: [1, 1] }, { days_of_week: [0] },
    { days_of_week: [8] }, { days_of_week: [1.5] }, { days_of_week: ['1'] },
    { is_enabled: 'true' }, { is_enabled: null }, { user_id: b }, { updated_at: 'now' }]) {
    await request(app).patch(base + '/reminders').auth(token(a), { type: 'bearer' }).send(body).expect(422);
  }
  for (const time of ['00:00', '23:59']) {
    await request(app).patch(base + '/reminders').auth(token(a), { type: 'bearer' })
      .send({ reminder_time: time, days_of_week: [], is_enabled: true }).expect(200);
    const read = await request(app).get(base + '/reminders').auth(token(a), { type: 'bearer' }).expect(200);
    assert.equal(read.body.data.reminder_time, time);
    assert.deepEqual(read.body.data.days_of_week, []);
  }
});

test('A cannot request B by query/payload/path; concurrent requests preserve own client and rows', async () => {
  const { app, profiles, reminders } = fixture();
  profiles.set(a, profile(a)); profiles.set(b, profile(b));
  reminders.set(a, reminder(a)); reminders.set(b, reminder(b));
  await request(app).get(base + `/profile?id=${b}`).auth(token(a), { type: 'bearer' }).expect(422);
  await request(app).get(base + `/profile/${b}`).auth(token(a), { type: 'bearer' }).expect(404);
  const results = await Promise.all([a, b, a, b].map(async (id) => {
    const updated = await request(app).patch(base + '/profile').auth(token(id), { type: 'bearer' }).send({ full_name: id }).expect(200);
    const rem = await request(app).patch(base + '/reminders').auth(token(id), { type: 'bearer' }).send({ days_of_week: id === a ? [1] : [7] }).expect(200);
    assert.equal(updated.body.data.id, id); assert.equal(rem.body.data.user_id, id);
    return updated.body.data;
  }));
  assert.equal(results[0].id, a);
  assert.deepEqual(reminders.get(b)?.days_of_week, [7]);
  assert.equal(profiles.get(b)?.full_name, b);
});

test('RLS permission errors and outages use sanitized responses', async () => {
  for (const options of [{ deny: true }, { outage: true }]) {
    const { app } = fixture(options);
    for (const path of ['/profile', '/reminders']) {
      const response = await request(app).get(base + path).auth(token(a), { type: 'bearer' }).expect(options.deny ? 403 : 503);
      assert.ok(!JSON.stringify(response.body).includes('PRIVATE'));
    }
    await request(app).post(base + '/profile/ensure').auth(token(a), { type: 'bearer' }).expect(options.deny ? 403 : 503);
  }
});

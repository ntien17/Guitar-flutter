// Unit/HTTP tests with an intercepted Supabase transport. Tokens are mock
// identifiers, NOT real signed JWTs; these tests make no integration/RLS claim.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { SupabaseClientFactory } from '../src/lib/supabase.js';
import { requireActiveUser } from '../src/middleware/require-active-user.js';
import { requireAdmin } from '../src/middleware/require-admin.js';
import { errorHandler } from '../src/middleware/error-handler.js';
import { createMockSupabase, mockIds, mockToken } from '../src/testing/mock-supabase.js';

const userToken = mockToken('user');
const adminToken = mockToken('admin');
const blockedToken = mockToken('blocked');
async function setup(overrides: NodeJS.ProcessEnv = {}) {
  const fixture = await createMockSupabase(overrides);
  return { ...fixture, app: createApp(fixture.config, { clients: fixture.clients }) };
}

test('Auth aliases: missing, malformed and Auth-rejected access tokens return 401', async () => {
  const f = await setup();
  for (const path of ['/api/auth/me', '/api/v1/auth/me']) {
    await request(f.app).get(path).expect(401);
    await request(f.app).get(path).set('Authorization', 'Bearer invalid').expect(401);
    const rejected = await request(f.app).get(path)
      .set('Authorization', 'Bearer e30.e30.rejected_signature').expect(401);
    assert.equal(rejected.body.error.code, 'INVALID_TOKEN');
    assert.equal(rejected.headers['www-authenticate'], 'Bearer');
  }
  assert.ok(f.calls.every(call => call.path === '/auth/v1/user'));
});

test('Expired access token rejected by Supabase Auth returns 401 before access lookup', async () => {
  const f = await setup();
  let calls = 0;
  const clients = new SupabaseClientFactory(f.config, async (input) => {
    assert.equal(new URL(String(input)).pathname, '/auth/v1/user');
    calls++;
    return new Response(JSON.stringify({ code: 'session_expired', msg: 'PRIVATE expired detail' }), {
      status: 401, headers: { 'content-type': 'application/json' },
    });
  });
  const response = await request(createApp(f.config, { clients }))
    .get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(401);
  assert.equal(response.body.error.code, 'INVALID_TOKEN');
  assert.equal(calls, 1);
  assert.ok(!JSON.stringify(response.body).includes('PRIVATE'));
});

test('Active user gets public identity/access DTO; legacy alias stays compatible and no service key is used', async () => {
  const f = await setup();
  const current = await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(200);
  const legacy = await request(f.app).get('/api/v1/auth/me').auth(userToken, { type: 'bearer' }).expect(200);
  assert.deepEqual(current.body.data, {
    id: mockIds.user, email: 'user@mock.invalid', role: 'user',
    roleSource: 'trusted_server', accountStatus: 'active', adminEnabled: false,
  });
  assert.deepEqual(legacy.body.data, current.body.data);
  assert.equal(current.headers['cache-control'], 'no-store');
  for (const privateValue of [userToken, f.config.supabaseAdminKey!, 'user_metadata', 'app_metadata', 'access_token'])
    assert.ok(!JSON.stringify(current.body).includes(privateValue));
  assert.ok(f.calls.every(call => call.actor !== 'service'));
  assert.ok(f.calls.every(call => call.method === 'GET'));
  await request(f.app).get('/api/v1/lessons').auth(userToken, { type: 'bearer' }).expect(200);
});

test('User active cannot access Admin API even when Auth metadata and frontend headers claim admin', async () => {
  const f = await setup(); // Mock Auth deliberately supplies user_metadata.role=admin.
  const response = await request(f.app).get('/api/v1/admin/lessons')
    .auth(userToken, { type: 'bearer' }).set('X-Role', 'admin').set('X-User-Id', mockIds.admin).expect(403);
  assert.equal(response.body.error.code, 'FORBIDDEN');
  const me = await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' })
    .set('X-Role', 'admin').expect(200);
  assert.equal(me.body.data.role, 'user');
  await request(f.app).get('/api/auth/me?role=admin').auth(userToken, { type: 'bearer' }).expect(422);
  assert.ok(!f.calls.some(call => call.actor === 'service'));
  assert.ok(f.calls.every(call => call.method === 'GET'));
});

test('Admin active reaches existing Admin API and receives adminEnabled', async () => {
  const f = await setup();
  const me = await request(f.app).get('/api/auth/me').auth(adminToken, { type: 'bearer' }).expect(200);
  assert.equal(me.body.data.role, 'admin');
  assert.equal(me.body.data.accountStatus, 'active');
  assert.equal(me.body.data.adminEnabled, true);
  const before = f.calls.length;
  const lessons = await request(f.app).get('/api/v1/admin/lessons?sort=newest&page_size=5').auth(adminToken, { type: 'bearer' }).expect(200);
  assert.equal(f.calls.slice(before).filter(call => call.path === '/auth/v1/user').length, 1);
  assert.ok(lessons.body.data.some((row: { id: string }) => row.id === f.draftId));
});

test('Blocked User or Admin cannot reach auth/me, User, Profile/Reminders or Admin routes', async () => {
  const f = await setup();
  for (const role of ['user', 'admin']) {
    f.access.set(mockIds.blocked, { user_id: mockIds.blocked, role, status: 'blocked' });
    for (const path of ['/api/auth/me', '/api/v1/auth/me', '/api/v1/lessons', '/api/v1/me/profile', '/api/v1/me/reminders', '/api/v1/admin/lessons']) {
      const response = await request(f.app).get(path).auth(blockedToken, { type: 'bearer' }).expect(403);
      assert.equal(response.body.error.code, 'ACCOUNT_BLOCKED');
    }
  }
  assert.ok(!f.calls.some(call => call.actor === 'service'));
});

test('Disabled access source fails closed in Development, test and production; health remains public', async () => {
  for (const NODE_ENV of ['development', 'test', 'production']) {
    const f = await setup({ NODE_ENV, ACCESS_SOURCE: 'disabled', STAGE3_READ_ENABLED: 'false', STAGE3_WRITE_ENABLED: 'false' });
    const response = await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(503);
    assert.equal(response.body.error.code, 'ACCESS_SOURCE_UNAVAILABLE');
    await request(f.app).get('/api/v1/me/profile').auth(userToken, { type: 'bearer' }).expect(503);
    await request(f.app).get('/health').expect(200);
  }
});

test('Missing/malformed access row and unavailable table fail closed without account creation', async () => {
  const f = await setup();
  f.access.delete(mockIds.user);
  const missing = await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(403);
  assert.equal(missing.body.error.code, 'ACCESS_NOT_READY');
  f.access.set(mockIds.user, { user_id: mockIds.user, role: 'owner', status: 'active' });
  await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(403);
  f.failures.missingAccess = true;
  const unavailable = await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(503);
  assert.equal(unavailable.body.error.code, 'ACCESS_SOURCE_UNAVAILABLE');
  assert.ok(!JSON.stringify(unavailable.body).includes('PRIVATE'));
  assert.ok(f.calls.every(call => call.method === 'GET'));
});

test('A new blocked status is enforced on next request without cached role decisions', async () => {
  const f = await setup();
  await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(200);
  f.access.set(mockIds.user, { user_id: mockIds.user, role: 'user', status: 'blocked' });
  await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(403);
  f.access.set(mockIds.user, { user_id: mockIds.user, role: 'user', status: 'active' });
  await request(f.app).get('/api/auth/me').auth(userToken, { type: 'bearer' }).expect(200);
});

test('Concurrent requests retain separate verified identity and JWT-scoped access-row clients', async () => {
  const f = await setup();
  const accessHeaders: string[] = [];
  const transport: typeof fetch = async (input, init) => {
    const url = new URL(String(input));
    const headers = new Headers(init?.headers);
    if (url.pathname === '/rest/v1/user_access') {
      const auth = headers.get('authorization');
      const uid = auth === `Bearer ${adminToken}` ? mockIds.admin : mockIds.user;
      assert.equal(url.searchParams.get('user_id'), `eq.${uid}`);
      assert.equal(headers.get('apikey'), f.config.supabasePublicKey);
      accessHeaders.push(auth!);
    }
    return f.transport(input, init);
  };
  const app = createApp(f.config, { clients: new SupabaseClientFactory(f.config, transport) });
  const tokens = Array.from({ length: 16 }, (_, i) => i % 2 ? adminToken : userToken);
  const responses = await Promise.all(tokens.map(token => request(app).get('/api/auth/me').auth(token, { type: 'bearer' }).expect(200)));
  responses.forEach((response, i) => {
    assert.equal(response.body.data.id, tokens[i] === adminToken ? mockIds.admin : mockIds.user);
    assert.equal(response.body.data.adminEnabled, tokens[i] === adminToken);
  });
  assert.equal(accessHeaders.length, tokens.length);
});

test('Standalone requireActiveUser and requireAdmin reject missing verified context', async () => {
  const app = express();
  app.get('/user', requireActiveUser, (_req, res) => res.sendStatus(204));
  app.get('/admin', requireAdmin, (_req, res) => res.sendStatus(204));
  app.use(errorHandler);
  await request(app).get('/user').expect(401);
  await request(app).get('/admin').expect(401);
});

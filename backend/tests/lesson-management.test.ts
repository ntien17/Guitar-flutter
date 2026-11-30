// Mock transport HTTP tests only: no Supabase connection or real JWT validation.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { SupabaseClientFactory } from '../src/lib/supabase.js';
import { createMockSupabase, mockToken } from '../src/testing/mock-supabase.js';

const admin = mockToken('admin'), user = mockToken('user'), blocked = mockToken('blocked');
const input = {
  title: 'Luyện hợp âm C', description: 'Bấm từng dây chậm và rõ.',
  topic: 'Hợp âm', level: 'basic', duration_minutes: 15, order_index: 2,
  content_markdown: 'Đặt các ngón tay theo sơ đồ.\n\nGảy từng dây và kiểm tra âm thanh.',
};
async function setup(env: NodeJS.ProcessEnv = {}) {
  const f = await createMockSupabase(env);
  return { ...f, app: createApp(f.config, { clients: f.clients }) };
}
test('Admin lesson lifecycle, explicit archive/restore and legacy DTO/status routes remain compatible', async () => {
  const f = await setup();
  const created = await request(f.app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' }).send(input).expect(201);
  const id = created.body.data.id;
  const path = `/api/v1/admin/lessons/${id}`;
  assert.equal(created.body.data.status, 'draft');
  const detail = await request(f.app).get(path).auth(admin, { type: 'bearer' }).expect(200);
  assert.deepEqual(detail.body.data, created.body.data);
  await request(f.app).patch(path).auth(admin, { type: 'bearer' }).send({ title: 'Tên mới', description: 'Mô tả mới' }).expect(200);
  await request(f.app).post(`${path}/publish`).auth(admin, { type: 'bearer' }).expect(200);
  const visible = await request(f.app).get(`/api/v1/lessons/${id}`).auth(user, { type: 'bearer' }).expect(200);
  assert.equal(visible.body.data.title, 'Tên mới');
  assert.ok(visible.body.data.learning_content.steps.length);
  await request(f.app).post(`${path}/restore`).auth(admin, { type: 'bearer' }).expect(409);
  await request(f.app).post(`${path}/archive`).auth(admin, { type: 'bearer' }).expect(200);
  await request(f.app).get(`/api/v1/lessons/${id}`).auth(user, { type: 'bearer' }).expect(404);
  const archived = await request(f.app).get('/api/v1/admin/lessons?status=archived').auth(admin, { type: 'bearer' }).expect(200);
  assert.ok(archived.body.data.some((row: { id: string }) => row.id === id));
  await request(f.app).post(`${path}/publish`).auth(admin, { type: 'bearer' }).expect(409);
  for (let retry = 0; retry < 2; retry++) {
    const restored = await request(f.app).post(`${path}/restore`).auth(admin, { type: 'bearer' }).expect(200);
    assert.equal(restored.body.data.status, 'draft');
  }
  await request(f.app).get(`/api/v1/lessons/${id}`).auth(user, { type: 'bearer' }).expect(404);
  // Existing React clients use PATCH draft/archive and DELETE as archive.
  await request(f.app).delete(path).auth(admin, { type: 'bearer' }).expect(200);
  await request(f.app).patch(path).auth(admin, { type: 'bearer' }).send({ status: 'draft' }).expect(200);
  assert.equal(f.lessons.get(id)?.status, 'draft');
  assert.ok(!f.calls.some(call => call.path.endsWith('/lessons') && call.method === 'DELETE'));
});

test('New lesson actions enforce JWT, active status and Admin before any privileged client use', async () => {
  const f = await setup();
  for (const action of ['archive', 'restore', 'publish']) {
    const path = `/api/v1/admin/lessons/${f.draftId}/${action}`;
    await request(f.app).post(path).expect(401);
    await request(f.app).post(path).set('Authorization', 'Bearer invalid').expect(401);
    await request(f.app).post(path).auth(user, { type: 'bearer' }).expect(403);
    await request(f.app).post(path).auth(blocked, { type: 'bearer' }).expect(403);
  }
  assert.ok(!f.calls.some(call => call.actor === 'service'));
});

test('Lesson validation rejects mass assignment, invalid IDs/status and nonempty action input', async () => {
  const f = await setup();
  const path = `/api/v1/admin/lessons/${f.draftId}`;
  for (const body of [{}, { status: 'published' }, { status: 'deleted' }, { role: 'admin' }, { created_at: 'now' }, { title: ' ' }])
    await request(f.app).patch(path).auth(admin, { type: 'bearer' }).send(body).expect(422);
  await request(f.app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' }).send({ ...input, status: 'published' }).expect(422);
  for (const action of ['archive', 'restore']) {
    const response = await request(f.app).post(`${path}/${action}`).auth(admin, { type: 'bearer' }).send({ status: 'published' }).expect(422);
    assert.equal(response.body.requestId, response.headers['x-request-id']);
    assert.ok(response.body.requestId);
    await request(f.app).post(`/api/v1/admin/lessons/not-a-uuid/${action}`).auth(admin, { type: 'bearer' }).expect(422);
    await request(f.app).post(`${path}/${action}?role=admin`).auth(admin, { type: 'bearer' }).expect(422);
    await request(f.app).post(`/api/v1/admin/lessons/99999999-9999-4999-8999-999999999999/${action}`).auth(admin, { type: 'bearer' }).expect(404);
  }
});

test('Archive and restore honor existing read/write gates without sending a mutation', async () => {
  for (const env of [{ STAGE3_READ_ENABLED: 'false', STAGE3_WRITE_ENABLED: 'false' }, { STAGE3_WRITE_ENABLED: 'false' }]) {
    const f = await setup(env);
    for (const action of ['archive', 'restore']) {
      const response = await request(f.app).post(`/api/v1/admin/lessons/${f.draftId}/${action}`).auth(admin, { type: 'bearer' }).expect(503);
      assert.equal(response.body.error.code, env.STAGE3_READ_ENABLED === 'false' ? 'STAGE3_DISABLED' : 'STAGE3_WRITES_DISABLED');
    }
    assert.ok(!f.calls.some(call => call.actor === 'service'));
  }
});

test('Archive, restore and legacy status PATCH reject concurrent status changes', async () => {
  for (const action of ['archive', 'restore', 'patch']) {
    const f = await createMockSupabase();
    f.lessons.get(f.draftId)!.status = action === 'restore' ? 'archived' : 'draft';
    const clients = new SupabaseClientFactory(f.config, async (url, init) => {
      if (init?.method === 'PATCH') f.lessons.get(f.draftId)!.status = 'published';
      return f.transport(url, init);
    });
    const app = createApp(f.config, { clients });
    const path = `/api/v1/admin/lessons/${f.draftId}`;
    const response = action === 'patch'
      ? await request(app).patch(path).auth(admin, { type: 'bearer' }).send({ status: 'archived' })
      : await request(app).post(`${path}/${action}`).auth(admin, { type: 'bearer' });
    assert.equal(response.status, 409);
    assert.equal(response.body.error.code, 'DATA_CONFLICT');
    assert.equal(f.lessons.get(f.draftId)?.status, 'published');
  }
});

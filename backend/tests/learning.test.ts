import { test } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import sharp from 'sharp';
import { createApp } from '../src/app.js';
import { createMockSupabase, mockToken, mockIds } from '../src/testing/mock-supabase.js';
import { imageLimit, verifyImage } from '../src/services/media.service.js';
import { randomBytes } from 'node:crypto';
import { SupabaseClientFactory } from '../src/lib/supabase.js';

const admin = mockToken('admin'),
  user = mockToken('user'),
  blocked = mockToken('blocked');
async function setup(env: NodeJS.ProcessEnv = {}) {
  const mock = await createMockSupabase(env);
  return { ...mock, app: createApp(mock.config, { clients: mock.clients }) };
}
const lesson = {
  title: 'New guitar lesson',
  topic: 'Chords',
  level: 'basic',
  duration_minutes: 15,
  order_index: 3,
  content_markdown: 'Practice C and G slowly.',
  description: 'Chord changes',
  cover_media_id: null,
};

test('Stage 3 default gates and production access are fail-closed', async () => {
  const closed = await setup({ STAGE3_READ_ENABLED: 'false', STAGE3_WRITE_ENABLED: 'false' });
  await request(closed.app).get('/api/v1/lessons').auth(user, { type: 'bearer' }).expect(503);
  const production = await setup({
    NODE_ENV: 'production',
    ACCESS_SOURCE: 'disabled',
    STAGE3_READ_ENABLED: 'false',
    STAGE3_WRITE_ENABLED: 'false',
  });
  const response = await request(production.app)
    .get('/api/v1/me/profile')
    .auth(user, { type: 'bearer' })
    .expect(503);
  assert.equal(response.body.error.code, 'ACCESS_SOURCE_UNAVAILABLE');
  await request(production.app).get('/health').expect(200);
});

test('real AccessService resolves only server row; missing source/row never grants access', async () => {
  const f = await setup();
  const me = await request(f.app).get('/api/v1/auth/me').auth(user, { type: 'bearer' }).expect(200);
  assert.equal(me.body.data.role, 'user'); // Mock Auth metadata deliberately says admin.
  f.failures.missingAccess = true;
  const missing = await request(f.app)
    .get('/api/v1/lessons')
    .auth(admin, { type: 'bearer' })
    .expect(503);
  assert.equal(missing.body.error.code, 'ACCESS_SOURCE_UNAVAILABLE');
  assert.ok(!JSON.stringify(missing.body).includes('PRIVATE'));
  f.failures.missingAccess = false;
  f.access.delete(mockIds.user);
  await request(f.app).get('/api/v1/lessons').auth(user, { type: 'bearer' }).expect(403);
});

test('missing/invalid JWT and blocked users cannot reach business or Admin endpoints', async () => {
  const f = await setup();
  for (const path of [
    '/api/v1/lessons',
    '/api/v1/admin/lessons',
    '/api/v1/admin/users',
    '/api/v1/admin/exercises',
    '/api/v1/me/progress',
    '/api/v1/exercises',
    '/api/v1/media/' + f.mediaId + '/content',
  ]) {
    await request(f.app).get(path).expect(401);
    await request(f.app)
      .get(path)
      .set('Authorization', 'Bearer e30.e30.expired_or_invalid')
      .expect(401);
    await request(f.app).get(path).auth(blocked, { type: 'bearer' }).expect(403);
  }
  await request(f.app).get('/api/v1/me/profile').auth(blocked, { type: 'bearer' }).expect(403);
  await request(f.app)
    .patch('/api/v1/me/reminders')
    .auth(blocked, { type: 'bearer' })
    .send({ is_enabled: false })
    .expect(403);
  assert.ok(!f.calls.some((call) => call.actor === 'service'));
});

test('User list/detail are published-only even for Admin on public route; paging/search are validated', async () => {
  const f = await setup();
  for (const token of [user, admin]) {
    const result = await request(f.app)
      .get('/api/v1/lessons?page_size=1')
      .auth(token, { type: 'bearer' })
      .expect(200);
    assert.equal(result.body.data.length, 1);
    assert.equal(result.body.data[0].status, 'published');
    await request(f.app)
      .get(`/api/v1/lessons/${f.draftId}`)
      .auth(token, { type: 'bearer' })
      .expect(404);
  }
  await request(f.app)
    .get('/api/v1/lessons?status=draft')
    .auth(user, { type: 'bearer' })
    .expect(422);
  await request(f.app)
    .get('/api/v1/lessons?page_size=1000')
    .auth(user, { type: 'bearer' })
    .expect(422);
  const found = await request(f.app)
    .get('/api/v1/lessons?q=Hợp')
    .auth(user, { type: 'bearer' })
    .expect(200);
  assert.equal(found.body.meta.total, 1);
});

test('User cannot read/mutate any Admin route or upload', async () => {
  const f = await setup();
  await request(f.app).get('/api/v1/admin/lessons').auth(user, { type: 'bearer' }).expect(403);
  await request(f.app)
    .post('/api/v1/admin/lessons')
    .auth(user, { type: 'bearer' })
    .send(lesson)
    .expect(403);
  await request(f.app)
    .patch(`/api/v1/admin/lessons/${f.lessonId}`)
    .auth(user, { type: 'bearer' })
    .send({ title: 'Bad' })
    .expect(403);
  await request(f.app)
    .post('/api/v1/admin/media')
    .auth(user, { type: 'bearer' })
    .attach('file', f.png, { filename: 'a.png', contentType: 'image/png' })
    .expect(403);
  assert.ok(!f.calls.some((call) => call.actor === 'service'));
});

test('Admin create/edit/publish/archive preserves original columns and never hard deletes', async () => {
  const f = await setup();
  const created = await request(f.app)
    .post('/api/v1/admin/lessons')
    .auth(admin, { type: 'bearer' })
    .send(lesson)
    .expect(201);
  const id = created.body.data.id;
  assert.equal(created.body.data.status, 'draft');
  await request(f.app).get(`/api/v1/lessons/${id}`).auth(user, { type: 'bearer' }).expect(404);
  await request(f.app)
    .patch(`/api/v1/admin/lessons/${id}`)
    .auth(admin, { type: 'bearer' })
    .send({ title: 'Edited title' })
    .expect(200);
  await request(f.app)
    .post(`/api/v1/admin/lessons/${id}/publish`)
    .auth(admin, { type: 'bearer' })
    .expect(200);
  const visible = await request(f.app)
    .get(`/api/v1/lessons/${id}`)
    .auth(user, { type: 'bearer' })
    .expect(200);
  assert.equal(visible.body.data.title, 'Edited title');
  await request(f.app)
    .delete(`/api/v1/admin/lessons/${id}`)
    .auth(admin, { type: 'bearer' })
    .expect(200);
  assert.equal(f.lessons.get(id)?.status, 'archived');
  assert.ok(f.lessons.has(id));
  await request(f.app)
    .post(`/api/v1/admin/lessons/${id}/publish`)
    .auth(admin, { type: 'bearer' })
    .expect(409);
  assert.ok(!f.calls.some((call) => call.method === 'DELETE' && call.path.endsWith('/lessons')));
});

test('write gate blocks mutations/uploads before any Storage write; shape drift blocks create', async () => {
  const f = await setup({ STAGE3_WRITE_ENABLED: 'false' });
  const result = await request(f.app)
    .post('/api/v1/admin/lessons')
    .auth(admin, { type: 'bearer' })
    .send(lesson)
    .expect(503);
  assert.equal(result.body.error.code, 'STAGE3_WRITES_DISABLED');
  await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', f.png, 'a.png')
    .expect(503);
  assert.ok(!f.calls.some((call) => call.actor === 'service'));
  const drift = await setup();
  drift.failures.missingSchema = true;
  const response = await request(drift.app)
    .post('/api/v1/admin/lessons')
    .auth(admin, { type: 'bearer' })
    .send(lesson)
    .expect(503);
  assert.equal(response.body.error.code, 'STAGE3_SCHEMA_UNAVAILABLE');
  assert.ok(!drift.calls.some((call) => call.method === 'POST' && call.path.endsWith('/lessons')));
});

test('lesson input allowlist prevents status/role/timestamp tampering and accepts long instructions', async () => {
  const f = await setup();
  for (const input of [
    { title: '' },
    { role: 'admin' },
    { created_at: 'now' },
    { id: f.lessonId },
    { status: 'published' },
    { thumbnail_url: 'https://example.test' },
  ]) {
    await request(f.app)
      .patch(`/api/v1/admin/lessons/${f.draftId}`)
      .auth(admin, { type: 'bearer' })
      .send(input)
      .expect(422);
  }
  await request(f.app)
    .post('/api/v1/admin/lessons')
    .auth(admin, { type: 'bearer' })
    .send({ ...lesson, content_markdown: 'x'.repeat(20000) })
    .expect(201);
});

test('valid JPEG/PNG/WebP decode; forged MIME, SVG, corrupt/empty/oversize images fail', async () => {
  for (const format of ['jpeg', 'png', 'webp'] as const) {
    const bytes = await sharp({
      create: { width: 10, height: 10, channels: 3, background: '#fff' },
    })
      .toFormat(format)
      .toBuffer();
    const result = await verifyImage(bytes, `image/${format}`);
    assert.equal(result.mime, `image/${format}`);
  }
  for (const bytes of [
    Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"></svg>'),
    Buffer.from('not an image'),
    Buffer.alloc(0),
  ]) {
    await assert.rejects(verifyImage(bytes, 'image/png'), { code: 'INVALID_IMAGE' });
  }
  const f = await setup();
  await assert.rejects(verifyImage(f.png, 'image/jpeg'), { code: 'INVALID_IMAGE' });
  await assert.rejects(verifyImage(f.png.subarray(0, 50), 'image/png'), { code: 'INVALID_IMAGE' });
  await assert.rejects(verifyImage(Buffer.alloc(imageLimit + 1), 'image/png'), {
    code: 'IMAGE_TOO_LARGE',
  });
});

test('Admin upload generates private path; user cannot read draft/unattached image', async () => {
  const f = await setup();
  const uploaded = await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', f.png, { filename: '../../unsafe-name.png', contentType: 'image/png' })
    .expect(201);
  const image = uploaded.body.data;
  assert.match(image.object_path, /^lessons\/[0-9a-f-]+\.png$/);
  assert.equal(image.public_url, undefined);
  await request(f.app)
    .get(`/api/v1/media/${image.id}/content`)
    .auth(user, { type: 'bearer' })
    .expect(404);
  await request(f.app)
    .get(`/api/v1/media/${image.id}/content`)
    .auth(admin, { type: 'bearer' })
    .expect(200)
    .expect('Content-Type', /image\/png/);
  await request(f.app)
    .get(`/api/v1/media/${f.draftMediaId}/content`)
    .auth(user, { type: 'bearer' })
    .expect(404);
  await request(f.app)
    .get(`/api/v1/media/${f.mediaId}/content`)
    .auth(user, { type: 'bearer' })
    .expect(200);
});

test('Valid PNG above 5 MiB uploads and downloads under the new 10 MiB limit', async () => {
  const bytes = await sharp(randomBytes(1600 * 1200 * 3), { raw: { width: 1600, height: 1200, channels: 3 } }).png().toBuffer();
  assert.ok(bytes.length > 5 * 1024 * 1024 && bytes.length < imageLimit);
  const f = await setup();
  const uploaded = await request(f.app).post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' }).attach('file', bytes, { filename: 'large-valid.png', contentType: 'image/png' }).expect(201);
  assert.ok(uploaded.body.data.size_bytes > 5 * 1024 * 1024);
  await request(f.app).get(`/api/v1/media/${uploaded.body.data.id}/content`)
    .auth(admin, { type: 'bearer' }).expect(200).expect('Content-Type', /image\/png/);
});

test('Missing bucket reports provisioning error before any Storage upload or metadata write', async () => {
  const f = await createMockSupabase();
  const clients = new SupabaseClientFactory(f.config, async (input, init) => {
    if (new URL(String(input)).pathname === '/storage/v1/bucket/lesson-images')
      return new Response(JSON.stringify({ statusCode: '404', error: 'Not Found', message: 'Bucket not found' }), { status: 404, headers: { 'content-type': 'application/json' } });
    return f.transport(input, init);
  });
  const response = await request(createApp(f.config, { clients })).post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' }).attach('file', f.png, { filename: 'a.png', contentType: 'image/png' }).expect(503);
  assert.equal(response.body.error.code, 'MEDIA_BUCKET_NOT_FOUND');
  assert.ok(!f.calls.some(call => call.method === 'POST' && (call.path.includes('/storage/') || call.path.endsWith('/media_assets'))));
});

test('multipart upload rejects invalid bytes, size and extra fields before Storage upload', async () => {
  const f = await setup();
  await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', Buffer.from('fake'), { filename: 'fake.png', contentType: 'image/png' })
    .expect(422);
  await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', Buffer.alloc(imageLimit + 1), { filename: 'large.png', contentType: 'image/png' })
    .expect(413);
  await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .field('bucket_id', 'public')
    .attach('file', f.png, { filename: 'a.png', contentType: 'image/png' })
    .expect(422);
  assert.ok(!f.calls.some((call) => call.method === 'POST' && call.path.includes('/storage/')));
});

test('JPEG/PNG/WebP cover lifecycle persists metadata and enforces published-only User image reads (mock)', async () => {
  for (const format of ['jpeg', 'png', 'webp'] as const) {
    const f = await setup();
    const bytes = await sharp({ create: { width: 40, height: 30, channels: 3, background: '#215b46' } }).toFormat(format).toBuffer();
    const uploaded = await request(f.app).post('/api/v1/admin/media').auth(admin, { type: 'bearer' })
      .attach('file', bytes, { filename: `cover.${format}`, contentType: `image/${format}` }).expect(201);
    const image = uploaded.body.data;
    assert.equal(f.media.get(image.id)?.bucket_id, 'lesson-images');
    assert.ok(f.objects.has(image.object_path));
    const created = await request(f.app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' })
      .send({ ...lesson, cover_media_id: image.id }).expect(201);
    const id = created.body.data.id;
    await request(f.app).get(`/api/v1/media/${image.id}/content`).auth(user, { type: 'bearer' }).expect(404);
    const reload = await request(f.app).get(`/api/v1/admin/lessons/${id}`).auth(admin, { type: 'bearer' }).expect(200);
    assert.equal(reload.body.data.cover_media_id, image.id);
    await request(f.app).get(`/api/v1/media/${image.id}/content`).auth(admin, { type: 'bearer' }).expect(200);
    await request(f.app).post(`/api/v1/admin/lessons/${id}/publish`).auth(admin, { type: 'bearer' }).expect(200);
    const published = await request(f.app).get(`/api/v1/lessons/${id}`).auth(user, { type: 'bearer' }).expect(200);
    assert.equal(published.body.data.cover_media_id, image.id);
    await request(f.app).get(`/api/v1/media/${image.id}/content`).auth(user, { type: 'bearer' }).expect(200).expect('Content-Type', new RegExp(`image/${format}`));
    await request(f.app).post(`/api/v1/admin/lessons/${id}/archive`).auth(admin, { type: 'bearer' }).expect(200);
    await request(f.app).get(`/api/v1/media/${image.id}/content`).auth(user, { type: 'bearer' }).expect(404);
    await request(f.app).get(`/api/v1/media/${image.id}/content`).auth(admin, { type: 'bearer' }).expect(200);
  }
});

test('Media HTTP distinguishes unsupported type, missing object and Storage permission errors', async () => {
  const f = await setup();
  await request(f.app).post('/api/v1/admin/media').auth(admin, { type: 'bearer' })
    .attach('file', Buffer.from('<svg/>'), { filename: 'fake.svg', contentType: 'image/svg+xml' }).expect(415);
  await request(f.app).get('/api/v1/media/99999999-9999-4999-8999-999999999999/content').auth(admin, { type: 'bearer' }).expect(404);
  for (const status of [403, 404, 413, 415]) {
    const clients = new SupabaseClientFactory(f.config, async (input, init) => {
      if (new URL(String(input)).pathname.startsWith('/storage/v1/object/'))
        return new Response(JSON.stringify({ statusCode: String(status), message: 'PRIVATE upstream detail' }), { status, headers: { 'content-type': 'application/json' } });
      return f.transport(input, init);
    });
    const app = createApp(f.config, { clients });
    const response = await request(app).get(`/api/v1/media/${f.mediaId}/content`).auth(admin, { type: 'bearer' }).expect(status);
    assert.equal(response.body.error.code, ({ 403: 'MEDIA_ACCESS_DENIED', 404: 'MEDIA_NOT_FOUND', 413: 'IMAGE_TOO_LARGE', 415: 'UNSUPPORTED_IMAGE_TYPE' } as Record<number,string>)[status]);
    assert.ok(!JSON.stringify(response.body).includes('PRIVATE'));
    assert.ok(response.body.requestId);
  }
});

test('in-use media removal fails before Storage; unused removal deletes metadata first', async () => {
  const f = await setup();
  await request(f.app)
    .delete(`/api/v1/admin/media/${f.mediaId}`)
    .auth(admin, { type: 'bearer' })
    .expect(409);
  assert.ok(f.objects.has(String(f.media.get(f.mediaId)?.object_path)));
  assert.ok(!f.calls.some((call) => call.method === 'DELETE' && call.path.includes('/storage/')));
  f.lessons.get(f.lessonId)!.cover_media_id = null;
  await request(f.app)
    .delete(`/api/v1/admin/media/${f.mediaId}`)
    .auth(admin, { type: 'bearer' })
    .expect(204);
  const deletions = f.calls.filter((call) => call.method === 'DELETE');
  assert.ok(deletions.at(-2)?.path.endsWith('/media_assets'));
  assert.ok(deletions.at(-1)?.path.includes('/storage/'));
});

test('metadata failure compensates only known failures; uncertain commit leaves object private', async () => {
  const f = await setup();
  f.failures.metadataInsert = '23514';
  const before = f.objects.size;
  const definite = await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', f.png, { filename: 'a.png', contentType: 'image/png' })
    .expect(503);
  assert.equal(definite.body.error.code, 'MEDIA_METADATA_FAILED');
  assert.equal(f.objects.size, before);
  f.failures.metadataInsert = '08006';
  const uncertain = await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', f.png, { filename: 'a.png', contentType: 'image/png' })
    .expect(503);
  assert.equal(uncertain.body.error.code, 'MEDIA_RECONCILE_REQUIRED');
  assert.equal(f.objects.size, before + 1);
});

test('private bucket config and storage failures fail closed; requests keep separate user contexts', async () => {
  const f = await setup();
  f.failures.bucketPublic = true;
  await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', f.png, { filename: 'a.png', contentType: 'image/png' })
    .expect(503);
  assert.equal(f.objects.size, 2);
  await Promise.all(
    Array.from({ length: 12 }, (_, index) =>
      request(f.app)
        .get('/api/v1/auth/me')
        .auth(mockToken(index % 2 ? 'admin' : 'other'), { type: 'bearer' })
        .expect(200)
        .then((r) => {
          assert.equal(r.body.data.id, index % 2 ? mockIds.admin : mockIds.other);
          assert.equal(r.body.data.role, index % 2 ? 'admin' : 'user');
        }),
    ),
  );
});

test('lost metadata acknowledgement is reconciled without deleting committed image', async () => {
  const f = await setup();
  f.failures.metadataCommitUncertain = true;
  const result = await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', f.png, { filename: 'a.png', contentType: 'image/png' })
    .expect(201);
  assert.ok(f.media.has(result.body.data.id));
  assert.ok(f.objects.has(result.body.data.object_path));
  assert.ok(!f.calls.some((call) => call.method === 'DELETE'));
});

test('Storage upload/cleanup failures do not create a visible dangling reference', async () => {
  const f = await setup();
  f.failures.storageUpload = true;
  await request(f.app)
    .post('/api/v1/admin/media')
    .auth(admin, { type: 'bearer' })
    .attach('file', f.png, { filename: 'a.png', contentType: 'image/png' })
    .expect(503);
  assert.equal(f.media.size, 2);
  f.failures.storageUpload = false;
  f.failures.cleanup = true;
  f.lessons.get(f.lessonId)!.cover_media_id = null;
  const result = await request(f.app)
    .delete(`/api/v1/admin/media/${f.mediaId}`)
    .auth(admin, { type: 'bearer' })
    .expect(503);
  assert.equal(result.body.error.code, 'MEDIA_CLEANUP_REQUIRED');
  assert.equal(f.media.has(f.mediaId), false);
  assert.equal(f.objects.size, 2);
});

test('publication refuses a lesson changed after validation', async () => {
  const f = await createMockSupabase();
  const clients = new SupabaseClientFactory(f.config, async (input, init) => {
    if (init?.method === 'PATCH' && init.body === JSON.stringify({ status: 'published' }))
      f.lessons.get(f.draftId)!.content_markdown = 'Concurrent edit';
    return f.transport(input, init);
  });
  const app = createApp(f.config, { clients });
  await request(app)
    .post(`/api/v1/admin/lessons/${f.draftId}/publish`)
    .auth(admin, { type: 'bearer' })
    .expect(409);
  assert.equal(f.lessons.get(f.draftId)?.status, 'draft');
});

// Fake transport/local fixtures only; never connects Supabase or applies SQL.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { createMockSupabase, mockToken } from '../src/testing/mock-supabase.js';
import { SupabaseClientFactory } from '../src/lib/supabase.js';
import { parseBlocks, publicBlocks, blocksMarkdown } from '../src/lib/lesson-blocks.js';
import { createLesson, patchLesson } from '../src/modules/lessons/lesson.schemas.js';
import type { LessonContent } from '../../shared/lesson-content.js';
const doc = () => JSON.parse(readFileSync(new URL('../../test/fixtures/lesson_content.v1.json', import.meta.url), 'utf8')) as LessonContent;
const input = () => ({ title: 'Block lesson', topic: 'Chords', level: 'basic', duration_minutes: 10, order_index: 3, content: doc() });
const admin = mockToken('admin'), user = mockToken('user'), blocked = mockToken('blocked');
const setup = async () => { const f = await createMockSupabase(); return { ...f, app: createApp(f.config, { clients: f.clients }) }; };

test('Versioned content validates all five block types and removes private quiz fields', () => {
  const content = parseBlocks(doc());
  assert.deepEqual(content.blocks.map(b => b.type), ['text','image','chord','quiz','practice']);
  assert.ok(createLesson.safeParse(input()).success);
  assert.ok(patchLesson.safeParse({ content, content_markdown: '' }).success);
  assert.equal(patchLesson.safeParse({ content_markdown: '' }).success, false);
  const safe = JSON.stringify(publicBlocks(content));
  assert.ok(!safe.includes('correct_option_id') && !safe.includes('PRIVATE_EXPLANATION'));
  assert.ok(!blocksMarkdown(content).includes('PRIVATE_EXPLANATION'));
});
test('Block validation rejects duplicate IDs/order, mass assignment, invalid chord/quiz/practice and oversized UTF8', () => {
  const bad: unknown[] = [];
  const duplicate = doc(); duplicate.blocks[1]!.id = duplicate.blocks[0]!.id; bad.push(duplicate);
  const order = doc(); order.blocks.reverse(); bad.push(order);
  const chord = doc(); if (chord.blocks[2]?.type === 'chord') chord.blocks[2].data.fingers[3] = 2; bad.push(chord);
  const window = doc(); if (window.blocks[2]?.type === 'chord') window.blocks[2].data.positions[1] = 9; bad.push(window);
  const quiz = doc(); if (quiz.blocks[3]?.type === 'quiz') quiz.blocks[3].data.correct_option_id = quiz.blocks[0]!.id; bad.push(quiz);
  const choices = doc(); if (choices.blocks[3]?.type === 'quiz') choices.blocks[3].data.options[1]!.text = choices.blocks[3].data.options[0]!.text; bad.push(choices);
  const practice = doc(); if (practice.blocks[4]?.type === 'practice') practice.blocks[4].data.chords = ['C', 'C']; bad.push(practice);
  const bytes = doc(); if (bytes.blocks[0]?.type === 'text') bytes.blocks[0].data.text = 'đ'.repeat(40000); bad.push(bytes);
  bad.push({ ...doc(), role: 'admin' }, { ...doc(), version: 2 }, { version: 1, blocks: [] });
  for (const value of bad) assert.throws(() => parseBlocks(value), { code: 'LESSON_CONTENT_INVALID' });
});
test('Admin creates, reorders, updates and publishes blocks; User gets safe DTO and block images only when published', async () => {
  const f = await setup();
  f.lessons.get(f.draftId)!.cover_media_id = null; // image is referenced ONLY by the new image block.
  const created = await request(f.app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' }).send(input()).expect(201);
  const id = created.body.data.id;
  const path = `/api/v1/admin/lessons/${id}`;
  assert.equal(created.body.data.status, 'draft');
  const detail = await request(f.app).get(path).auth(admin, { type: 'bearer' }).expect(200);
  assert.deepEqual(detail.body.data.content, doc());
  await request(f.app).get(`/api/v1/lessons/${id}`).auth(user, { type: 'bearer' }).expect(404);
  await request(f.app).get(`/api/v1/media/${f.draftMediaId}/content`).auth(user, { type: 'bearer' }).expect(404);
  const content = doc(); [content.blocks[0], content.blocks[1]] = [content.blocks[1]!, content.blocks[0]!];
  content.blocks.forEach((b, i) => { b.order = i; });
  await request(f.app).patch(path).auth(admin, { type: 'bearer' }).send({ content, content_markdown: '' }).expect(200);
  await request(f.app).patch(path).auth(admin, { type: 'bearer' }).send({ content_markdown: 'Old editor overwrite' }).expect(409);
  await request(f.app).post(`${path}/publish`).auth(admin, { type: 'bearer' }).expect(200);
  const published = await request(f.app).get(`/api/v1/lessons/${id}`).auth(user, { type: 'bearer' }).expect(200);
  assert.deepEqual(published.body.data.content, publicBlocks(content));
  assert.ok(!JSON.stringify(published.body).includes('PRIVATE_EXPLANATION') && !JSON.stringify(published.body).includes('correct_option_id'));
  assert.equal(published.body.data.cover_media_id, null);
  await request(f.app).get(`/api/v1/media/${f.draftMediaId}/content`).auth(user, { type: 'bearer' }).expect(200);
  await request(f.app).delete(`/api/v1/admin/media/${f.draftMediaId}`).auth(admin, { type: 'bearer' }).expect(409);
  await request(f.app).post(`${path}/archive`).auth(admin, { type: 'bearer' }).expect(200);
  await request(f.app).get(`/api/v1/media/${f.draftMediaId}/content`).auth(user, { type: 'bearer' }).expect(404);
  assert.deepEqual((await request(f.app).get(path).auth(admin, { type: 'bearer' }).expect(200)).body.data.content, content);
});
test('User/blocked cannot write content; invalid blocks or missing media cannot create/publish', async () => {
  const f = await setup();
  for (const token of [user, blocked]) await request(f.app).post('/api/v1/admin/lessons').auth(token, { type: 'bearer' }).send(input()).expect(403);
  const invalid = doc(); invalid.blocks[0]!.order = 10;
  await request(f.app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' }).send({ ...input(), content: invalid }).expect(422);
  const missing = doc(); if (missing.blocks[1]?.type === 'image') missing.blocks[1].data.media_id = '99999999-9999-4999-8999-999999999999';
  await request(f.app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' }).send({ ...input(), content: missing }).expect(404);
  f.lessons.get(f.draftId)!.content = invalid;
  await request(f.app).post(`/api/v1/admin/lessons/${f.draftId}/publish`).auth(admin, { type: 'bearer' }).expect(422);
  assert.equal(f.lessons.get(f.draftId)!.status, 'draft');
});
test('Pending content migration blocks new document writes but leaves legacy create/read/edit/publish intact', async () => {
  const f = await createMockSupabase();
  const clients = new SupabaseClientFactory(f.config, async (input, init) => {
    const url = new URL(String(input));
    if (url.searchParams.get('select') === 'id,content') return new Response(JSON.stringify({ code: '42703' }), { status: 400, headers: { 'Content-Type': 'application/json' } });
    return f.transport(input, init);
  });
  const app = createApp(f.config, { clients });
  const response = await request(app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' }).send(input()).expect(503);
  assert.equal(response.body.error.code, 'LESSON_CONTENT_SCHEMA_UNAVAILABLE');
  assert.equal(f.lessons.size, 2);
  const { content: _unused, ...base } = input();
  const created = await request(app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' }).send({ ...base, content_markdown: 'Legacy instructions preserved.' }).expect(201);
  const path = `/api/v1/admin/lessons/${created.body.data.id}`;
  await request(app).get(path).auth(admin, { type: 'bearer' }).expect(200);
  await request(app).patch(path).auth(admin, { type: 'bearer' }).send({ content_markdown: 'Edited legacy instructions.' }).expect(200);
  await request(app).post(`${path}/publish`).auth(admin, { type: 'bearer' }).expect(200);
});

test('Malformed image UUIDs are rejected before any lesson or Storage mutation', async () => {
  const f = await setup();
  for (const mediaId of ['', 'not-a-uuid', '88888888-8888-4888-8888-888888888888/extra']) {
    const content = doc();
    if (content.blocks[1]?.type === 'image') content.blocks[1].data.media_id = mediaId;
    assert.throws(() => parseBlocks(content), { code: 'LESSON_CONTENT_INVALID' });
    await request(f.app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' })
      .send({ ...input(), content }).expect(422);
    await request(f.app).patch(`/api/v1/admin/lessons/${f.draftId}`).auth(admin, { type: 'bearer' })
      .send({ content }).expect(422);
  }
  assert.equal(f.lessons.size, 2);
  assert.ok(!f.calls.some(call => ['POST','PATCH','DELETE','PUT'].includes(call.method) &&
    (call.path.includes('/lessons') || call.path.includes('/storage/'))));
});
test('Publication detects concurrent answer changes even when public Markdown is unchanged', async () => {
  const f = await createMockSupabase();
  const content = doc();
  f.lessons.get(f.draftId)!.content = content;
  f.lessons.get(f.draftId)!.content_markdown = blocksMarkdown(content);
  const clients = new SupabaseClientFactory(f.config, async (input, init) => {
    if (init?.method === 'PATCH' && init.body === JSON.stringify({ status: 'published' })) {
      const replacement = doc(); if (replacement.blocks[3]?.type === 'quiz') replacement.blocks[3].data.correct_option_id = replacement.blocks[3].data.options[1]!.id;
      f.lessons.get(f.draftId)!.content = replacement;
    }
    return f.transport(input, init);
  });
  await request(createApp(f.config, { clients })).post(`/api/v1/admin/lessons/${f.draftId}/publish`).auth(admin, { type: 'bearer' }).expect(409);
});

test('Legacy User reads still work without a configured privileged key', async () => {
  const f = await createMockSupabase({ SUPABASE_ADMIN_KEY: '', STAGE3_WRITE_ENABLED: 'false' });
  const response = await request(createApp(f.config, { clients: f.clients })).get(`/api/v1/lessons/${f.lessonId}`)
    .auth(user, { type: 'bearer' }).expect(200);
  assert.equal(response.body.data.id, f.lessonId);
  assert.equal(response.body.data.content, undefined);
  assert.ok(!f.calls.some(call => call.actor === 'service'));
});

test('A partial content schema cannot accept blocks or leave a partially created lesson', async () => {
  const f = await createMockSupabase();
  const clients = new SupabaseClientFactory(f.config, async (input, init) => {
    if (new URL(String(input)).pathname.endsWith('/lesson_content_media'))
      return new Response(JSON.stringify({ code: 'PGRST205' }), { status: 404, headers: { 'Content-Type': 'application/json' } });
    return f.transport(input, init);
  });
  const app = createApp(f.config, { clients });
  const response = await request(app).post('/api/v1/admin/lessons').auth(admin, { type: 'bearer' }).send(input()).expect(503);
  assert.equal(response.body.error.code, 'LESSON_CONTENT_SCHEMA_UNAVAILABLE');
  assert.equal(f.lessons.size, 2);
  await request(app).get(`/api/v1/lessons/${f.lessonId}`).auth(user, { type: 'bearer' }).expect(200);
});

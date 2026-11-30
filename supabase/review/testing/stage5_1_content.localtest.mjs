// PG17 in-memory unit fixture only. No .env, connection URL, or Supabase client.
// Tests the proposal's DDL payload independently; never opens its approval gate.
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require = createRequire(join(tmpdir(), 'guitar-stage3-pg17', 'package.json'));
const { PGlite } = require('@electric-sql/pglite');
const proposal = await readFile(new URL('../stage5_1_lesson_content.proposed.sql', import.meta.url), 'utf8');
assert.match(proposal, /review_approved boolean := false;/);
assert.match(proposal, /ROLLBACK;\s*$/);
const payload = proposal.slice(proposal.indexOf('-- Private authoring document:')).replace(/ROLLBACK;\s*$/, '');
const content = JSON.parse(await readFile(new URL('../../../test/fixtures/lesson_content.v1.json', import.meta.url), 'utf8'));
const lessonId = '55555555-5555-4555-8555-555555555555';
const mediaId = content.blocks[1].data.media_id;
const admin = '00000000-0000-4000-8000-000000000001', user = '00000000-0000-4000-8000-000000000002', blocked = '00000000-0000-4000-8000-000000000003';
const db = new PGlite();
let checks = 0;
function pass(name) { checks++; console.log('PASS', name); }
async function asUser(uid, fn) {
  await db.exec(`SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','${uid}',false);`);
  try { return await fn(); } finally { await db.exec('RESET ROLE'); }
}
async function denies(sql, code, role = 'authenticated', params = []) {
  await db.exec('SAVEPOINT denied_operation');
  await db.exec(`SET ROLE ${role}`);
  try { await assert.rejects(db.query(sql, params), error => error.code === code); }
  finally { await db.exec('ROLLBACK TO SAVEPOINT denied_operation; RESET ROLE; RELEASE SAVEPOINT denied_operation'); }
}
try {
  assert.equal(Math.floor(Number((await db.query('SHOW server_version_num')).rows[0].server_version_num) / 10000), 17);
  await db.exec(`
    CREATE ROLE authenticated; CREATE ROLE anon; CREATE ROLE service_role BYPASSRLS;
    CREATE SCHEMA auth; CREATE SCHEMA storage;
    GRANT USAGE ON SCHEMA auth, storage, public TO authenticated, anon, service_role;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    CREATE TABLE user_access(user_id uuid PRIMARY KEY, role text, status text);
    CREATE TABLE media_assets(id uuid PRIMARY KEY, bucket_id text, object_path text);
    CREATE TABLE lessons(id uuid PRIMARY KEY, title text, status text, content_markdown text, cover_media_id uuid REFERENCES media_assets(id));
    CREATE TABLE storage.objects(bucket_id text, name text);
    INSERT INTO user_access VALUES ('${admin}','admin','active'),('${user}','user','active'),('${blocked}','admin','blocked');
    INSERT INTO media_assets VALUES ('${mediaId}','lesson-images','block.png');
    INSERT INTO storage.objects VALUES ('lesson-images','block.png'),('lesson-images','orphan.png');
    INSERT INTO lessons VALUES ('${lessonId}','Legacy lesson','draft','Old raw instructions',null);
    GRANT SELECT(user_id,role,status) ON user_access TO authenticated;
    GRANT SELECT(id,title,status,content_markdown,cover_media_id) ON lessons TO authenticated, service_role;
    GRANT UPDATE(status) ON lessons TO service_role;
    GRANT SELECT(id,bucket_id,object_path) ON media_assets TO authenticated, service_role;
    GRANT SELECT ON storage.objects TO authenticated, anon;
    ALTER TABLE user_access ENABLE ROW LEVEL SECURITY;
    ALTER TABLE lessons ENABLE ROW LEVEL SECURITY;
    ALTER TABLE media_assets ENABLE ROW LEVEL SECURITY;
    ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
    CREATE POLICY own_access ON user_access FOR SELECT TO authenticated USING (user_id=auth.uid());
    CREATE POLICY lesson_read ON lessons FOR SELECT TO authenticated USING (EXISTS (
      SELECT 1 FROM user_access a WHERE a.user_id=auth.uid() AND a.status='active' AND (a.role='admin' OR lessons.status='published')));
    CREATE POLICY stage3_media_read_authorized ON media_assets FOR SELECT TO authenticated USING (EXISTS (
      SELECT 1 FROM user_access a WHERE a.user_id=auth.uid() AND a.status='active' AND (a.role='admin' OR EXISTS (
        SELECT 1 FROM lessons l WHERE l.cover_media_id=media_assets.id AND l.status='published'))));
    CREATE POLICY stage3_lesson_image_read ON storage.objects FOR SELECT TO authenticated USING (
      bucket_id='lesson-images' AND auth.uid() IS NOT NULL AND EXISTS (SELECT 1 FROM media_assets m
      WHERE m.bucket_id=storage.objects.bucket_id AND m.object_path=storage.objects.name));
    ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO PUBLIC, anon, authenticated, service_role;
  `);
  await assert.rejects(db.exec(proposal), e => e.message.includes('awaits explicit migration approval'));
  await db.exec('ROLLBACK'); pass('unchanged approval gate prevents deployment');
  await db.exec(`BEGIN; ${payload}`); pass('PG17 DDL, PLpgSQL trigger and postconditions execute in isolated fixture');
  assert.equal((await db.query('SELECT content FROM lessons')).rows[0].content, null);
  assert.equal((await db.query('SELECT content_markdown FROM lessons')).rows[0].content_markdown, 'Old raw instructions'); pass('legacy data unchanged, nullable content and no backfill');
  const newLessonId = '44444444-4444-4444-8444-444444444444';
  await db.query("INSERT INTO lessons(id,title,status,content_markdown,content) VALUES ($1,'New draft','draft','Instructions',null)", [newLessonId]);
  assert.equal((await db.query('SELECT count(*)::int AS n FROM lesson_content_media')).rows[0].n, 0);
  await db.query('DELETE FROM lessons WHERE id=$1', [newLessonId]);
  await db.query("INSERT INTO lessons(id,title,status,content_markdown,content) VALUES ($1,'New draft','draft','Instructions',$2::jsonb)", [newLessonId,JSON.stringify(content)]);
  assert.equal((await db.query('SELECT count(*)::int AS n FROM lesson_content_media WHERE lesson_id=$1', [newLessonId])).rows[0].n, 1);
  await db.query('DELETE FROM lessons WHERE id=$1', [newLessonId]);
  assert.equal((await db.query('SELECT count(*)::int AS n FROM lesson_content_media')).rows[0].n, 0);
  pass('INSERT with NULL creates no refs; INSERT with image synchronizes refs and lesson deletion cascades only refs');
  await db.exec('SET ROLE service_role');
  await db.query('UPDATE lessons SET content=$1::jsonb WHERE id=$2', [JSON.stringify(content), lessonId]);
  await db.exec('RESET ROLE');
  assert.equal((await db.query('SELECT count(*)::int AS n FROM lesson_content_media')).rows[0].n, 1); pass('column-only service UPDATE atomically synchronizes media references');
  await denies('SELECT content FROM lessons', '42501');
  await denies('UPDATE lessons SET content=null', '42501');
  await denies('DELETE FROM lesson_content_media', '42501');
  await denies('DELETE FROM lesson_content_media', '42501', 'service_role'); pass('clients cannot read quiz keys or edit content/references; service cannot edit references directly');
  const visible = async uid => asUser(uid, async () => (await db.query('SELECT name FROM storage.objects ORDER BY name')).rows.map(r => r.name));
  const metadata = async uid => asUser(uid, async () => ({
    media: (await db.query('SELECT id FROM media_assets ORDER BY id')).rows,
    refs: (await db.query('SELECT lesson_id,media_id FROM lesson_content_media')).rows,
  }));
  assert.deepEqual(await visible(admin), ['block.png']);
  assert.deepEqual(await visible(user), []);
  assert.equal((await metadata(admin)).refs.length, 1);
  assert.deepEqual(await metadata(user), { media: [], refs: [] }); pass('Admin draft access and User draft denial, no orphan access');
  await db.query("UPDATE lessons SET status='published' WHERE id=$1", [lessonId]);
  assert.deepEqual(await visible(user), ['block.png']);
  assert.deepEqual(await visible(blocked), []);
  assert.equal((await metadata(user)).refs.length, 1);
  assert.deepEqual(await metadata(blocked), { media: [], refs: [] });
  await db.exec('SET ROLE anon'); assert.equal((await db.query('SELECT name FROM storage.objects')).rows.length, 0); await db.exec('RESET ROLE'); pass('published block images allowed only to active authorized roles');
  await denies('DELETE FROM media_assets WHERE id=$1', '23503', 'postgres', [mediaId]); pass('FK prevents deleting an image used only in JSON content');
  const invalid = structuredClone(content); invalid.blocks[1].data.media_id='99999999-9999-4999-8999-999999999999';
  await denies('UPDATE lessons SET content=$1::jsonb WHERE id=$2','23503','service_role',[JSON.stringify(invalid),lessonId]);
  assert.deepEqual((await db.query('SELECT content FROM lessons')).rows[0].content, content);
  assert.equal((await db.query('SELECT count(*)::int AS n FROM lesson_content_media')).rows[0].n, 1); pass('invalid image FK rolls back both document and reference replacement');
  await denies("UPDATE lessons SET content='{}'::jsonb", '23514', 'service_role'); pass('malformed document shape rejected by database check');
  const replacementId = '77777777-7777-4777-8777-777777777777';
  await db.query("INSERT INTO media_assets VALUES ($1,'lesson-images','replacement.png')", [replacementId]);
  await db.exec("INSERT INTO storage.objects VALUES ('lesson-images','replacement.png')");
  const replaced = structuredClone(content); replaced.blocks[1].data.media_id = replacementId;
  const repeated = structuredClone(replaced.blocks[1]); repeated.id = '66666666-6666-4666-8666-666666666666'; repeated.order = replaced.blocks.length;
  replaced.blocks.push(repeated);
  await db.exec('SET ROLE service_role');
  await db.query('UPDATE lessons SET content=$1::jsonb WHERE id=$2', [JSON.stringify(replaced), lessonId]);
  await db.exec('RESET ROLE');
  assert.deepEqual((await db.query('SELECT media_id FROM lesson_content_media')).rows, [{ media_id: replacementId }]);
  assert.deepEqual(await visible(user), ['replacement.png']);
  pass('image replacement removes stale refs and repeated image blocks produce one reference');
  await db.query("UPDATE lessons SET status='archived' WHERE id=$1", [lessonId]);
  assert.deepEqual(await visible(user), []);
  assert.deepEqual(await metadata(user), { media: [], refs: [] });
  assert.deepEqual(await visible(admin), ['block.png','replacement.png']);
  await denies('DELETE FROM media_assets WHERE id=$1', '23503', 'postgres', [replacementId]);
  pass('archived image is hidden from User but remains manageable and FK-protected for active Admin');
  const noImages = structuredClone(content); noImages.blocks = noImages.blocks.filter(b => b.type !== 'image');
  noImages.blocks.forEach((b,i) => { b.order=i; });
  await db.exec('SET ROLE service_role');
  await db.query('UPDATE lessons SET content=$1::jsonb WHERE id=$2', [JSON.stringify(noImages),lessonId]);
  await db.exec('RESET ROLE');
  assert.equal((await db.query('SELECT count(*)::int AS n FROM lesson_content_media')).rows[0].n, 0);
  assert.equal((await db.query('SELECT count(*)::int AS n FROM media_assets')).rows[0].n, 2);
  pass('removing all image blocks clears refs without deleting uploaded media');
  await db.exec('SET ROLE service_role');
  await db.query('UPDATE lessons SET content=$1::jsonb WHERE id=$2', [JSON.stringify(content),lessonId]);
  await db.exec('RESET ROLE');
  await db.exec('SET ROLE service_role; UPDATE lessons SET content=null; RESET ROLE');
  assert.equal((await db.query('SELECT count(*)::int AS n FROM lesson_content_media')).rows[0].n, 0); pass('explicit clear synchronizes references without deleting media');
  await db.exec('ROLLBACK');
  assert.equal((await db.query("SELECT to_regclass('public.lesson_content_media') AS r")).rows[0].r, null);
  assert.equal((await db.query("SELECT count(*)::int AS n FROM pg_attribute WHERE attrelid='lessons'::regclass AND attname='content' AND NOT attisdropped")).rows[0].n, 0);
  assert.equal((await db.query('SELECT content_markdown,status FROM lessons')).rows[0].status, 'draft'); pass('full transaction rollback restores schema, policy and legacy row');
  console.log(`${checks}/${checks} PASS — isolated PG17 only; proposal gate false/ROLLBACK retained; no Supabase execution`);
} finally { await db.close(); }

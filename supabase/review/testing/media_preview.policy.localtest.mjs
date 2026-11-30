// Local RLS predicate test only. No .env, credentials, network, or Supabase.
// Extracts only CREATE POLICY for a disposable PG17 fixture. Does not enable
// the proposal's approval gate or run its deployment transaction/identity code.
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require = createRequire(join(tmpdir(), 'guitar-stage3-pg17', 'package.json'));
const { PGlite } = require('@electric-sql/pglite');
const proposal = await readFile(new URL('../media_preview_read_policy.development.proposed.sql', import.meta.url), 'utf8');
assert.match(proposal, /review_approved boolean := false;/);
assert.match(proposal, /ROLLBACK;\s*$/);
const policy = proposal.match(/CREATE POLICY stage3_lesson_image_read[\s\S]*?\n\);/)[0];
const core = await readFile(new URL('../stage3_core.proposed.sql', import.meta.url), 'utf8');
const metadataStart = core.indexOf('CREATE POLICY stage3_media_read_authorized');
assert.ok(metadataStart >= 0);
const metadataEnd = core.indexOf('-- Only backend privileged', metadataStart);
assert.ok(metadataEnd > metadataStart);
const metadataPolicy = core.slice(metadataStart, metadataEnd).trim();
const db = new PGlite();
try {
  const version = (await db.query('SHOW server_version_num')).rows[0].server_version_num;
  assert.equal(Math.floor(Number(version) / 10000), 17);
  await db.exec(`
    CREATE ROLE authenticated; CREATE ROLE anon;
    CREATE SCHEMA auth; CREATE SCHEMA storage;
    GRANT USAGE ON SCHEMA auth, storage, public TO authenticated, anon;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
      $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    CREATE TABLE public.user_access(user_id uuid, role text, status text);
    CREATE TABLE public.lessons(id uuid, cover_media_id uuid, status text);
    CREATE TABLE public.media_assets(id uuid, bucket_id text, object_path text, created_by uuid);
    CREATE TABLE storage.objects(bucket_id text, name text);
    INSERT INTO user_access VALUES
      ('00000000-0000-4000-8000-000000000001','admin','active'),
      ('00000000-0000-4000-8000-000000000002','user','active'),
      ('00000000-0000-4000-8000-000000000003','admin','blocked');
    INSERT INTO media_assets VALUES
      ('00000000-0000-4000-8000-000000000011','lesson-images','published.png',null),
      ('00000000-0000-4000-8000-000000000012','lesson-images','draft.png',null);
    INSERT INTO lessons VALUES
      ('00000000-0000-4000-8000-000000000021','00000000-0000-4000-8000-000000000011','published'),
      ('00000000-0000-4000-8000-000000000022','00000000-0000-4000-8000-000000000012','draft');
    INSERT INTO storage.objects VALUES ('lesson-images','published.png'),
      ('lesson-images','draft.png'),('lesson-images','orphan.png'),('other-bucket','published.png');
    GRANT SELECT(user_id,role,status) ON user_access TO authenticated;
    GRANT SELECT(id,cover_media_id,status) ON lessons TO authenticated;
    GRANT SELECT(id,bucket_id,object_path) ON media_assets TO authenticated;
    GRANT SELECT ON storage.objects TO authenticated, anon;
    ALTER TABLE user_access ENABLE ROW LEVEL SECURITY;
    ALTER TABLE lessons ENABLE ROW LEVEL SECURITY;
    ALTER TABLE media_assets ENABLE ROW LEVEL SECURITY;
    ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
    CREATE POLICY access_own ON user_access FOR SELECT TO authenticated USING (user_id=auth.uid());
    CREATE POLICY lesson_read ON lessons FOR SELECT TO authenticated USING (
      EXISTS (SELECT 1 FROM user_access a WHERE a.user_id=auth.uid() AND a.status='active'
        AND (a.role='admin' OR lessons.status='published')));
    ${metadataPolicy}
  `);
  const check = async (name, id, expected, role = 'authenticated') => {
    await db.exec(`SET ROLE ${role}; SELECT set_config('request.jwt.claim.sub','${id}',false);`);
    const rows = (await db.query('SELECT name FROM storage.objects ORDER BY name')).rows.map(row => row.name);
    await db.exec('RESET ROLE');
    assert.deepEqual(rows, expected, name); console.log(`PASS ${name}`);
  };
  const admin = '00000000-0000-4000-8000-000000000001';
  await check('missing policy reproduces empty preview access', admin, []);
  await db.exec('BEGIN');
  await db.exec(policy);
  await check('active Admin sees draft/published; no orphan or other bucket', admin, ['draft.png','published.png']);
  await check('active User sees only published cover', '00000000-0000-4000-8000-000000000002', ['published.png']);
  await check('blocked Admin denied', '00000000-0000-4000-8000-000000000003', []);
  await check('authenticated without subject denied', '', []);
  await check('anonymous denied', '', [], 'anon');
  const acl = (await db.query("SELECT has_table_privilege('authenticated','public.media_assets','SELECT') AS full_select, has_column_privilege('authenticated','public.media_assets','object_path','SELECT') AS column_select")).rows[0];
  assert.deepEqual(acl, {full_select:false,column_select:true}); console.log('PASS column grants work without table SELECT');
  await db.exec('ROLLBACK');
  await check('rollback removes read policy', admin, []);
  console.log('PASS 8 local PG17 checks; no hosted migration or real-JWT integration tested');
} finally { await db.close(); }

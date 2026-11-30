// Isolated RAM only: no env, network or hosted SQL execution.
import {createRequire} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import {validateVoicing,parseChord} from '../../../shared/music.mjs';
const {PGlite}=createRequire(join(tmpdir(),'guitar-stage3-pg17','package.json'))('@electric-sql/pglite');
const db=new PGlite();let n=0;const pass=s=>console.log(`PASS ${++n}: ${s}`);
const schema=readFileSync('supabase/review/stage7_1_chord_schema.proposed.sql','utf8'),seed=readFileSync('supabase/review/stage7_1_chord_import.proposed.sql','utf8');
const manifest=JSON.parse(readFileSync('supabase/review/data/stage7_1_chord_import.json','utf8'));
const enable=s=>s.replace('review_approved boolean := false;','review_approved boolean := true;').replace("'__CONFIRM_DEV_PROJECT_REF__'","'tegpwgotenoqisbwigqv'").replace(/ROLLBACK;\s*$/,'');
const seedBody=seed.replace(/^BEGIN;$/m,'').replace(/ROLLBACK;\s*$/,'');
const c='11111111-1111-4111-8111-111111111111',a='22222222-2222-4222-8222-222222222222',blocked='33333333-3333-4333-8333-333333333333';
const one=async sql=>(await db.query(sql)).rows[0];
async function denied(sql,code){await db.exec('SAVEPOINT denied');await assert.rejects(()=>db.exec(sql),e=>!code||e.code===code);await db.exec('ROLLBACK TO SAVEPOINT denied;RELEASE SAVEPOINT denied');}
try{
 await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role BYPASSRLS;CREATE SCHEMA auth;CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;GRANT USAGE ON SCHEMA public,auth TO authenticated,service_role;CREATE TABLE public.user_access(user_id uuid PRIMARY KEY,role text,status text);GRANT SELECT ON public.user_access TO authenticated,service_role;INSERT INTO public.user_access VALUES('${a}','user','active'),('${blocked}','user','blocked');CREATE TABLE public.chords(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),name text UNIQUE NOT NULL,level text NOT NULL,positions int[] NOT NULL,fingers int[] NOT NULL,base_fret int DEFAULT 1,audio_url text,image_url text,alternative_chords text[] DEFAULT '{}');CREATE TABLE public.songs(id uuid PRIMARY KEY,title text);INSERT INTO public.chords VALUES('${c}','C','basic',ARRAY[-1,3,2,0,1,0],ARRAY[0,3,2,0,1,0],1,NULL,NULL,'{}');`);
 assert.match(schema,/review_approved boolean := false/);assert.match(schema,/ROLLBACK;\s*$/);assert.match(seed,/review_approved boolean := false/);assert.match(seed,/ROLLBACK;\s*$/);
 await assert.rejects(()=>db.exec(schema),/gate closed/);await db.exec('ROLLBACK');pass('Both artifacts remain review-only; closed schema gate blocks DDL');
 await db.exec(enable(schema));pass('Chord-only DDL/RPC parses and applies in PG17 RAM');
 assert.equal((await one("SELECT count(*)::int n FROM information_schema.columns WHERE table_schema='public' AND table_name='songs'")).n,2);assert.equal((await one('SELECT count(*)::int n FROM public.chords')).n,1);pass('No Song changes or implicit data seed');
 await denied(seedBody);pass('Data import approval gate remains closed');
 assert.equal(manifest.identities.length,180);const keys=new Set(),ids=new Set();let voices=0;
 for(const chord of manifest.identities){assert.equal(parseChord(chord.name).key,chord.key);assert.ok(!keys.has(chord.key));keys.add(chord.key);for(const v of chord.voicings){assert.ok(!ids.has(v.id));ids.add(v.id);assert.ok(validateVoicing(chord.name,v).valid,chord.name);voices++;}}
 assert.equal(voices,188);pass('180 distinct identities / 188 templates validate pitches, fingers and barres');
 const adminVoice='44444444-4444-4444-8444-444444444444';
 await db.exec(`INSERT INTO public.chord_voicings(id,chord_id,frets,fingers,barres,base_fret,difficulty,position,is_default,notes) VALUES('${adminVoice}','${c}',ARRAY[-1,3,2,0,1,0],ARRAY[0,3,2,0,1,0],'[]',1,'basic',9,true,'Admin original')`);
 const importRam=enable(seedBody);await db.exec(importRam);assert.equal((await one('SELECT count(*)::int n FROM public.chords')).n,180);assert.equal((await one('SELECT count(*)::int n FROM public.chord_voicings')).n,188);assert.equal((await one('SELECT count(*)::int n FROM public.chord_aliases')).n,255);assert.equal((await one(`SELECT notes FROM public.chord_voicings WHERE id='${adminVoice}'`)).notes,'Admin original');pass('Import reuses Admin physical shapes without duplicate or overwrite');
 await db.exec(importRam);assert.equal((await one('SELECT count(*)::int n FROM public.chord_voicings')).n,188);pass('Second import creates no duplicate');
 const voice=adminVoice;
 await db.exec(`UPDATE public.chord_voicings SET notes='Admin edited',is_default=true WHERE id='${voice}'`);await db.exec(importRam);assert.equal((await one(`SELECT notes FROM public.chord_voicings WHERE id='${voice}'`)).notes,'Admin edited');assert.equal((await one(`SELECT count(*)::int n FROM public.chord_voicings WHERE chord_id='${c}' AND is_default`)).n,1);pass('Reimport never overwrites Admin edits or default selection');
 assert.deepEqual((await one(`SELECT positions FROM public.chords WHERE id='${c}'`)).positions,[-1,3,2,0,1,0]);pass('Original legacy diagram is preserved');
 await db.exec(`SET LOCAL ROLE authenticated;SET LOCAL request.jwt.claim.sub='${a}'`);assert.equal((await one('SELECT count(*)::int n FROM public.chord_voicings')).n,188);await denied("UPDATE public.chord_voicings SET notes='forged'",'42501');await denied(`SELECT public.stage70_save_voicing(NULL,'${c}','{}')`,'42501');pass('Active reads work; direct client mutations and RPC execute denied');
 await db.exec(`SET LOCAL request.jwt.claim.sub='${blocked}'`);assert.equal((await one('SELECT count(*)::int n FROM public.chord_voicings')).n,0);pass('Blocked user receives no normalized voicings');
 await db.exec('RESET ROLE;ROLLBACK');assert.equal((await one("SELECT to_regclass('public.chord_voicings') r")).r,null);assert.equal((await one('SELECT count(*)::int n FROM public.chords')).n,1);pass('Outer rollback removes all proposed schema/import changes and preserves baseline');
 await db.exec(readFileSync('supabase/review/stage7_1_chords.readonly.sql','utf8'));pass('Operator metadata query parses and completes read-only on baseline');
 console.log(`${n}/${n} PASS — isolated only, not hosted CRUD acceptance`);
}finally{await db.close();}

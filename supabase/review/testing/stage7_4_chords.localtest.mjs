// PG17 RAM-only; never executes the disk COMMIT release or contacts Supabase.
import {createRequire} from 'node:module';import {tmpdir} from 'node:os';import {join} from 'node:path';
import assert from 'node:assert/strict';import {artifacts74} from '../../../tool/prepare_chords_stage74.mjs';
const {PGlite}=createRequire(join(tmpdir(),'guitar-stage3-pg17','package.json'))('@electric-sql/pglite');
const a=artifacts74(),db=new PGlite();let n=0;const pass=s=>console.log(`PASS ${++n}: ${s}`);
const one=async(sql,args=[])=>(await db.query(sql,args)).rows[0];
try{
 const version=Number((await one("SELECT current_setting('server_version_num') v")).v);assert.ok(version>=170000&&version<180000);pass('PG17 RAM');
 const ram=a.release.replace(/COMMIT;\s*$/,'');
 assert.equal((a.release.match(/^BEGIN;$/gm)||[]).length,1);assert.equal((a.release.match(/^COMMIT;$/gm)||[]).length,1);pass('Execution artifact is exactly the two authorized changes (reverse byte check in generator)');
 await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role BYPASSRLS;CREATE SCHEMA auth;CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;GRANT USAGE ON SCHEMA public TO anon,authenticated,service_role;
 CREATE TABLE user_access(user_id uuid PRIMARY KEY,role text,status text);ALTER TABLE user_access ENABLE ROW LEVEL SECURITY;GRANT SELECT(user_id,role,status) ON user_access TO authenticated,service_role;CREATE POLICY own ON user_access FOR SELECT TO authenticated USING(user_id=auth.uid());
 INSERT INTO user_access VALUES('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','user','active');
 CREATE TABLE chords(id uuid PRIMARY KEY,name text UNIQUE NOT NULL,level text NOT NULL,positions int[] NOT NULL,fingers int[] NOT NULL,base_fret int DEFAULT 1,audio_url text,image_url text,alternative_chords text[] DEFAULT '{}');ALTER TABLE chords ENABLE ROW LEVEL SECURITY;GRANT ALL ON chords TO anon,authenticated,service_role;CREATE POLICY legacy_read ON chords FOR SELECT TO anon,authenticated USING(true);`);
 await db.query('INSERT INTO chords SELECT * FROM jsonb_populate_recordset(NULL::chords,$1::jsonb)',[JSON.stringify(a.baseline)]);
 await db.exec(ram);pass('Approved schema payload executes locally inside uncommitted transaction');
 const importRam=a.sql.replace(/^BEGIN;$/m,'').replace('review_approved boolean := false;','review_approved boolean := true;').replace(/ROLLBACK;\s*$/,'');
 await db.exec(importRam);
 assert.equal((await one('SELECT count(*)::int n FROM chords')).n,181);assert.equal((await one('SELECT count(*)::int n FROM chords WHERE cardinality(positions)=0 AND cardinality(fingers)=0')).n,174);assert.equal((await one('SELECT count(*)::int n FROM chord_voicings')).n,0);pass('180 canonical identities + G/B; 174 explicit empty defaults, no fabricated/unapproved voicing');
 const original=async()=>(await db.query('SELECT to_jsonb(c) row FROM chords c WHERE id=ANY($1::uuid[]) ORDER BY id',[a.baseline.map(c=>c.id)])).rows.map(r=>r.row);
 assert.deepEqual(await original(),a.baseline);pass('All seven complete rows and UUIDs preserved');
 const verifyBody=a.verify.replace(/^BEGIN READ ONLY;$/m,'').replace(/ROLLBACK;\s*$/,'');
 assert.equal((await one(verifyBody)).jsonb_build_object.stage74_import.all_pass,true);pass('Readonly hosted import verification passes the local result');
 const c=a.baseline.find(c=>c.name==='C');
 await db.query("INSERT INTO chord_voicings(id,chord_id,frets,fingers,barres,base_fret,difficulty,position,is_default,notes) VALUES('ffffffff-ffff-4fff-8fff-ffffffffffff',$1,$2,$3,'[]',1,'basic',1,false,'Admin fixture; do not replace')",[c.id,c.positions,c.fingers]);
 const before=(await db.query('SELECT * FROM chord_voicings')).rows,aliases=(await one('SELECT count(*)::int n FROM chord_aliases')).n;
 await db.exec(importRam);assert.deepEqual((await db.query('SELECT * FROM chord_voicings')).rows,before);assert.equal((await one('SELECT count(*)::int n FROM chords')).n,181);assert.equal((await one('SELECT count(*)::int n FROM chord_aliases')).n,aliases);pass('Idempotent repeat preserves Admin alternative and aliases');
 const reject=async(sql)=>{await db.exec('SAVEPOINT rejection');await assert.rejects(()=>db.exec(sql));await db.exec('ROLLBACK TO SAVEPOINT rejection;RELEASE SAVEPOINT rejection');};
 await db.exec("SAVEPOINT drift;UPDATE chords SET image_url='Admin change' WHERE name='C'");await reject(importRam);await db.exec('ROLLBACK TO SAVEPOINT drift;RELEASE SAVEPOINT drift');pass('Baseline drift stops instead of overwriting Admin data');
 await db.exec("SAVEPOINT conflict;UPDATE chord_aliases SET chord_id='ffffffff-ffff-4fff-8fff-ffffffffffff' WHERE false");
 await db.query('UPDATE chord_aliases SET chord_id=$1 WHERE alias=$2',[c.id,'Db']);await reject(importRam);await db.exec('ROLLBACK TO SAVEPOINT conflict;RELEASE SAVEPOINT conflict');pass('Alias conflict stops and remains transactional');
 await db.exec("SET LOCAL ROLE authenticated;SET LOCAL request.jwt.claim.sub='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'");assert.equal((await one('SELECT count(*)::int n FROM chord_aliases')).n,aliases);await reject("INSERT INTO chord_aliases VALUES('forged',gen_random_uuid())");await reject('DELETE FROM chord_voicings');await reject("SELECT stage70_save_voicing(NULL,NULL,'{}')");await db.exec('RESET ROLE');pass('Active owner can read; client cannot write aliases/voicings or invoke RPC');
 await db.exec('ROLLBACK');assert.equal((await one('SELECT count(*)::int n FROM chords')).n,7);assert.deepEqual(await original(),a.baseline);assert.equal((await one("SELECT to_regclass('public.chord_voicings') v")).v,null);pass('Outer rollback restores seven-row baseline and removes schema/import');
 console.log(`${n}/${n} PASS; local only; no hosted migration/import`);
}finally{await db.close();}

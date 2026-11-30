// PG17 RAM only. No env, network, Supabase or data import artifact.
import {createRequire} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
const {PGlite}=createRequire(join(tmpdir(),'guitar-stage3-pg17','package.json'))('@electric-sql/pglite');
const db=new PGlite();
const source=readFileSync('supabase/review/stage7_1_chord_schema.proposed.sql','utf8');
const pending=readFileSync('supabase/review/execution/stage7_1_chord_schema.development.pending.sql','utf8');
const preflight=readFileSync('supabase/review/stage7_1_2_chord_preflight.readonly.sql','utf8');
const c='11111111-1111-4111-8111-111111111111',active='22222222-2222-4222-8222-222222222222',blocked='33333333-3333-4333-8333-333333333333';
let n=0;const pass=s=>console.log(`PASS ${++n}: ${s}`);
const one=async(sql,args=[])=>(await db.query(sql,args)).rows[0];
async function denied(sql,args=[],code){await db.exec('SAVEPOINT expected_failure');await assert.rejects(()=>db.query(sql,args),e=>!code||e.code===code);await db.exec('ROLLBACK TO SAVEPOINT expected_failure;RELEASE SAVEPOINT expected_failure');}
const snapshot=async()=>({row:await one(`SELECT to_jsonb(c) r FROM public.chords c WHERE id='${c}'`),catalog:await one("SELECT relrowsecurity,relforcerowsecurity,relacl::text,pg_get_userbyid(relowner) owner FROM pg_class WHERE oid='public.chords'::regclass"),policies:(await db.query("SELECT policyname,cmd,roles,qual,with_check FROM pg_policies WHERE schemaname='public' AND tablename='chords' ORDER BY policyname")).rows,constraints:(await db.query("SELECT conname,pg_get_constraintdef(oid) definition FROM pg_constraint WHERE conrelid='public.chords'::regclass ORDER BY conname")).rows});
try{
 assert.equal(createHash('sha256').update(source).digest('hex'),'b059cce0ca5ab176eae16c481c52cd048c938b1ccbbdb88617c7a9e8aa219471');
 assert.equal(createHash('sha256').update(pending).digest('hex'),'0817dd5d8351d755a0ab5a8f1c3ba654ccf301b66358a1870339b6f12b4aaed2');
 assert.equal(pending.replace("confirmed_project_ref text := 'tegpwgotenoqisbwigqv';","confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__';"),source);
 assert.equal([...pending.matchAll(/^BEGIN;$/gm)].length,1);assert.equal([...pending.matchAll(/^ROLLBACK;$/gm)].length,1);assert.doesNotMatch(pending,/^\s*COMMIT\s*;/m);assert.match(pending,/review_approved boolean := false;/);pass('Pinned hashes, identity-only diff and false/BEGIN/ROLLBACK pending artifact');
 const version=await one("SELECT current_setting('server_version_num') version");assert.ok(Number(version.version)>=170000&&Number(version.version)<180000);pass(`PostgreSQL major 17 (${version.version})`);
 await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role BYPASSRLS;CREATE SCHEMA auth;
 CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
 GRANT USAGE ON SCHEMA public,auth TO anon,authenticated,service_role;
 CREATE TABLE public.user_access(user_id uuid PRIMARY KEY,role text,status text);ALTER TABLE public.user_access ENABLE ROW LEVEL SECURITY;GRANT SELECT ON public.user_access TO authenticated,service_role;CREATE POLICY own_access ON public.user_access FOR SELECT TO authenticated USING(user_id=auth.uid());
 INSERT INTO public.user_access VALUES('${active}','user','active'),('${blocked}','user','blocked');
 CREATE TABLE public.chords(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),name text UNIQUE NOT NULL,level text NOT NULL,positions int[] NOT NULL,fingers int[] NOT NULL,base_fret int DEFAULT 1,audio_url text,image_url text,alternative_chords text[] DEFAULT '{}');
 ALTER TABLE public.chords ENABLE ROW LEVEL SECURITY;GRANT ALL ON public.chords TO anon,authenticated,service_role;CREATE POLICY legacy_chord_read ON public.chords FOR SELECT TO anon,authenticated USING(true);
 INSERT INTO public.chords VALUES('${c}','C','basic',ARRAY[-1,3,2,0,1,0],ARRAY[0,3,2,0,1,0],1,NULL,NULL,'{}');`);
 const before=await snapshot();assert.match(source,/review_approved boolean := false;/);assert.match(source,/ROLLBACK;\s*$/);
 const baselineProbe=(await db.exec(preflight)).find(r=>r.rows?.[0]?.stage712_chord_preflight)?.rows[0].stage712_chord_preflight;
 assert.equal(baselineProbe.all_pass,true,JSON.stringify(baselineProbe.checks));pass('Readonly release preflight parses and passes the reported fixture baseline');
 await db.exec('BEGIN;ALTER TABLE public.chords ALTER COLUMN name TYPE varchar(30)');
 const driftProbe=(await one(preflight.replace(/^BEGIN READ ONLY;$/m,'').replace(/ROLLBACK;\s*$/,''))).stage712_chord_preflight;
 assert.equal(driftProbe.all_pass,false);await db.exec('ROLLBACK');assert.deepEqual(await snapshot(),before);pass('Preflight catches incompatible column drift; fixture change rolled back');
 await assert.rejects(()=>db.exec(source),/gate closed/);await db.exec('ROLLBACK');assert.deepEqual(await snapshot(),before);pass('Closed gate leaves reported legacy RLS/ALL-ACL baseline untouched');
 await assert.rejects(()=>db.exec(pending),/gate closed/);await db.exec('ROLLBACK');assert.deepEqual(await snapshot(),before);pass('Pending artifact is independently blocked by the unchanged approval gate');
 // Operator authorization for testing the RAM gate only, not a disk release.
 const ram=source.replace('review_approved boolean := false;','review_approved boolean := true;').replace("'__CONFIRM_DEV_PROJECT_REF__'","'tegpwgotenoqisbwigqv'").replace(/ROLLBACK;\s*$/,'');
 await db.exec(ram);assert.deepEqual(await snapshot(),before);pass('Complete DDL/PLpgSQL applies; C, legacy columns/ACL/RLS/policy/PK/unique unchanged');
 const catalog=await one("SELECT pg_get_userbyid(proowner) owner,prosecdef,proconfig FROM pg_proc WHERE oid='public.stage70_save_voicing(uuid,uuid,jsonb)'::regprocedure");assert.equal(catalog.owner,'postgres');assert.equal(catalog.prosecdef,false);assert.deepEqual(catalog.proconfig,['search_path=pg_catalog']);pass('RPC ownership, SECURITY INVOKER and fixed search_path');
 for(const table of ['chord_voicings','chord_aliases']){
  const row=await one(`SELECT relrowsecurity,pg_get_userbyid(relowner) owner FROM pg_class WHERE oid='public.${table}'::regclass`);assert.equal(row.owner,'postgres');assert.equal(row.relrowsecurity,true);
  const rights=await one(`SELECT has_table_privilege('authenticated','public.${table}','SELECT') read,has_table_privilege('authenticated','public.${table}','INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') write,has_any_column_privilege('authenticated','public.${table}','INSERT,UPDATE,REFERENCES') colwrite,has_table_privilege('anon','public.${table}','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') anon,has_table_privilege('service_role','public.${table}','SELECT') sr,has_table_privilege('service_role','public.${table}','INSERT') si,has_table_privilege('service_role','public.${table}','UPDATE') su,has_table_privilege('service_role','public.${table}','DELETE') sd`);
  assert.deepEqual(rights,{read:true,write:false,colwrite:false,anon:false,sr:true,si:true,su:true,sd:true});
 }
 pass('Both new tables: owner/RLS, effective table and column ACL matrix');
 assert.equal((await one("SELECT has_function_privilege('service_role','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE') ok")).ok,true);
 for(const role of ['anon','authenticated'])assert.equal((await one(`SELECT has_function_privilege('${role}','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE') ok`)).ok,false);pass('RPC execute reserved for service_role (and owner)');
 await denied(`INSERT INTO public.chord_voicings(chord_id,frets,fingers,base_fret,difficulty) VALUES('${c}',ARRAY[0,1],ARRAY[0,1],1,'basic')`,[],'23514');
 await denied(`INSERT INTO public.chord_voicings(chord_id,frets,fingers,barres,base_fret,difficulty) VALUES('${c}',ARRAY[-1,3,2,0,1,0],ARRAY[0,3,2,0,1,0],'{}',1,'basic')`,[],'23514');
 await denied(`INSERT INTO public.chord_aliases(alias,chord_id) VALUES('C','99999999-9999-4999-8999-999999999999')`,[],'23503');pass('Cardinality/range shape, barre JSON kind and FK violations rejected');
 await db.exec('SET LOCAL ROLE service_role');
 const voice={frets:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],barres:[],base_fret:1,difficulty:'basic',position:0,is_default:true,notes:'Fixture only'};
 const call=async(id,body)=>(await one('SELECT public.stage70_save_voicing($1,$2,$3::jsonb) r',[id,c,JSON.stringify(body)])).r;
 const first=await call(null,voice);await call(first.id,{...voice,notes:'Edited'});assert.equal((await one('SELECT count(*)::int n FROM public.chord_voicings')).n,1);pass('Service RPC create/update preserves voicing UUID');
 const moved={frets:[8,10,10,9,8,8],fingers:[1,3,4,2,1,1],barres:[{fret:8,from_string:6,to_string:1,finger:1}],base_fret:8,difficulty:'intermediate',position:1,is_default:true,notes:''};
 const second=await call(null,moved);assert.equal((await one('SELECT count(*)::int n FROM public.chord_voicings WHERE is_default')).n,1);assert.deepEqual((await one(`SELECT positions FROM public.chords WHERE id='${c}'`)).positions,moved.frets);pass('Switching default atomically synchronizes legacy diagram');
 await denied('SELECT public.stage70_save_voicing(NULL,$1,$2::jsonb)',[c,JSON.stringify({...voice,frets:[99,3,2,0,1,0]})],'23514');assert.equal((await one('SELECT id FROM public.chord_voicings WHERE is_default')).id,second.id);assert.deepEqual((await one(`SELECT positions FROM public.chords WHERE id='${c}'`)).positions,moved.frets);pass('Failed default save rolls back flag and legacy changes');
 await db.exec('RESET ROLE');await denied(`INSERT INTO public.chord_voicings(chord_id,frets,fingers,base_fret,difficulty,is_default) VALUES('${c}',ARRAY[-1,3,2,0,1,0],ARRAY[0,3,2,0,1,0],1,'basic',true)`,[],'23505');pass('Unique partial index prevents two defaults');
 await db.exec(`SET LOCAL ROLE authenticated;SET LOCAL request.jwt.claim.sub='${active}'`);assert.equal((await one('SELECT count(*)::int n FROM public.chord_voicings')).n,2);assert.equal((await one('SELECT count(*)::int n FROM public.chords')).n,1);await denied('UPDATE public.chord_voicings SET notes=$1',['forged'],'42501');await denied('SELECT public.stage70_save_voicing(NULL,$1,$2::jsonb)',[c,JSON.stringify(voice)],'42501');pass('Active dictionary reads and legacy reads work; client writes/RPC denied');
 await db.exec(`SET LOCAL request.jwt.claim.sub='${blocked}'`);assert.equal((await one('SELECT count(*)::int n FROM public.chord_voicings')).n,0);pass('Blocked account cannot read normalized voicings');
 await db.exec('RESET ROLE');const beforeDrift=await snapshot();await denied(ram.replace(/^BEGIN;$/m,''));assert.deepEqual(await snapshot(),beforeDrift);pass('Existing Stage 7 objects trigger one-shot drift guard without changes');
 assert.equal((await one("SELECT has_table_privilege('anon','public.chords','TRUNCATE') t")).t,true);pass('Existing broad chords ACL risk detected and left unchanged');
 await db.exec('ROLLBACK');assert.deepEqual(await snapshot(),before);assert.equal((await one("SELECT to_regclass('public.chord_voicings') v,to_regclass('public.chord_aliases') a,to_regprocedure('public.stage70_save_voicing(uuid,uuid,jsonb)') f")).v,null);assert.equal((await one("SELECT to_regclass('public.chord_aliases') a")).a,null);assert.equal((await one("SELECT to_regprocedure('public.stage70_save_voicing(uuid,uuid,jsonb)') f")).f,null);pass('Outer rollback restores C and baseline; new tables/RPC removed');
 console.log(`${n}/${n} PASS; RAM only, no hosted migration/import`);
}finally{await db.close();}

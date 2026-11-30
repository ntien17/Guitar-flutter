// Artifact preparation only. No connection, RPC, hosted SQL or approval inference.
import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
import {parseChord} from '../shared/music.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');
const md5=s=>createHash('md5').update(s).digest('hex');
const literal=v=>"'"+JSON.stringify(v).replaceAll("'","''")+"'::jsonb";
export function stage751Artifacts(){
 const sourcePath='supabase/review/stage7_5_chord_review.proposed.sql',source=readFileSync(sourcePath),text=source.toString();
 if(sha(source)!=='8521301dcb7e94ff6934a1e021c99d6d06f541e8de67029ebe5df6a8287ffb56')throw Error('Reviewed Stage75 source changed; STOP');
 const marker="confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__';";
 if(text.split(marker).length!==2||text.split('review_approved boolean := false;').length!==2||!/^ROLLBACK;\s*$/.test(text.slice(text.lastIndexOf('ROLLBACK;'))))throw Error('Execution markers changed');
 const pending=text.replace(marker,"confirmed_project_ref text := 'tegpwgotenoqisbwigqv';");
 if(!Buffer.from(pending.replace("confirmed_project_ref text := 'tegpwgotenoqisbwigqv';",marker)).equals(source))throw Error('Unexpected pending diff');
 const baseline=JSON.parse(readFileSync('supabase/review/data/stage7_3_hosted_chords.snapshot.json')).chords.map(c=>c.row);
 const manifest=JSON.parse(readFileSync('supabase/review/data/stage7_2_chord_frets12.proposed.json')).identities;
 const existing=new Map(baseline.map(c=>[parseChord(c.name).key,c]));
 const rows=[...baseline,...manifest.filter(c=>!existing.has(c.key)).map(c=>({id:c.id,name:c.name,level:'basic',positions:[],fingers:[],base_fret:1,audio_url:null,image_url:null,alternative_chords:[]}))];
 const voice=JSON.parse(readFileSync('supabase/review/data/stage7_5_existing_admin_voicings.json'));
 const legacyPost=readFileSync('supabase/review/stage7_3_3_chord_postconditions.readonly.sql','utf8');
 if(!legacyPost.includes('BEGIN READ ONLY;'))throw Error('Readonly baseline transaction missing');
 const oldPost=legacyPost.slice(legacyPost.indexOf('BEGIN READ ONLY;')).replace("'chord_snapshot_md5'","'all_chords_snapshot_md5'");
 const legacyCheck="('seven_chords_snapshot',(SELECT count(*)=7 AND md5(jsonb_agg(to_jsonb(c) ORDER BY id)::text)='b61e3c116c86478c2c89e4ee7510e2bc' FROM public.chords c))";
 const expected=`(SELECT count(*)=181 FROM public.chords) AND NOT EXISTS(SELECT 1 FROM public.chords c FULL JOIN jsonb_populate_recordset(NULL::public.chords,${literal(rows)}) e USING(id) WHERE to_jsonb(c) IS DISTINCT FROM to_jsonb(e))`;
 const oldEmpty="('no_import_or_intervening_writes',(SELECT count(*)=0 FROM public.chord_voicings) AND (SELECT count(*)=0 FROM public.chord_aliases))";
 for(const marker of [legacyCheck,oldEmpty])if(oldPost.split(marker).length!==2)throw Error('Legacy verification marker changed');
 const voiceCheck=`(SELECT jsonb_agg(to_jsonb(v) ORDER BY id) FROM public.chord_voicings v)=${literal(voice)}`;
 let pre=oldPost.replace(legacyCheck,`('all_181_rows_preserved',${expected})`).replace(oldEmpty,`('existing_admin_voice',${voiceCheck}),
 ('stage75_objects_absent',to_regclass('public.chord_voicing_reviews') IS NULL AND NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('stage75_review_voicing','stage75_protect_reviewed')) AND NOT EXISTS(SELECT 1 FROM pg_trigger WHERE NOT tgisinternal AND tgname IN ('stage75_protect_voice','stage75_protect_default')) AND NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.chord_voicings'::regclass AND polname='stage75_published_only')),
 ('migration_permissions',has_schema_privilege(current_user,'public','CREATE') AND has_language_privilege(current_user,'plpgsql','USAGE') AND has_column_privilege(current_user,'public.user_access','user_id','REFERENCES') AND (SELECT count(*)=2 AND bool_and(pg_get_userbyid(relowner)=current_user) FROM pg_class WHERE oid IN ('public.chords'::regclass,'public.chord_voicings'::regclass))),
 ('actor_dependency',EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid=to_regclass('public.user_access') AND attname='role' AND atttypid='text'::regtype AND NOT attisdropped) AND EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid=to_regclass('public.user_access') AND attname='status' AND atttypid='text'::regtype AND NOT attisdropped) AND EXISTS(SELECT 1 FROM pg_constraint c JOIN pg_attribute a ON a.attrelid=c.conrelid AND a.attname='user_id' WHERE c.conrelid=to_regclass('public.user_access') AND a.atttypid='uuid'::regtype AND c.contype IN ('p','u') AND c.convalidated AND c.conkey=ARRAY[a.attnum]) AND (EXISTS(SELECT 1 FROM pg_class WHERE oid=to_regclass('public.user_access') AND pg_get_userbyid(relowner)=current_user) OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND (rolsuper OR rolbypassrls)))),
 ('default_grantees_known',NOT EXISTS(SELECT 1 FROM pg_default_acl d CROSS JOIN LATERAL aclexplode(d.defaclacl) a WHERE d.defaclrole=(SELECT oid FROM pg_roles WHERE rolname=current_user) AND d.defaclobjtype IN ('r','f') AND d.defaclnamespace IN (0,'public'::regnamespace) AND a.grantee<>0 AND a.grantee NOT IN (SELECT oid FROM pg_roles WHERE rolname IN (current_user,'anon','authenticated','service_role'))))`);
 pre=pre.replaceAll('stage733_chord_postconditions','stage751_chord_preflight');
 const preHeading='-- STAGE 7.5.1 READONLY PREFLIGHT. Confirm Dashboard project tegpwgotenoqisbwigqv manually.\n-- PASS is not DDL approval. Missing relation/error = STOP. No locks against subsequent drift.\n';
 pre=preHeading+pre;
 // Reuse the verified Stage71 baseline contract, retaining pre-import legacy ACL
 // as a documented risk; only the targeted review layer is changed.
 let post=oldPost.replace(legacyCheck,`('all_181_rows_preserved',${expected})`).replace(oldEmpty,`('existing_admin_voice_preserved',(SELECT jsonb_agg(to_jsonb(v)-'review_id'-'is_published' ORDER BY id) FROM public.chord_voicings v)=${literal(voice)} AND NOT EXISTS(SELECT 1 FROM public.chord_voicings WHERE review_id IS NOT NULL OR is_published) AND NOT EXISTS(SELECT 1 FROM public.chord_voicing_reviews))`);
 // Hosted evidence proves an otherwise byte-identical CRLF body. Normalize only
 // line endings, never indentation, comments or whitespace inside SQL literals.
 const rawBodyHash="md5(prosrc)='8a4a71a31052131b846975a5adfa9601'";
 if(post.split(rawBodyHash).length!==2)throw Error('Legacy RPC hash marker changed');
 post=post.replace(rawBodyHash,"md5(replace(replace(prosrc,E'\\r\\n',E'\\n'),E'\\r',E'\\n'))='8a4a71a31052131b846975a5adfa9601'");
 post=post.replace("(SELECT count(*)=12 FROM pg_attribute a JOIN tables t", "(SELECT count(*)=14 FROM pg_attribute a JOIN tables t");
 post=post.replace("FROM pg_constraint c JOIN tables t ON t.oid=c.conrelid)),", "FROM pg_constraint c JOIN tables t ON t.oid=c.conrelid WHERE c.conname NOT IN ('chord_voicings_review_id_key','chord_voicings_review_id_fkey'))),");
 // Existing policy remains unchanged; one restrictive SELECT policy is added.
 post=post.replace("FROM pg_policy p JOIN tables t ON t.oid=p.polrelid)),", "FROM pg_policy p JOIN tables t ON t.oid=p.polrelid WHERE p.polname<>'stage75_published_only')),");
 const rpcBody=text.match(/AS \$review\$([\s\S]*?)\$review\$;/)?.[1];
 const triggerBody=text.match(/AS \$protect\$([\s\S]*?)\$protect\$;/)?.[1];
 if(!rpcBody||!triggerBody)throw Error('Function source not found');
 const rpcSig='public.stage75_review_voicing(text,uuid,uuid,integer,uuid,jsonb,text,jsonb,text,boolean)';
 const privateAcl=`NOT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname IN ('anon','authenticated') AND (has_table_privilege(r.oid,'public.chord_voicing_reviews','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') OR has_any_column_privilege(r.oid,'public.chord_voicing_reviews','SELECT,INSERT,UPDATE,REFERENCES'))) AND has_table_privilege('service_role','public.chord_voicing_reviews','SELECT') AND NOT has_table_privilege('service_role','public.chord_voicing_reviews','INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') AND NOT has_any_column_privilege('service_role','public.chord_voicing_reviews','INSERT,UPDATE,REFERENCES') AND NOT has_table_privilege('service_role','public.chord_voicing_reviews','SELECT WITH GRANT OPTION')`;
 const reviewColumns=[['id','uuid',true,null],['chord_id','uuid',true,null],['source','jsonb',true,null],['source_hash','text',true,null],['payload','jsonb',true,null],['status','text',true,"'NEEDS_REVIEW'::text"],['version','integer',true,'0'],['human_review','text',true,"''::text"],['approved_by','uuid',false,null],['approved_hash','text',false,null],['baseline_default','jsonb',false,null],['audit','jsonb',true,"'[]'::jsonb"]];
 const expectedColumns=reviewColumns.map(([n,t,nn,d])=>`('${n}','${t}',${nn},${d===null?'NULL':"'"+d.replaceAll("'","''")+"'"})`).join(',');
 const columnCheck=`(SELECT count(*)=12 FROM pg_attribute WHERE attrelid='public.chord_voicing_reviews'::regclass AND attnum>0 AND NOT attisdropped) AND NOT EXISTS(SELECT 1 FROM (VALUES ${expectedColumns}) e(name,type,nn,def) WHERE NOT EXISTS(SELECT 1 FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='public.chord_voicing_reviews'::regclass AND a.attname=e.name AND format_type(a.atttypid,a.atttypmod)=e.type AND a.attnotnull=e.nn AND pg_get_expr(d.adbin,d.adrelid) IS NOT DISTINCT FROM e.def))`;
 const additions=`
 ('review_columns',${columnCheck}),
 ('publication_columns',EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.chord_voicings'::regclass AND attname='review_id' AND atttypid='uuid'::regtype AND NOT attnotnull AND NOT attisdropped) AND EXISTS(SELECT 1 FROM pg_attribute a JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='public.chord_voicings'::regclass AND a.attname='is_published' AND a.atttypid='bool'::regtype AND a.attnotnull AND pg_get_expr(d.adbin,d.adrelid)='false')),
 ('private_review_rls',EXISTS(SELECT 1 FROM pg_class WHERE oid='public.chord_voicing_reviews'::regclass AND relrowsecurity AND NOT relforcerowsecurity AND pg_get_userbyid(relowner)='postgres') AND NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.chord_voicing_reviews'::regclass)),
 ('private_review_acl',${privateAcl} AND NOT EXISTS(SELECT 1 FROM pg_class t CROSS JOIN LATERAL aclexplode(COALESCE(t.relacl,acldefault('r',t.relowner))) a WHERE t.oid='public.chord_voicing_reviews'::regclass AND a.grantee NOT IN (SELECT oid FROM pg_roles WHERE rolname IN ('postgres','service_role')))),
 ('published_only_policy',EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.chord_voicings'::regclass AND polname='stage75_published_only' AND NOT polpermissive AND polcmd='r' AND polroles=ARRAY[(SELECT oid FROM pg_roles WHERE rolname='authenticated')] AND pg_get_expr(polqual,polrelid)='is_published' AND polwithcheck IS NULL)),
 ('review_rpc_contract',(SELECT count(*)=1 AND bool_and(pg_get_userbyid(proowner)='postgres' AND prosecdef AND prorettype='jsonb'::regtype AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(regexp_replace(prosrc,'[[:space:]]','','g'))='${md5(rpcBody.replace(/\s/g,''))}') FROM pg_proc WHERE oid=to_regprocedure('${rpcSig}')) AND (SELECT count(*)=1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='stage75_review_voicing')),
 ('review_rpc_execute',NOT has_function_privilege('anon','${rpcSig}','EXECUTE') AND NOT has_function_privilege('authenticated','${rpcSig}','EXECUTE') AND has_function_privilege('service_role','${rpcSig}','EXECUTE') AND NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid=to_regprocedure('${rpcSig}') AND a.grantee NOT IN (SELECT oid FROM pg_roles WHERE rolname IN ('postgres','service_role')))),
 ('protect_function',EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.stage75_protect_reviewed()') AND NOT prosecdef AND prorettype='trigger'::regtype AND pg_get_userbyid(proowner)='postgres' AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(regexp_replace(prosrc,'[[:space:]]','','g'))='${md5(triggerBody.replace(/\s/g,''))}') AND NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role') AND has_function_privilege(oid,'public.stage75_protect_reviewed()','EXECUTE'))),
 ('protect_triggers',(SELECT count(*)=2 AND bool_and(tgenabled='O' AND tgfoid='public.stage75_protect_reviewed()'::regprocedure AND NOT tgisinternal AND CASE WHEN tgname='stage75_protect_voice' THEN tgrelid='public.chord_voicings'::regclass AND tgtype=31 ELSE tgrelid='public.chords'::regclass AND tgtype=23 AND (SELECT array_agg(a.attname::text ORDER BY a.attname)=ARRAY['base_fret','fingers','level','positions'] FROM pg_attribute a WHERE a.attrelid=tgrelid AND a.attnum=ANY(tgattr::smallint[])) END) FROM pg_trigger WHERE tgname IN ('stage75_protect_voice','stage75_protect_default'))),
 ('review_pk_fks',EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.chord_voicing_reviews'::regclass AND contype='p' AND conkey=ARRAY[(SELECT attnum FROM pg_attribute WHERE attrelid='public.chord_voicing_reviews'::regclass AND attname='id')]) AND (SELECT count(*)=2 AND bool_and(confdeltype='r' AND convalidated) FROM pg_constraint WHERE conrelid='public.chord_voicing_reviews'::regclass AND contype='f' AND confrelid IN ('public.chords'::regclass,'public.user_access'::regclass)) AND EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.chord_voicings'::regclass AND contype='f' AND confrelid='public.chord_voicing_reviews'::regclass AND confdeltype='r' AND convalidated) AND EXISTS(SELECT 1 FROM pg_index WHERE indrelid='public.chord_voicings'::regclass AND indisunique AND indisvalid AND indisready AND indnkeyatts=1 AND indkey[0]=(SELECT attnum FROM pg_attribute WHERE attrelid='public.chord_voicings'::regclass AND attname='review_id')))`;
 const end="\n)\nSELECT jsonb_build_object(";
 if(post.split(end).length!==2)throw Error('Checks terminator changed');
 post=post.replace(end,','+additions+end).replaceAll('stage733_chord_postconditions','stage751_chord_postconditions');
 const postHeading='-- STAGE 7.5.1 READONLY POSTCONDITIONS: run immediately after schema, BEFORE any review action.\n-- Missing relation/error = STOP. Never retry an uncertain migration automatically.\n';
 post=postHeading+post;
 return {sourcePath,sourceSha:sha(source),pendingSha:sha(Buffer.from(pending)),outputs:[
 ['supabase/review/execution/stage7_5_chord_review.development.execute.sql',pending],
 ['supabase/review/stage7_5_chord_review.preflight.readonly.sql',pre],
 ['supabase/review/stage7_5_chord_review.postconditions.readonly.sql',post]
 ]};
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url){const a=stage751Artifacts();for(const [path,data]of a.outputs){if(process.argv.includes('--check')){if(!readFileSync(path).equals(Buffer.from(data)))throw Error('Stale '+path);}else if(existsSync(path)){if(!readFileSync(path).equals(Buffer.from(data)))throw Error('Refuse overwrite '+path);}else writeFileSync(path,data,{flag:'wx'});}console.log(JSON.stringify({sourceSha:a.sourceSha,executionPendingSha:a.pendingSha,gate:false,terminator:'ROLLBACK',hostedExecution:false}));}

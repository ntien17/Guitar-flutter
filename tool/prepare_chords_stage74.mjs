// Local artifact preparation only. No network, credentials or database execution.
import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
import {parseChord} from '../shared/music.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');
export function artifacts74(){
 const candidatePath='supabase/review/execution/stage7_3_3_chord_schema.development.candidate.sql';
 const candidate=readFileSync(candidatePath),text=candidate.toString();
 if(sha(candidate)!=='0817dd5d8351d755a0ab5a8f1c3ba654ccf301b66358a1870339b6f12b4aaed2')throw Error('Candidate hash mismatch');
 if(text.split('review_approved boolean := false;').length!==2||!/^ROLLBACK;\r?\n?$/.test(text.slice(text.lastIndexOf('ROLLBACK;'))))throw Error('Execution markers changed');
 const release=text.replace('review_approved boolean := false;','review_approved boolean := true;').replace(/ROLLBACK;(\r?\n?)$/,'COMMIT;$1');
 if(!Buffer.from(release.replace('review_approved boolean := true;','review_approved boolean := false;').replace(/COMMIT;(\r?\n?)$/,'ROLLBACK;$1')).equals(candidate))throw Error('Unexpected execution diff');
 const manifest=JSON.parse(readFileSync('supabase/review/data/stage7_2_chord_frets12.proposed.json','utf8'));
 const review=JSON.parse(readFileSync('supabase/review/data/stage7_3_voicing_review.json','utf8'));
 // This release imports identities ONLY. Never infer physical approval from validation.
 if(review.revised.records.some(r=>r.status==='APPROVED'))throw Error('New approvals require a separately reviewed voicing import');
 const identities=manifest.identities.map(({id,key,name,aliases})=>({id,key,name,aliases}));
 if(identities.length!==180||new Set(identities.map(c=>c.key)).size!==180||identities.some(c=>parseChord(c.name)?.key!==c.key))throw Error('Identity manifest mismatch');
 const baseline=JSON.parse(readFileSync('supabase/review/data/stage7_3_hosted_chords.snapshot.json','utf8')).chords.map(c=>c.row);
 const literal=v=>"'"+JSON.stringify(v).replaceAll("'","''")+"'::jsonb";
 const sql=`-- PREPARED ONLY: run after fresh preflight, schema migration and 17/17 postconditions.
-- No voicings are approved; this artifact inserts identities and aliases only.
-- Empty positions/fingers mean NO verified default, never a playable diagram.
-- Preserve the seven complete baseline rows, including the extra slash chord G/B.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $import$
DECLARE review_approved boolean := false; confirmed_project_ref text := 'tegpwgotenoqisbwigqv';
 manifest jsonb := ${literal(identities)};
 baseline jsonb := ${literal(baseline)};
 entry jsonb; alias_name text; target uuid; matches integer; before_voices bigint;
BEGIN
 IF NOT review_approved OR confirmed_project_ref<>'tegpwgotenoqisbwigqv' THEN RAISE EXCEPTION 'Identity import approval gate closed'; END IF;
 IF current_database()<>'postgres' OR current_user<>'postgres' OR current_setting('server_encoding')<>'UTF8' OR current_setting('client_encoding')<>'UTF8' OR current_setting('session_replication_role')<>'origin' OR current_setting('server_version_num')::integer NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'Wrong Development session'; END IF;
 IF to_regclass('public.chord_voicings') IS NULL OR to_regclass('public.chord_aliases') IS NULL OR to_regprocedure('public.stage70_save_voicing(uuid,uuid,jsonb)') IS NULL THEN RAISE EXCEPTION 'Apply chord-only schema and verify 17 postconditions first'; END IF;
 LOCK TABLE public.chords, public.chord_aliases, public.chord_voicings IN SHARE ROW EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM jsonb_populate_recordset(NULL::public.chords,baseline) b LEFT JOIN public.chords c USING(id) WHERE to_jsonb(b) IS DISTINCT FROM to_jsonb(c)) THEN RAISE EXCEPTION 'Seven-row baseline drift; do not overwrite Admin data'; END IF;
 IF EXISTS(SELECT 1 FROM public.chords c WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(baseline) b WHERE b->>'id'=c.id::text) AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(manifest) e WHERE e->>'id'=c.id::text AND e->>'name'=c.name)) THEN RAISE EXCEPTION 'Unreviewed chord data; stop rather than overwrite'; END IF;
 SELECT count(*) INTO before_voices FROM public.chord_voicings;
 FOR entry IN SELECT value FROM jsonb_array_elements(manifest) LOOP
  SELECT count(*),min(id::text)::uuid INTO matches,target FROM public.chords WHERE name IN(SELECT jsonb_array_elements_text(entry->'aliases'));
  IF matches>1 THEN RAISE EXCEPTION 'Ambiguous enharmonic identity %',entry->>'name'; END IF;
  IF matches=0 THEN
   target:=(entry->>'id')::uuid;
   IF EXISTS(SELECT 1 FROM public.chords WHERE id=target) THEN RAISE EXCEPTION 'Identity UUID conflict'; END IF;
   INSERT INTO public.chords(id,name,level,positions,fingers,base_fret) VALUES(target,entry->>'name','basic',ARRAY[]::integer[],ARRAY[]::integer[],1);
  END IF;
  FOR alias_name IN SELECT jsonb_array_elements_text(entry->'aliases') LOOP
   IF EXISTS(SELECT 1 FROM public.chord_aliases WHERE alias=alias_name AND chord_id<>target) THEN RAISE EXCEPTION 'Alias conflict %',alias_name; END IF;
   INSERT INTO public.chord_aliases(alias,chord_id) VALUES(alias_name,target) ON CONFLICT(alias) DO NOTHING;
  END LOOP;
 END LOOP;
 IF (SELECT count(*) FROM public.chords)<>181 OR EXISTS(SELECT 1 FROM jsonb_array_elements(manifest) e WHERE (SELECT count(*) FROM public.chords c WHERE c.name IN(SELECT jsonb_array_elements_text(e->'aliases')))<>1) THEN RAISE EXCEPTION 'Expected 180 canonical identities plus preserved G/B'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_populate_recordset(NULL::public.chords,baseline) b LEFT JOIN public.chords c USING(id) WHERE to_jsonb(b) IS DISTINCT FROM to_jsonb(c)) OR (SELECT count(*) FROM public.chord_voicings)<>before_voices THEN RAISE EXCEPTION 'Existing defaults/voicings changed'; END IF;
END $import$;
ROLLBACK;
`;
 const verify=`-- READONLY: after identity import; not the pre-import 17 schema postconditions.
BEGIN READ ONLY;
WITH manifest AS (SELECT value e FROM jsonb_array_elements(${literal(identities)})),
baseline AS (SELECT * FROM jsonb_populate_recordset(NULL::public.chords,${literal(baseline)})),
checks AS (SELECT
 (SELECT count(*)=181 FROM public.chords) total_181,
 NOT EXISTS(SELECT 1 FROM manifest WHERE (SELECT count(*) FROM public.chords c WHERE c.name IN(SELECT jsonb_array_elements_text(e->'aliases')))<>1) canonical_180_unique,
 NOT EXISTS(SELECT 1 FROM baseline b LEFT JOIN public.chords c USING(id) WHERE to_jsonb(b) IS DISTINCT FROM to_jsonb(c)) seven_preserved,
 NOT EXISTS(SELECT 1 FROM manifest m CROSS JOIN LATERAL jsonb_array_elements_text(m.e->'aliases') a(alias) WHERE NOT EXISTS(SELECT 1 FROM public.chord_aliases x JOIN public.chords c ON c.id=x.chord_id WHERE x.alias=a.alias AND c.name IN(SELECT jsonb_array_elements_text(m.e->'aliases')))) aliases_resolve)
SELECT jsonb_build_object('stage74_import',jsonb_build_object('all_pass',total_181 AND canonical_180_unique AND seven_preserved AND aliases_resolve,'total_181',total_181,'canonical_180_unique',canonical_180_unique,'seven_preserved',seven_preserved,'aliases_resolve',aliases_resolve,'chord_count',(SELECT count(*) FROM public.chords),'normalized_voicing_count',(SELECT count(*) FROM public.chord_voicings),'empty_default_count',(SELECT count(*) FROM public.chords WHERE cardinality(positions)=0 AND cardinality(fingers)=0))) FROM checks;
ROLLBACK;
`;
 return {candidatePath,release,sql,verify,identities,baseline,releaseSha:sha(Buffer.from(release)),candidateSha:sha(candidate)};
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url){
 const a=artifacts74();
 const importRelease=a.sql.replace('review_approved boolean := false;','review_approved boolean := true;').replace(/ROLLBACK;\n$/,'COMMIT;\n');
 for(const [path,data] of [['supabase/review/execution/stage7_4_chord_schema.development.execute.sql',a.release],['supabase/review/stage7_4_chord_identities.proposed.sql',a.sql],['supabase/review/execution/stage7_4_chord_identities.development.execute.sql',importRelease],['supabase/review/stage7_4_chord_import_verify.readonly.sql',a.verify]]){
  if(process.argv.includes('--check')){if(!readFileSync(path).equals(Buffer.from(data)))throw Error('Stale '+path);}
  else{if(existsSync(path)){if(!readFileSync(path).equals(Buffer.from(data)))throw Error('Refuse overwrite '+path);}else writeFileSync(path,data,{flag:'wx'});}
 }
 console.log(JSON.stringify({candidateSha:a.candidateSha,executionSha:a.releaseSha,identities:a.identities.length,approvedVoicings:0,expectedTotal:181,hostedExecution:false}));
}

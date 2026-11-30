// Review classification and plans only; no DB client, SQL execution or releases.
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
import {parseChord,validateVoicing} from '../shared/music.mjs';
export const canonical=v=>JSON.stringify(v,(_,x)=>x&&typeof x==='object'&&!Array.isArray(x)?Object.fromEntries(Object.keys(x).sort().map(k=>[k,x[k]])):x);
export const sha=v=>createHash('sha256').update(canonical(v)).digest('hex');
export function classify(manifest){
 const identities=new Set(),ids=new Set();const records=[];
 for(const c of manifest.identities){
  if(parseChord(c.name)?.key!==c.key||identities.has(c.key))throw Error('Invalid/duplicate identity');identities.add(c.key);
  const shapes=new Set();
  for(const v of c.voicings){
   const validation=validateVoicing(c.name,v),shape=canonical([v.frets,v.fingers,v.barres]);
   const duplicate=ids.has(v.id)||shapes.has(shape);ids.add(v.id);shapes.add(shape);
   const outside=v.frets.some(f=>f>12||f<-1),rejected=!validation.valid||duplicate||outside;
   records.push({identity:c.name,identity_key:c.key,voicing_id:v.id,source_voicing_id:v.replaces_source_voicing_id??null,voicing_sha256:sha(v),status:rejected?'REJECTED':'NEEDS_REVIEW',reasons:[...(!validation.valid?['THEORY_OR_FINGER_VALIDATION_FAILED']:[]),...(duplicate?['DUPLICATE']:[]),...(outside?['OUTSIDE_APPROVED_IMPORT_RANGE_1_12']:[]),...(!rejected?['PHYSICAL_PLAYABILITY_REVIEW_NOT_SUPPLIED']:[])],pitch_validation:validation.valid,errors:validation.errors,frets:v.frets,fingers:v.fingers,barres:v.barres,positive_fret_span:Math.max(...v.frets)-Math.min(...v.frets.filter(f=>f>0)),human_review:null});
  }
 }
 return {policy:'APPROVED requires a separate recorded physical/fingering review, never inferred from MIDI or a hosted save. REJECTED is scoped to this 1–12 import, not a claim the original chord is unplayable.',identities:identities.size,counts:Object.fromEntries(['APPROVED','NEEDS_REVIEW','REJECTED'].map(s=>[s,records.filter(r=>r.status===s).length])),records};
}
export function buildPlan(snapshot,manifest,review){
 const byKey=new Map();for(const {row}of snapshot.chords){const key=parseChord(row.name)?.key;if(!key||byKey.has(key))throw Error('Ambiguous hosted identities; stop');byKey.set(key,row);}
 const approved=new Map(review.records.filter(r=>r.status==='APPROVED').map(r=>[r.voicing_id,r]));
 const known=new Map(manifest.identities.flatMap(c=>c.voicings.map(v=>[v.id,{identity:c,v}])));
 for(const r of approved.values()){
  const entry=known.get(r.voicing_id);
  if(!entry||entry.identity.key!==r.identity_key||!validateVoicing(entry.identity.name,entry.v).valid||entry.v.frets.some(f=>f>12))throw Error('Approved entry is not a valid manifest voicing');
  if(!r.human_review?.reviewer||!['PLAYED_REVIEW','DOCUMENTED_PHYSICAL_REVIEW'].includes(r.human_review?.method)||!r.human_review?.notes||!r.human_review?.reviewed_at)throw Error('Approval lacks physical review evidence');
 }
 const identityPlan=manifest.identities.map(c=>{
  const existing=byKey.get(c.key),voices=c.voicings.filter(v=>approved.has(v.id));
  for(const v of voices)if(approved.get(v.id).voicing_sha256!==sha(v))throw Error('Review hash does not match voicing');
  return {identity:c.name,key:c.key,existing_id:existing?.id??null,operation:existing?'REUSE_ID_NO_UPDATE':voices.length?'CREATE_ONLY_AFTER_APPROVAL':'DEFER_NO_APPROVED_DEFAULT',approved_voicing_ids:voices.map(v=>v.id)};
 });
 return {mode:'PLAN_ONLY_NOT_EXECUTABLE',hosted_preflight:'BLOCKED_SQL_CATALOG_NOT_VERIFIED',writes_authorized:false,existing_chords_to_preserve:snapshot.chords.map(c=>({id:c.row.id,name:c.row.name,sha256:c.sha256})),approved_voicings:approved.size,eligible_new_identities:identityPlan.filter(c=>c.operation==='CREATE_ONLY_AFTER_APPROVAL').length,reused_identities:identityPlan.filter(c=>c.existing_id).length,deferred_new_identities:identityPlan.filter(c=>c.operation==='DEFER_NO_APPROVED_DEFAULT').length,expected_total_if_all_180_identities_later_approved:new Set([...byKey.keys(),...manifest.identities.map(c=>c.key)]).size,identity_plan:identityPlan,rules:['Never update existing identity/default/notes or delete any data','Resolve enharmonic identity before insert; ambiguous match stops','Skip existing physical shape and deterministic import UUID; never overwrite changed Admin entries','Alias/UUID/unique-default conflict stops and rolls back','Record only inserted IDs from this run; no broad cleanup','Classifying APPROVED does not authorize import or migration']};
}
export function preflightFor(snapshot){
 let sql=readFileSync('supabase/review/stage7_1_2_chord_preflight.readonly.sql','utf8');
 const tooStrict="has_schema_privilege('authenticated','public','USAGE') AND has_schema_privilege('authenticated','auth','USAGE') AND has_function_privilege('authenticated','auth.uid()','EXECUTE') AND has_table_privilege('authenticated','public.user_access','SELECT')";
 const policyReads="has_schema_privilege('authenticated','public','USAGE') AND has_function_privilege('authenticated','auth.uid()','EXECUTE') AND has_column_privilege('authenticated','public.user_access','user_id','SELECT') AND has_column_privilege('authenticated','public.user_access','status','SELECT')";
 if(sql.split(tooStrict).length!==2)throw Error('Auth dependency source marker changed');
 sql=sql.replace(tooStrict,policyReads);
 const old="('baseline_one_C',(SELECT count(*)=1 AND bool_and(name='C') FROM public.chords))";
 if(sql.split(old).length!==2)throw Error('Preflight source marker changed');
 const rows=JSON.stringify(snapshot.chords.map(c=>c.row)).replaceAll("'","''");
 const check=`('baseline_seven_preserved',(SELECT count(*)=7 FROM public.chords) AND (SELECT count(*)=9 FROM information_schema.columns WHERE table_schema='public' AND table_name='chords') AND NOT EXISTS(SELECT 1 FROM public.chords c FULL JOIN jsonb_populate_recordset(NULL::public.chords,'${rows}'::jsonb) e ON c.id=e.id WHERE to_jsonb(c) IS DISTINCT FROM to_jsonb(e)))`;
 return '-- REVIEW READONLY: seven-row baseline captured in stage7_3_hosted_chords.snapshot.json.\n-- Changed Admin data is drift to review, never a reason to restore old rows.\n'+sql.replace(old,check).replace('stage712_chord_preflight','stage73_chord_preflight');
}
export function artifacts(){
 const snapshot=JSON.parse(readFileSync('supabase/review/data/stage7_3_hosted_chords.snapshot.json','utf8'));
 if(snapshot.project!=='tegpwgotenoqisbwigqv'||snapshot.chords.length!==7||snapshot.rows_sha256!==sha(snapshot.chords.map(c=>c.row)))throw Error('Snapshot mismatch');
 for(const c of snapshot.chords)if(c.sha256!==sha(c.row))throw Error('Per-row snapshot mismatch');
 const original=JSON.parse(readFileSync('supabase/review/data/stage7_1_chord_import.json','utf8')),revised=JSON.parse(readFileSync('supabase/review/data/stage7_2_chord_frets12.proposed.json','utf8'));
 const review={snapshot_sha256:snapshot.rows_sha256,source_manifest_sha256:sha(original),revised_manifest_sha256:sha(revised),physical_review_evidence:'NONE_SUPPLIED; references may inform review but are not playing evidence',original:classify(original),revised:classify(revised)};
 const plan=buildPlan(snapshot,revised,review.revised);
 return {snapshot,review,plan,outputs:[['supabase/review/data/stage7_3_voicing_review.json',JSON.stringify(review,null,2)+'\n'],['supabase/review/data/stage7_3_import_plan.json',JSON.stringify(plan,null,2)+'\n'],['supabase/review/stage7_3_chord_preflight.readonly.sql',preflightFor(snapshot)]]};
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url){const a=artifacts();for(const [path,data]of a.outputs){if(process.argv.includes('--check')){if(readFileSync(path,'utf8')!==data)throw Error('Stale '+path);}else writeFileSync(path,data);}console.log(JSON.stringify({original:a.review.original.counts,revised:a.review.revised.counts,plan:a.plan.mode,approved:a.plan.approved_voicings,reuse:a.plan.reused_identities,defer:a.plan.deferred_new_identities,execution_artifacts_created:false}));}

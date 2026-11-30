import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import type {SupabaseClient} from '@supabase/supabase-js';
import {parseChord,validateVoicing,inferBarres} from '../../../shared/music.mjs';
import {ApiError} from '../lib/api-error.js';
import {stage3Error} from '../lib/stage3-error.js';
import {voicingInput} from '../modules/library/library.schemas.js';

const canonical=(value:unknown):string=>JSON.stringify(value,(_k,v)=>v&&typeof v==='object'&&!Array.isArray(v)?Object.fromEntries(Object.keys(v).sort().map(k=>[k,v[k]])):v);
const hash=(v:unknown)=>createHash('sha256').update(canonical(v)).digest('hex');
const missing=(e:any)=>['42P01','42703','PGRST200','PGRST202','PGRST204','PGRST205'].includes(e?.code);
function checked(r:any){if(r.error){if(missing(r.error))throw new ApiError(503,'CHORD_REVIEW_SCHEMA_REQUIRED','Review persistence/publishing requires the separately approved Stage 7.5 schema.');if(r.error.code==='40001')throw new ApiError(409,'REVIEW_VERSION_CONFLICT','Reload this review before saving.');if(r.error.code==='23505')throw new ApiError(409,'VOICING_EXISTS','A matching voicing already exists.');if(r.error.code==='22023')throw new ApiError(409,'INVALID_REVIEW_TRANSITION','Review state does not allow this action.');throw stage3Error(r.error);}return r.data;}
export function reviewValidation(name:string,payload:unknown){
 const shape=voicingInput.safeParse(payload);
 const range=shape.success&&!shape.data.frets.some(f=>f>12)&&shape.data.base_fret<=12;
 const musical=shape.success?validateVoicing(name,{...shape.data,barres:shape.data.barres??inferBarres(shape.data.frets,shape.data.fingers)}):{valid:false,errors:[],notes:[]};
 return {structural:{valid:shape.success&&range,errors:!shape.success?shape.error.issues.map(i=>`${i.path.join('.')}: ${i.message}`):range?[]:['Import review is limited to absolute frets 0–12 (or -1 muted).']},musical,human:{required:true,automatic_approval:false},valid:shape.success&&range&&musical.valid};
}
export class ChordReviewService{
 readonly candidates:any[];
 constructor(){
  const manifest=JSON.parse(readFileSync(new URL('../../../supabase/review/data/stage7_2_chord_frets12.proposed.json',import.meta.url),'utf8'));
  this.candidates=manifest.identities.flatMap((c:any)=>c.voicings.map((v:any)=>({id:v.id,name:c.name,identity:parseChord(c.name),source:{identity_key:c.key,name:c.name,voicing:v},source_hash:hash({identity_key:c.key,name:c.name,voicing:v}),payload:{frets:v.frets,fingers:v.fingers,barres:v.barres,base_fret:v.base_fret,difficulty:v.difficulty,position:v.position,is_default:false,notes:v.notes??''},status:'NEEDS_REVIEW',version:0,human_review:'',audit:[]})));
  if(this.candidates.length!==188||new Set(this.candidates.map(c=>c.id)).size!==188)throw Error('Chord review manifest mismatch');
 }
 async queue(c:SupabaseClient){
  const r=await c.from('chord_voicing_reviews').select('*').limit(1000);
  if(r.error&&!missing(r.error))checked(r);
  const stored=new Map<string,any>((r.data??[]).map((v:any)=>[v.id,v]));
  const voices=await c.from('chord_voicings').select('*').limit(1000),chords=await c.from('chords').select('id,name').limit(500);
  if(voices.error&&!missing(voices.error))checked(voices);if(chords.error)checked(chords);
  const extras=new Map<string,any>();
  for(const voice of [...(voices.data??[]),...(r.data??[]).map((v:any)=>({id:v.id,chord_id:v.chord_id}))]){
   if(this.candidates.some(v=>v.id===voice.id)||extras.has(voice.id))continue;
   const saved=stored.get(voice.id),name=(chords.data??[]).find((chord:any)=>chord.id===voice.chord_id)?.name;if(!name||!parseChord(name))continue;
   const {review_id,is_published,...original}=voice;
   const source=saved?.source??{kind:'EXISTING_ADMIN_VOICING',name,identity_key:parseChord(name)!.key,voicing:original};
   const v=source.voicing;
   extras.set(voice.id,{id:voice.id,name,identity:parseChord(name),source,source_hash:hash(source),payload:{frets:v.frets,fingers:v.fingers,barres:v.barres,base_fret:v.base_fret,difficulty:v.difficulty,position:v.position,is_default:false,notes:v.notes??''},status:'NEEDS_REVIEW',version:0,human_review:'',audit:[]});
  }
  const rows=[...this.candidates,...extras.values()].map(candidate=>{const saved=stored.get(candidate.id);if(saved&&saved.source_hash!==candidate.source_hash)throw new ApiError(409,'REVIEW_SOURCE_DRIFT','Manifest changed; existing review must be reconciled.');const row={...candidate,...saved};return {...row,validation:reviewValidation(candidate.name,row.payload)};});
  return {candidates:rows,manifest_count:this.candidates.length,existing_admin_count:extras.size,persistence_available:!r.error,counts:Object.fromEntries(['NEEDS_REVIEW','APPROVED','REJECTED','PUBLISHED'].map(s=>[s,rows.filter(r=>r.status===s).length]))};
 }
 async action(c:SupabaseClient,actor:string,id:string,input:any){
  const queue=await this.queue(c);
  if(!queue.persistence_available)throw new ApiError(503,'CHORD_REVIEW_SCHEMA_REQUIRED','Review persistence is awaiting separate schema approval.');
  const current=queue.candidates.find(v=>v.id===id);
  if(!current)throw new ApiError(404,'REVIEW_NOT_FOUND','Candidate not found.');
  const candidate=current;
  if(current.version!==input.version)throw new ApiError(409,'REVIEW_VERSION_CONFLICT','Reload this review before saving.');
  const payload=input.action==='save'?input.payload:current.payload;
  if(!payload)throw new ApiError(422,'VALIDATION_ERROR','Edited payload is required.');
  // Saving a draft may retain musical errors; approval and publication may not.
  const validation=reviewValidation(candidate.name,payload);
  if(!validation.structural.valid||(['approve','publish','default'].includes(input.action)&&!validation.valid))throw new ApiError(422,'INVALID_VOICING','Resolve structural/musical validation errors before this action.');
  if(input.action==='approve'&&(!input.human_confirmed||input.human_review.trim().length<10))throw new ApiError(422,'HUMAN_REVIEW_REQUIRED','Record a physical fingering/playability review before approval.');
  const chords=checked(await c.from('chords').select('id,name').limit(500));
  const matches=chords.filter((v:any)=>parseChord(v.name)?.key===candidate.identity.key);
  if(matches.length!==1)throw new ApiError(409,'REVIEW_IDENTITY_AMBIGUOUS','Exactly one existing chord must match this candidate.');
  const normalized={...voicingInput.parse(payload),barres:payload.barres??inferBarres(payload.frets,payload.fingers),is_default:false};
  return checked(await c.rpc('stage75_review_voicing',{p_action:input.action,p_id:id,p_chord_id:matches[0].id,p_expected_version:input.version,p_actor:actor,p_source:candidate.source,p_source_hash:candidate.source_hash,p_payload:normalized,p_human_review:input.human_review??'',p_default:input.set_default===true}));
 }
}

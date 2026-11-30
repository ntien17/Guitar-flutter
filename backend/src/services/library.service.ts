import type { SupabaseClient } from '@supabase/supabase-js';
import { parseChord, parseSong, normalizeSearch, inferBarres, validateVoicing,sharpNotes,flatNotes } from '../../../shared/music.mjs';
import { ApiError } from '../lib/api-error.js';
import { stage3Error } from '../lib/stage3-error.js';
import type { SongInput, SongsQuery, ChordsQuery } from '../modules/library/library.schemas.js';
import {readFileSync} from 'node:fs';
const legacyDefaults=JSON.parse(readFileSync(new URL('../../../supabase/review/data/stage7_3_hosted_chords.snapshot.json',import.meta.url),'utf8')).chords.map((c:any)=>c.row);
const verifiedLegacy=(row:any)=>legacyDefaults.some((r:any)=>parseChord(r.name)?.key===parseChord(row.name)?.key&&JSON.stringify(r.positions)===JSON.stringify(row.positions)&&JSON.stringify(r.fingers)===JSON.stringify(row.fingers)&&(r.base_fret??1)===(row.base_fret??1));

function checked(r:any):any {
  if(r.error){
    if(r.error.code==='42501'&&/review/i.test(r.error.message??''))throw new ApiError(409,'CHORD_REVIEW_REQUIRED','Use the review queue for reviewed or default diagrams.');
    if(r.error.code==='P0002')throw new ApiError(404,'NOT_FOUND','Library item not found.');
    if(['42P01','42703','PGRST200','PGRST202','PGRST204','PGRST205'].includes(r.error.code))throw new ApiError(503,'LIBRARY_SCHEMA_UNAVAILABLE','Stage 7 library schema is awaiting approval.');
    throw stage3Error(r.error);
  }
  return r.data;
}
export class LibraryService {
  async chords(c:SupabaseClient,query:ChordsQuery={},admin=false){
    const columns='id,name,level,positions,fingers,base_fret';
    const r=await c.from('chords').select(`${columns},chord_voicings(count)`).order('name').limit(500);
    const rows=r.error&&['42P01','PGRST200','PGRST205'].includes(r.error.code)
      ?checked(await c.from('chords').select(columns).order('name').limit(500)).map((row:any)=>({...row,voicing_count:null}))
      :checked(r).map((row:any)=>{const {chord_voicings,...legacy}=row;return{...legacy,voicing_count:chord_voicings?.[0]?.count??null};});
    if(!admin)for(const row of rows)if(Array.isArray(row.positions)&&!verifiedLegacy(row)){row.positions=[];row.fingers=[];row.base_fret=1;}
    const withoutDefault=rows.filter((row:any)=>Array.isArray(row.positions)&&row.positions.length===0&&row.voicing_count>0);
    const needingVoices=admin?withoutDefault:rows.filter((row:any)=>Array.isArray(row.positions)&&row.voicing_count>0);
    if(needingVoices.length){
      const voices=checked(await c.from('chord_voicings').select('*').in('chord_id',needingVoices.map((row:any)=>row.id)).order('is_default',{ascending:false}).order('position').limit(1000));
      if(!admin)for(const row of needingVoices)row.voicing_count=voices.filter((v:any)=>v.chord_id===row.id&&v.is_published===true&&validateVoicing(row.name,v).valid).length;
      for(const row of withoutDefault){const preview=voices.find((v:any)=>v.chord_id===row.id&&(admin||v.is_published===true)&&validateVoicing(row.name,v).valid);if(preview)row.preview_voicing=preview;}
    }
    let aliasIds=new Set<string>();
    if(query.q){
      const aliases=await c.from('chord_aliases').select('alias,chord_id').limit(1000);
      if(aliases.error&&!['42P01','PGRST205'].includes(aliases.error.code))checked(aliases);
      aliasIds=new Set((aliases.data??[]).filter((v:any)=>normalizeSearch(v.alias).includes(normalizeSearch(query.q!))).map((v:any)=>v.chord_id));
    }
    return rows.filter((row:any)=>{const identity=parseChord(row.name);return (
      (query.root===undefined||identity?.root===query.root)&&
      (query.quality===undefined||identity?.quality===query.quality)&&
      (!query.q||normalizeSearch(row.name).includes(normalizeSearch(query.q))||identity?.key===parseChord(query.q)?.key||aliasIds.has(row.id)));});
  }
  async chord(c:SupabaseClient,id:string,admin=false){
    const row=checked(await c.from('chords').select('id,name,level,positions,fingers,base_fret').eq('id',id).maybeSingle());
    if(!row)throw new ApiError(404,'CHORD_NOT_FOUND','Chord not found.');
    const r=await c.from('chord_voicings').select('*').eq('chord_id',id).order('is_default',{ascending:false}).order('position');
    const missing=r.error&&['42P01','PGRST205'].includes(r.error.code);
    const voices=(missing?[]:checked(r)).filter((v:any)=>admin||v.is_published===true);
    if(!admin&&!verifiedLegacy(row)){row.positions=[];row.fingers=[];row.base_fret=1;}
    const legacy={id:`legacy:${id}`,chord_id:id,frets:row.positions,fingers:row.fingers,base_fret:row.base_fret??1,barres:inferBarres(row.positions,row.fingers),difficulty:row.level,position:0,is_default:true,notes:'Legacy default'};
    return {...row,identity:parseChord(row.name),extensions_available:!missing,
      voicings:(voices.some((v:any)=>v.is_default)||!validateVoicing(row.name,legacy).valid?voices:[legacy,...voices]).map((v:any)=>({...v,validation:validateVoicing(row.name,v)}))};
  }
  async saveChord(c:SupabaseClient,body:any,id?:string){
    const identity=parseChord(body.name);
    if(!identity)throw new ApiError(422,'INVALID_VOICING','Unsupported chord identity.');
    const existing=checked(await c.from('chords').select('id,name').limit(1000));
    if(existing.some((row:any)=>row.id!==id&&parseChord(row.name)?.key===identity.key))throw new ApiError(409,'CHORD_EXISTS','This chord or its enharmonic equivalent already exists.');
    body={...body,name:sharpNotes[identity.root]+identity.quality+(identity.bass===null?'':'/'+sharpNotes[identity.bass])};
    if(id){
      const previous=await this.chord(c,id,true);
      if(previous.voicings.some((v:any)=>!v.id.startsWith('legacy:')&&v.is_default))throw new ApiError(409,'CHORD_DEFAULT_MANAGED','Update the normalized default through the voicing endpoint.');
      if(previous.voicings.some((v:any)=>!v.id.startsWith('legacy:')&&!validateVoicing(body.name,v).valid))throw new ApiError(422,'INVALID_VOICING','Renaming would invalidate an existing voicing.');
    }
    const r=id?await c.from('chords').update(body).eq('id',id).select().maybeSingle():await c.from('chords').insert(body).select().single();
    if(r.error?.code==='23505')throw new ApiError(409,'CHORD_EXISTS','Chord already exists.');
    const row=checked(r);if(!row)throw new ApiError(404,'CHORD_NOT_FOUND','Chord not found.');return row;
  }
  async saveVoicing(c:SupabaseClient,chordId:string,body:any,id?:string){
    const chord=checked(await c.from('chords').select('name').eq('id',chordId).maybeSingle());
    if(!chord)throw new ApiError(404,'CHORD_NOT_FOUND','Chord not found.');
    const result=validateVoicing(chord.name,body);
    if(!result.valid)throw new ApiError(422,'INVALID_VOICING','Chord notes/fingers/barre do not match.');
    const existing=await c.from('chord_voicings').select('id,frets,fingers').eq('chord_id',chordId).limit(1000);
    if(existing.error&&!['42P01','PGRST205'].includes(existing.error.code))checked(existing);
    if((existing.data??[]).some((row:any)=>row.id!==id&&JSON.stringify(row.frets)===JSON.stringify(body.frets)&&JSON.stringify(row.fingers)===JSON.stringify(body.fingers))){
      throw new ApiError(409,'VOICING_EXISTS','A matching voicing already exists.');
    }
    const rpc=await c.rpc('stage70_save_voicing',{p_id:id??null,p_chord_id:chordId,p_data:{...body,barres:body.barres??inferBarres(body.frets,body.fingers)}});
    if(rpc.error?.code==='23505')throw new ApiError(409,'VOICING_EXISTS','A matching voicing already exists.');
    return checked(rpc);
  }
  async deleteVoicing(c:SupabaseClient,chordId:string,id:string){
    // Atomic predicate also protects a voice promoted to default after the UI loaded.
    const r=await c.from('chord_voicings').delete().eq('id',id).eq('chord_id',chordId).eq('is_default',false).select('id').maybeSingle();
    if(r.error?.code==='23503')throw new ApiError(409,'VOICING_IN_USE','This voicing is referenced and cannot be deleted.');
    const row=checked(r);
    if(!row){
      const existing=checked(await c.from('chord_voicings').select('id,is_default').eq('id',id).eq('chord_id',chordId).maybeSingle());
      if(existing?.is_default)throw new ApiError(409,'DEFAULT_VOICING_IN_USE','Choose another default before deleting this voicing.');
      throw new ApiError(404,'VOICING_NOT_FOUND','Voicing not found.');
    }
    return row;
  }
  async taxonomy(c:SupabaseClient,table:'genres'|'rhythms',admin=false){
    let q=c.from(table).select('id,name,slug,active').order('name');if(!admin)q=q.eq('active',true);return checked(await q.limit(200));
  }
  async saveTaxonomy(c:SupabaseClient,table:'genres'|'rhythms',body:any,id?:string){
    const values={...body,slug:normalizeSearch(body.name).replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'')};
    if(!values.slug)throw new ApiError(422,'VALIDATION_ERROR','Name needs a searchable slug.');
    return checked(id?await c.from(table).update(values).eq('id',id).select().single():await c.from(table).insert(values).select().single());
  }
  async songs(c:SupabaseClient,query:SongsQuery,admin=false){
    const select=query.genre_id?'*,song_genres!inner(genre_id,genres(id,name)),rhythms(id,name)':'*,song_genres(genre_id,genres(id,name)),rhythms(id,name)';
    let q=c.from('songs').select(select,{count:'exact'});
    if(!admin)q=q.eq('status','published');else if(query.status)q=q.eq('status',query.status);
    if(query.q)q=q.ilike('search_document',`%${normalizeSearch(query.q).replace(/[%_\\]/g,'\\$&')}%`);
    if(query.genre_id)q=q.eq('song_genres.genre_id',query.genre_id);
    if(query.rhythm_id)q=q.eq('rhythm_id',query.rhythm_id);
    if(query.key){const key=parseChord(query.key)!;q=q.in('arrangement_key',[...new Set([sharpNotes[key.root]+key.quality,flatNotes[key.root]+key.quality])]);}
    if(query.difficulty)q=q.eq('difficulty',query.difficulty);
    if(query.chords){const keys=query.chords.split(',').map(v=>parseChord(v)?.key);if(keys.some(v=>!v))throw new ApiError(422,'VALIDATION_ERROR','Invalid chord filter.');q=q.contains('chord_keys',keys as string[]);}
    q=q.order(query.sort==='updated'?'updated_at':'title',{ascending:query.sort!=='updated'}).order('id');
    const r=await q.range((query.page-1)*query.page_size,query.page*query.page_size-1);
    return {data:checked(r),meta:{page:query.page,page_size:query.page_size,total:r.count??0}};
  }
  async song(c:SupabaseClient,id:string,admin=false){
    let q=c.from('songs').select('*,song_genres(genre_id,genres(id,name)),rhythms(id,name),song_voicings(voicing_id)').eq('id',id);
    if(!admin)q=q.eq('status','published');
    const row=checked(await q.maybeSingle());if(!row)throw new ApiError(404,'SONG_NOT_FOUND','Song not found or unpublished.');
    return {...row,genre_ids:(row.song_genres??[]).map((g:any)=>g.genre_id),voicing_ids:(row.song_voicings??[]).map((v:any)=>v.voicing_id)};
  }
  async saveSong(c:SupabaseClient,body:SongInput,id?:string,publish=false){
    const document=parseSong(body.content_raw);
    if(document.errors.length)throw new ApiError(422,'SONG_CONTENT_INVALID','Invalid chord token.');
    if(publish&&body.content_rights_status==='unknown')throw new ApiError(422,'SONG_RIGHTS_REQUIRED','Confirm content rights before publish.');
    const chordKeys=document.chords.map(n=>parseChord(n)!.key);
    if(body.voicing_ids.length){
      const rows=checked(await c.from('chord_voicings').select('id,chords(name)').in('id',body.voicing_ids));
      if(rows.length!==new Set(body.voicing_ids).size||rows.some((r:any)=>!chordKeys.includes(parseChord(r.chords.name)?.key??'')))throw new ApiError(422,'INVALID_VOICING','Voicing must belong to a song chord.');
    }
    const row=checked(await c.rpc('stage70_save_song',{p_id:id??null,p_data:{...body,chords_used:document.chords,chord_keys:chordKeys},p_publish:publish}));
    return this.song(c,row.id,true);
  }
  async status(c:SupabaseClient,id:string,status:'draft'|'archived'){
    const row=checked(await c.from('songs').update({status}).eq('id',id).select('id').maybeSingle());
    if(!row)throw new ApiError(404,'SONG_NOT_FOUND','Song not found.');return this.song(c,id,true);
  }
}

// Fixed Development target. GET only; no RPC invocation or hosted write.
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import dotenv from 'dotenv';
import {parseChord,validateVoicing} from '../../shared/music.mjs';
const env=dotenv.parse(readFileSync(new URL('../.env',import.meta.url)));
const project='tegpwgotenoqisbwigqv';
if(new URL(env.SUPABASE_URL).hostname!==project+'.supabase.co'||!env.SUPABASE_ADMIN_KEY)throw Error('Development read configuration unavailable');
const headers={apikey:env.SUPABASE_ADMIN_KEY,Authorization:`Bearer ${env.SUPABASE_ADMIN_KEY}`,Prefer:'count=exact'};
async function get(path){const r=await fetch(`${env.SUPABASE_URL}/rest/v1/${path}`,{method:'GET',headers,signal:AbortSignal.timeout(15000)});const data=await r.json();return{http:r.status,code:data?.code,count:r.headers.get('content-range')?.split('/')[1]??null,data};}
const canonical=v=>JSON.stringify(v,(_,x)=>x&&typeof x==='object'&&!Array.isArray(x)?Object.fromEntries(Object.keys(x).sort().map(k=>[k,x[k]])):x);
try{
 const schema=await get(''),rows=await get('chords?select=id,name,level,positions,fingers,base_fret,audio_url,image_url,alternative_chords&order=id&limit=1000'),voices=await get('chord_voicings?select=id&limit=1'),aliases=await get('chord_aliases?select=alias&limit=1');
 if(rows.http!==200||rows.count!=='7'||rows.data.length!==7)throw Error('Reported seven-chord baseline changed');
 const expected=['Am','C','D','Em','F','G','G/B'].sort();
 if(JSON.stringify(rows.data.map(c=>c.name).sort())!==JSON.stringify(expected))throw Error('Unexpected chord names');
 const snapshot={project,captured_at:new Date().toISOString(),method:'GET_ONLY',sql_catalog_verified:false,
  schema:{columns:Object.keys(schema.data?.definitions?.chords?.properties??{}),voicings:{http:voices.http,code:voices.code??null,count:voices.http===200?voices.count:null},aliases:{http:aliases.http,code:aliases.code??null,count:aliases.http===200?aliases.count:null},rpc_exposed:!!schema.data?.paths?.['/rpc/stage70_save_voicing']},
  chords:rows.data.map(row=>({row,identity_key:parseChord(row.name)?.key??null,default_validation:validateVoicing(row.name,{...row,frets:row.positions,base_fret:row.base_fret??1}),sha256:createHash('sha256').update(canonical(row)).digest('hex')})),
  rows_sha256:createHash('sha256').update(canonical(rows.data)).digest('hex')};
 const path=new URL('../../supabase/review/data/stage7_3_hosted_chords.snapshot.json',import.meta.url);
 writeFileSync(path,JSON.stringify(snapshot,null,2)+'\n',{flag:'wx'});
 console.log(JSON.stringify({project,readonly:true,count:rows.data.length,all_defaults_valid:snapshot.chords.every(c=>c.default_validation.valid),schema:snapshot.schema,rows_sha256:snapshot.rows_sha256,sql_catalog_verified:false},null,2));
}catch(e){console.error('Readonly capture BLOCKED: '+(e?.code==='EEXIST'?'existing evidence was not overwritten':'connection or baseline could not be verified')+'. No hosted writes attempted.');process.exitCode=1;}

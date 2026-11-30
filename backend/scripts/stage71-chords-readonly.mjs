// GET only. Never invokes RPC, logs keys or writes to hosted Development.
import {readFileSync} from 'node:fs';
import dotenv from 'dotenv';
import {parseChord,validateVoicing} from '../../shared/music.mjs';
const env=dotenv.parse(readFileSync(new URL('../.env',import.meta.url)));
const target='tegpwgotenoqisbwigqv.supabase.co';
if(new URL(env.SUPABASE_URL).hostname!==target)throw Error('Unexpected project; stopped');
if(!env.SUPABASE_ADMIN_KEY)throw Error('Backend read credential unavailable');
const headers={apikey:env.SUPABASE_ADMIN_KEY,Authorization:`Bearer ${env.SUPABASE_ADMIN_KEY}`,Prefer:'count=exact'};
async function get(path){
 const r=await fetch(`${env.SUPABASE_URL}/rest/v1/${path}`,{method:'GET',headers,signal:AbortSignal.timeout(15000)});
 const body=await r.json();return {status:r.status,code:body?.code,range:r.headers.get('content-range'),body};
}
try{
 const schema=await get('');
 const chords=await get('chords?select=id,name,level,positions,fingers,base_fret&limit=1000');
 const voices=await get('chord_voicings?select=id&limit=1');
 const result={project:target,readonly:true,configuredGates:{read:env.STAGE3_READ_ENABLED==='true',write:env.STAGE3_WRITE_ENABLED==='true',mvp:env.MVP_SCHEMA_APPROVED==='true'},
  chords:{http:chords.status,code:chords.code,count:chords.range?.split('/')[1]??null,columns:Object.keys(schema.body?.definitions?.chords?.properties??{}),names:chords.status===200?chords.body.map(c=>c.name):[],invalidDefaults:chords.status===200?chords.body.filter(c=>!validateVoicing(c.name,{...c,frets:c.positions,base_fret:c.base_fret??1}).valid).map(c=>c.name):[],distinctIdentityCount:chords.status===200?new Set(chords.body.map(c=>parseChord(c.name)?.key??c.name)).size:null},
  voicings:{http:voices.status,code:voices.code,count:voices.status===200?voices.range?.split('/')[1]??null:null},
  rpcExposed:!!schema.body?.paths?.['/rpc/stage70_save_voicing'],
  sqlCatalogVerified:false};
 console.log(JSON.stringify(result,null,2));
}catch{console.error('Readonly Development probe unavailable; no writes attempted.');process.exitCode=1;}

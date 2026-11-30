// GET-only library diagnostics. No schema writes, RPC calls or credential output.
import {readFileSync} from 'node:fs';import dotenv from 'dotenv';import {createHash} from 'node:crypto';
const env=dotenv.parse(readFileSync(new URL('../.env',import.meta.url))),target='tegpwgotenoqisbwigqv.supabase.co';
if(new URL(env.SUPABASE_URL).hostname!==target)throw Error('Wrong project');
const headers={apikey:env.SUPABASE_ADMIN_KEY,Authorization:`Bearer ${env.SUPABASE_ADMIN_KEY}`};
const get=async path=>{const r=await fetch(`${env.SUPABASE_URL}/rest/v1/${path}`,{headers,signal:AbortSignal.timeout(15000)});return{http:r.status,data:await r.json()};};
const canonical=v=>JSON.stringify(v,(_k,x)=>x&&typeof x==='object'&&!Array.isArray(x)?Object.fromEntries(Object.keys(x).sort().map(k=>[k,x[k]])):x);
try{
 const chords=await get('chords?select=*&limit=500'),voices=await get('chord_voicings?select=*&limit=1000'),reviews=await get('chord_voicing_reviews?select=id&limit=0');
 const baseline=JSON.parse(readFileSync(new URL('../../supabase/review/data/stage7_3_hosted_chords.snapshot.json',import.meta.url))).chords.map(c=>c.row);
 console.log(JSON.stringify({project:target,readonly:true,chord_count:Array.isArray(chords.data)?chords.data.length:null,seven_unchanged:chords.http===200&&baseline.every(r=>canonical(chords.data.find(c=>c.id===r.id))===canonical(r)),voicings:voices.http===200?voices.data:{http:voices.http,code:voices.data.code},review_table:{http:reviews.http,code:reviews.data.code},voices_sha256:voices.http===200?createHash('sha256').update(canonical(voices.data)).digest('hex'):null},null,2));
}catch{console.error('Readonly probe unavailable; no writes attempted.');process.exitCode=1;}

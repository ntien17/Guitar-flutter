// Test-only transports/identities. These tests are NOT hosted acceptance.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {runAcceptance,validateTarget} from './stage55-acceptance.mjs';
const lid='55555555-5555-4555-8555-555555555555',bid='66666666-6666-4666-8666-666666666666';
const ids={A:'11111111-1111-4111-8111-111111111111',B:'22222222-2222-4222-8222-222222222222',C:'33333333-3333-4333-8333-333333333333'};
function fixture(){
  const c={supabaseUrl:'https://tegpwgotenoqisbwigqv.supabase.co',publicKey:'sb_publishable_fixture',apiBase:'http://127.0.0.1:3000',
    lessonId:lid,practiceBlockId:bid,allowWrites:true,accounts:Object.fromEntries(['A','B','C'].map(l=>[l,{email:l,password:'fixture-password',id:ids[l]}]))};
  const progress=new Map(),practice=new Map(),calls=[];
  const auth=async email=>({id:ids[email],token:`fixture-token-${email}`});
  const fetcher=async(url,init)=>{
    const u=new URL(url),path=u.pathname,who=init.headers.Authorization.slice(-1),uid=ids[who];
    const body=init.body?JSON.parse(init.body):{};
    calls.push({path,method:init.method,who});
    const json=(data,status=200,code)=>new Response(JSON.stringify(code?{error:{code}}:{data}),{status,headers:{'Content-Type':'application/json'}});
    if(who==='C')return json(null,403,'ACCOUNT_BLOCKED');
    if(path.endsWith('/auth/me'))return json({id:uid,role:'user',accountStatus:'active'});
    if(path===`/api/v1/lessons/${lid}`)return json({content:{blocks:[{id:bid,type:'practice',data:{chords:['C','G']}},{type:'quiz',data:{question:'Question',options:[]}}]}});
    if(path.endsWith('/summary'))return json({completed_lessons:0,in_progress_lessons:progress.has(uid)?1:0,total_learning_ms:progress.get(uid)?.total_learning_ms??0,
      practice_sessions:[...practice.values()].filter(r=>r.user_id===uid).length,total_practice_ms:0});
    if(path.endsWith('/clock'))return json({operation_id:body.operation_id,clock_started:true});
    if(path===`/api/v1/progress/lessons/${lid}`&&init.method==='PUT'){
      if(body.user_id)return json(null,422,'VALIDATION_ERROR');
      if([...progress.values()].some(r=>r.operation_id===body.operation_id&&r.user_id!==uid))return json(null,409,'PROGRESS_CONFLICT');
      if(!progress.has(uid))progress.set(uid,{...body,user_id:uid,lesson_id:lid,revision:1,credited_ms:1000,total_learning_ms:1000});
      return json(progress.get(uid));
    }
    if(path.includes('/progress/lessons'))return json(progress.has(uid)?[progress.get(uid)]:[]);
    if(path.endsWith('/practice-sessions')){
      if(init.method==='POST'){
        if(!practice.has(body.operation_id))practice.set(body.operation_id,{...body,id:body.operation_id,user_id:uid,credited_ms:0});
        return json(practice.get(body.operation_id));
      }
      return json([...practice.values()].filter(r=>r.user_id===uid));
    }
    if(path.endsWith('/daily'))return json(Array.from({length:7},(_,i)=>({date:`2026-11-${String(10+i).padStart(2,'0')}`,total_learning_ms:i===6?(progress.get(uid)?.total_learning_ms??0):0,total_practice_ms:0,practice_sessions:i===6?[...practice.values()].filter(r=>r.user_id===uid).length:0})));
    throw Error('Unexpected mock route');
  };
  return {c,ports:{auth,fetcher,sleep:async()=>{}},progress,practice,calls};
}
test('Script exercises all ten scenarios, receipts/idempotency and A/B isolation without leaking credentials',async()=>{
  const f=fixture(),r=await runAcceptance(f.c,f.ports);
  assert.deepEqual(r.counts,{PASS:10,FAIL:0,BLOCKED:0});
  assert.equal(f.practice.size,1);assert.equal(f.progress.size,1);
  const serialized=JSON.stringify(r);assert.ok(!serialized.includes('fixture-password')&&!serialized.includes('fixture-token'));
  assert.equal(r.cleanup,'VERIFY_ATTEMPTED_IDS_NO_SAFE_DELETE_API');
});
test('Missing credentials produce BLOCKED, zero network and zero writes',async()=>{
  const f=fixture();f.c.accounts={};const r=await runAcceptance(f.c,f.ports);
  assert.equal(r.counts.BLOCKED,10);assert.equal(r.counts.FAIL,0);assert.equal(f.calls.length,0);
});
test('Rejects other projects, non-local backend and privileged public-key substitutions before Auth',()=>{
  const f=fixture();for(const patch of [{supabaseUrl:'https://other.supabase.co'},
    {apiBase:'https://example.invalid'},{publicKey:'sb_secret_forbidden'},
    {supabaseUrl:'https://tegpwgotenoqisbwigqv.supabase.co?x=1'}])assert.throws(()=>validateTarget({...f.c,...patch}));
});
test('Missing/invalid fixture and disabled write consent never mutate data',async()=>{
  for(const patch of [{lessonId:undefined},{practiceBlockId:'bad'}, {allowWrites:false}]){
    const f=fixture(),r=await runAcceptance({...f.c,...patch},f.ports);
    assert.equal(r.scenarios.save_lesson_progress.status,'BLOCKED');assert.equal(f.practice.size,0);assert.equal(f.progress.size,0);
  }
});
test('Existing progress is preserved instead of overwritten',async()=>{
  const f=fixture();f.progress.set(ids.A,{user_id:ids.A,completed_block_ids:[],total_learning_ms:5000});
  const r=await runAcceptance(f.c,f.ports);assert.equal(r.scenarios.save_lesson_progress.status,'BLOCKED');
  assert.equal(f.progress.get(ids.A).total_learning_ms,5000);assert.equal(f.practice.size,0);
});
test('Auth rejection for C is not falsely counted as blocked-JWT acceptance',async()=>{
  const f=fixture(),auth=f.ports.auth;f.ports.auth=async(e,p)=>{if(e==='C')throw Error('No session');return auth(e,p);};
  const r=await runAcceptance(f.c,f.ports);assert.equal(r.scenarios.blocked_user.status,'BLOCKED');assert.equal(f.practice.size,0);
});
test('503 is BLOCKED and a failed first write cannot yield a retry PASS',async()=>{
  const f=fixture(),fetcher=f.ports.fetcher;
  f.ports.fetcher=async(u,i)=>i.method==='PUT'?new Response(JSON.stringify({error:{code:'MVP_SCHEMA_UNAVAILABLE'}}),{status:503}):fetcher(u,i);
  const r=await runAcceptance(f.c,f.ports);assert.equal(r.scenarios.save_lesson_progress.status,'BLOCKED');assert.equal(r.scenarios.uuid_retry.status,'BLOCKED');
});

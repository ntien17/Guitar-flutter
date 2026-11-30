// HTTP mock transport only. SQL integrity is tested separately in disposable PG17.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import {createApp} from '../src/app.js';
import {createMockSupabase,mockToken,mockIds} from '../src/testing/mock-supabase.js';
import {SupabaseClientFactory} from '../src/lib/supabase.js';
import {practiceResult} from '../src/modules/mvp/progress.schemas.js';
const op='77777777-7777-4777-8777-777777777777';
async function setup(overrides:NodeJS.ProcessEnv={}) {
  const f=await createMockSupabase({MVP_SCHEMA_APPROVED:'true',...overrides});
  const calls:Record<string,any>[]=[];
  let failure='';
  const clients=new SupabaseClientFactory(f.config,async(input,init)=>{
    if(new URL(String(input)).pathname.endsWith('/rpc/stage54_progress')) {
      const body=JSON.parse(String(init?.body)); calls.push(body);
      const status=failure?400:200;
      return new Response(JSON.stringify(failure?{code:failure,message:'PRIVATE INTERNAL'}:
        body.p_action==='summary'?{completed_lessons:1}:body.p_action==='lessons'?[]:{credited_ms:0}),
        {status,headers:{'Content-Type':'application/json'}});
    }
    return f.transport(input,init);
  });
  return {...f,app:createApp(f.config,{clients}),calls,fail:(code:string)=>{failure=code;}};
}
const bearer={type:'bearer' as const};
test('Progress routes reject missing, rejected and blocked JWT before RPC',async()=>{
  const f=await setup();
  for(const token of [null,'invalid',mockToken('blocked')]) {
    let r=request(f.app).get('/api/v1/progress/summary');
    if(token) r=r.auth(token,bearer);
    await r.expect(token===mockToken('blocked')?403:401);
  }
  assert.equal(f.calls.length,0);
});
test('Progress uses verified per-request user; frontend cannot choose owner or totals',async()=>{
  const f=await setup();
  await Promise.all([request(f.app).get('/api/v1/progress/summary').auth(mockToken('user'),bearer).expect(200),
    request(f.app).get('/api/v1/progress/summary').auth(mockToken('admin'),bearer).expect(200)]);
  assert.deepEqual(new Set(f.calls.map(c=>c.p_user_id)),new Set([mockIds.user,mockIds.admin]));
  await request(f.app).put(`/api/v1/progress/lessons/${f.lessonId}`).auth(mockToken('user'),bearer)
    .send({operation_id:op,completed_block_ids:[],elapsed_ms:0,user_id:mockIds.admin}).expect(422);
  await request(f.app).get('/api/v1/progress/daily?days=31').auth(mockToken('user'),bearer).expect(422);
  await request(f.app).get('/api/v1/progress/practice-sessions?page_size=100').auth(mockToken('user'),bearer).expect(422);
});
test('Progress PATCH legacy remains separate; new PUT and clock honor MVP write gate',async()=>{
  const f=await setup({MVP_SCHEMA_APPROVED:'false'});
  await request(f.app).put(`/api/v1/progress/lessons/${f.lessonId}`).auth(mockToken('user'),bearer)
    .send({operation_id:op,completed_block_ids:[],elapsed_ms:0}).expect(503);
  await request(f.app).post('/api/v1/progress/clock').auth(mockToken('user'),bearer)
    .send({operation_id:op,kind:'lesson',lesson_id:f.lessonId}).expect(503);
  assert.equal(f.calls.length,0);
});
test('Progress maps schema unavailable, account, validation and conflict without leaking database errors',async()=>{
  const f=await setup();
  for(const [code,status] of [['PGRST202',503],['42501',503],['P5403',403],['22023',422],['23505',409]] as const) {
    f.fail(code);
    const r=await request(f.app).get('/api/v1/progress/summary').auth(mockToken('user'),bearer).expect(status);
    assert.ok(r.body.requestId); assert.ok(!JSON.stringify(r.body).includes('PRIVATE'));
  }
});
test('Manual practice validates tempo, counts, elapsed and lesson/block pairing',()=>{
  const value={operation_id:op,lesson_id:null,practice_block_id:null,chord_sequence:['C','G'],bpm:120,beats_per_chord:4,
    elapsed_ms:10000,expected_changes:5,successful_changes:3,missed_changes:2,confirmation:'manual'};
  assert.equal(practiceResult.safeParse(value).success,true);
  assert.equal(practiceResult.safeParse({...value,bpm:60,expected_changes:8,successful_changes:6,missed_changes:2}).success,true);
  for(const patch of [{elapsed_ms:-1},{bpm:999},{missed_changes:3},{expected_changes:99},
    {practice_block_id:op},{confirmation:'audio'},{user_id:op}]) assert.equal(practiceResult.safeParse({...value,...patch}).success,false);
});

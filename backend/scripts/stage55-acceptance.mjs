import {createClient} from '@supabase/supabase-js';
import dotenv from 'dotenv';
import {readFileSync,existsSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {randomUUID} from 'node:crypto';
import {resolve} from 'node:path';

const names=['summary','lesson_progress','clock','save_lesson_progress','save_practice_session',
  'practice_history','daily_statistics','uuid_retry','isolation_A_B','blocked_user'];
class Check extends Error { constructor(status,reason){super(reason);this.status=status;} }
const requireCheck=(ok,reason)=>{if(!ok)throw new Check('FAIL',reason);};
const uuid=v=>typeof v==='string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(v);

export function validateTarget(c){
  const u=new URL(c.supabaseUrl),api=new URL(c.apiBase);
  if(u.origin!=='https://tegpwgotenoqisbwigqv.supabase.co' || u.pathname!=='/' || u.search || u.hash || u.username || u.password)
    throw new Check('BLOCKED','DEVELOPMENT_TARGET_REQUIRED');
  if(!['localhost','127.0.0.1','[::1]'].includes(api.hostname) || !['http:','https:'].includes(api.protocol)
    || api.username || api.password || api.search || api.hash || api.pathname!=='/')
    throw new Check('BLOCKED','LOCAL_DEVELOPMENT_BACKEND_REQUIRED');
  const key=c.publicKey||'';
  let anon=false;try{anon=JSON.parse(Buffer.from(key.split('.')[1]||'','base64url').toString()).role==='anon';}catch{}
  if(!key.startsWith('sb_publishable_')&&!anon)throw new Check('BLOCKED','PUBLIC_AUTH_KEY_REQUIRED');
}

export async function runAcceptance(c,{auth,fetcher=fetch,sleep=ms=>new Promise(r=>setTimeout(r,ms)),newId=randomUUID}={}){
  const results=Object.fromEntries(names.map(n=>[n,{status:'BLOCKED',reason:'DEPENDENCY_UNAVAILABLE'}]));
  const report={run_id:newId(),auth:{},scenarios:results,attempted_operation_ids:[],cleanup:'NO_TEST_WRITES',counts:{PASS:0,FAIL:0,BLOCKED:10}};
  try{validateTarget(c);}catch{report.blocker='INVALID_DEVELOPMENT_CONFIGURATION';return report;}
  const sessions={};
  for(const label of ['A','B','C']){
    const account=c.accounts?.[label];
    if(!account?.email || !account?.password){report.auth[label]='BLOCKED_MISSING_CREDENTIALS';continue;}
    try{
      const s=await auth(account.email,account.password);
      if(!s?.token || !s?.id || (account.id && s.id!==account.id))throw Error('IDENTITY_MISMATCH');
      sessions[label]=s;report.auth[label]='AUTH_SESSION_OBTAINED';
    }catch{report.auth[label]='BLOCKED_AUTH_REJECTED_NO_JWT';}
  }
  async function api(label,method,path,body){
    if(!sessions[label])throw new Check('BLOCKED','TEST_SESSION_REQUIRED');
    let r;
    try{r=await fetcher(new URL(path,c.apiBase),{method,redirect:'error',
      headers:{Authorization:`Bearer ${sessions[label].token}`,'Content-Type':'application/json'},
      ...(body?{body:JSON.stringify(body)}:{}),signal:AbortSignal.timeout(12000)});}catch{throw new Check('BLOCKED','BACKEND_UNREACHABLE_OR_AMBIGUOUS');}
    let b;try{b=await r.json();}catch{throw new Check('FAIL','INVALID_JSON_RESPONSE');}
    return {status:r.status,data:b.data,code:b.error?.code};
  }
  function success(r){if(r.status===503)throw new Check('BLOCKED','BACKEND_SCHEMA_OR_GATE_UNAVAILABLE');
    if(r.status===401)throw new Check('BLOCKED','TEST_SESSION_REJECTED');
    requireCheck(r.status>=200&&r.status<300,'UNEXPECTED_HTTP_STATUS');return r.data;}
  async function check(name,fn){try{await fn();results[name]={status:'PASS'};}catch(e){results[name]={status:e instanceof Check?e.status:'FAIL',reason:e instanceof Check?e.message:'UNEXPECTED_RESPONSE_OR_ASSERTION'};}}
  for(const label of ['A','B'])if(sessions[label]){
    try{const me=success(await api(label,'GET','/api/v1/auth/me'));
      requireCheck(me.id===sessions[label].id && me.role==='user' && me.accountStatus==='active','ACTIVE_TEST_USER_REQUIRED');report.auth[label]='ACTIVE_USER_VERIFIED';
    }catch{delete sessions[label];report.auth[label]='BLOCKED_BACKEND_ACCESS_OR_IDENTITY';}
  }
  if(sessions.A && sessions.B && sessions.A.id===sessions.B.id){delete sessions.B;report.auth.B='BLOCKED_DISTINCT_USERS_REQUIRED';}
  await check('blocked_user',async()=>{
    const me=await api('C','GET','/api/v1/auth/me');
    requireCheck(me.status===403&&me.code==='ACCOUNT_BLOCKED','C_NOT_BLOCKED_BY_BACKEND');
    // Empty body: Auth must deny BEFORE validation or any write.
    const denied=await api('C','POST','/api/v1/progress/clock',{});
    requireCheck(denied.status===403&&denied.code==='ACCOUNT_BLOCKED','BLOCKED_WRITE_NOT_DENIED');
    report.auth.C='BLOCKED_BY_BACKEND_WITH_REAL_JWT';
  });
  await check('summary',async()=>{const d=success(await api('A','GET','/api/v1/progress/summary'));
    for(const k of ['completed_lessons','in_progress_lessons','total_learning_ms','practice_sessions','total_practice_ms'])requireCheck(typeof d[k]==='number'&&d[k]>=0,'INVALID_SUMMARY');});
  await check('lesson_progress',async()=>{const d=success(await api('A','GET','/api/v1/progress/lessons'));
    requireCheck(Array.isArray(d)&&d.every(r=>r.user_id===sessions.A.id),'LESSON_OWNER_OR_MAPPING_INVALID');});

  let fixture,progressBody,progressSaved,practiceBody,practiceSaved;
  try{
    if(!sessions.A || !sessions.B || !sessions.C || report.auth.C!=='BLOCKED_BY_BACKEND_WITH_REAL_JWT'
      || !c.allowWrites || !uuid(c.lessonId) || !uuid(c.practiceBlockId)) throw new Check('BLOCKED','EXPLICIT_TEST_FIXTURE_AND_THREE_SESSIONS_REQUIRED');
    const lessonResponse=await api('A','GET',`/api/v1/lessons/${c.lessonId}`);
    if(lessonResponse.status===404)throw new Check('BLOCKED','PUBLISHED_TEST_LESSON_REQUIRED');
    const lesson=success(lessonResponse),blocks=lesson.content?.blocks;
    if(!Array.isArray(blocks))throw new Check('BLOCKED','STRUCTURED_TEST_LESSON_REQUIRED');
    const block=blocks.find(b=>b.id===c.practiceBlockId&&b.type==='practice');
    if(!block||!Array.isArray(block.data.chords)||block.data.chords.length<2)throw new Check('BLOCKED','VALID_TEST_PRACTICE_BLOCK_REQUIRED');
    requireCheck(blocks.filter(b=>b.type==='quiz').every(b=>!('correct_option_id'in b.data)&&!('explanation'in b.data)),'QUIZ_KEY_LEAK');
    const previous=success(await api('A','GET',`/api/v1/progress/lessons/${c.lessonId}`));
    if(!Array.isArray(previous)||previous.length)throw new Check('BLOCKED','REFUSE_TO_MODIFY_EXISTING_PROGRESS');
    fixture={lesson,block};
  }catch(e){for(const n of ['clock','save_lesson_progress','save_practice_session','uuid_retry','isolation_A_B'])
    results[n]={status:e instanceof Check?e.status:'FAIL',reason:e instanceof Check?e.message:'FIXTURE_CHECK_UNAVAILABLE'};}

  if(fixture){
    progressBody={operation_id:newId(),completed_block_ids:[fixture.block.id],elapsed_ms:1000};
    await check('clock',async()=>{
      report.attempted_operation_ids.push(progressBody.operation_id);report.cleanup='VERIFY_ATTEMPTED_IDS_NO_SAFE_DELETE_API';
      const d=success(await api('A','POST','/api/v1/progress/clock',{operation_id:progressBody.operation_id,kind:'lesson',lesson_id:c.lessonId}));
      requireCheck(d.operation_id===progressBody.operation_id&&d.clock_started===true,'INVALID_CLOCK_RECEIPT');
    });
    if(results.clock.status==='PASS'){
      await sleep(1100);
      await check('save_lesson_progress',async()=>{
        progressSaved=success(await api('A','PUT',`/api/v1/progress/lessons/${c.lessonId}`,progressBody));
        const [stored]=success(await api('A','GET',`/api/v1/progress/lessons/${c.lessonId}`));
        requireCheck(stored?.user_id===sessions.A.id&&stored.completed_block_ids.includes(fixture.block.id)
          &&stored.total_learning_ms===progressSaved.total_learning_ms,'PROGRESS_NOT_PERSISTED');
        requireCheck(progressSaved.credited_ms>0&&progressSaved.credited_ms<=1000,'CLOCK_CREDIT_INVALID');
      });
    }
    practiceBody={operation_id:newId(),lesson_id:c.lessonId,practice_block_id:c.practiceBlockId,
      chord_sequence:fixture.block.data.chords,bpm:null,beats_per_chord:null,elapsed_ms:1000,
      expected_changes:1,successful_changes:1,missed_changes:0,confirmation:'manual'};
    await check('save_practice_session',async()=>{
      report.attempted_operation_ids.push(practiceBody.operation_id);report.cleanup='VERIFY_ATTEMPTED_IDS_NO_SAFE_DELETE_API';
      practiceSaved=success(await api('A','POST','/api/v1/progress/practice-sessions',practiceBody));
      requireCheck(practiceSaved.id===practiceBody.operation_id&&practiceSaved.user_id===sessions.A.id
        &&practiceSaved.credited_ms===0&&practiceSaved.elapsed_ms===1000&&practiceSaved.confirmation==='manual','PRACTICE_RECEIPT_INVALID');
    });
    await check('uuid_retry',async()=>{
      if(results.save_lesson_progress.status!=='PASS'||results.save_practice_session.status!=='PASS')throw new Check('BLOCKED','SUCCESSFUL_FIRST_WRITES_REQUIRED');
      const before=success(await api('A','GET','/api/v1/progress/summary'));
      const retry=success(await api('A','PUT',`/api/v1/progress/lessons/${c.lessonId}`,progressBody));
      const practiceRetry=success(await api('A','POST','/api/v1/progress/practice-sessions',practiceBody));
      const [row]=success(await api('A','GET',`/api/v1/progress/lessons/${c.lessonId}`));
      const after=success(await api('A','GET','/api/v1/progress/summary'));
      const history=success(await api('A','GET','/api/v1/progress/practice-sessions?page_size=50'));
      requireCheck(row.revision===progressSaved.revision&&row.total_learning_ms===progressSaved.total_learning_ms
        &&retry.revision===progressSaved.revision&&practiceRetry.id===practiceSaved.id
        &&history.filter(r=>r.id===practiceSaved.id).length===1
        &&before.total_learning_ms===after.total_learning_ms&&before.total_practice_ms===after.total_practice_ms
        &&before.practice_sessions===after.practice_sessions,'RETRY_DUPLICATED_DATA_OR_TIME');
    });
    await check('isolation_A_B',async()=>{
      if(results.save_lesson_progress.status!=='PASS'||results.save_practice_session.status!=='PASS')throw new Check('BLOCKED','A_TEST_ROWS_REQUIRED');
      const before=success(await api('B','GET',`/api/v1/progress/lessons/${c.lessonId}`));
      const history=success(await api('B','GET','/api/v1/progress/practice-sessions?page_size=50'));
      requireCheck(before.every(r=>r.user_id===sessions.B.id)&&history.every(r=>r.user_id===sessions.B.id)&&!history.some(r=>r.id===practiceSaved.id),'CROSS_ACCOUNT_READ');
      const tamper=await api('B','PUT',`/api/v1/progress/lessons/${c.lessonId}`,{...progressBody,user_id:sessions.A.id});
      const collide=await api('B','PUT',`/api/v1/progress/lessons/${c.lessonId}`,progressBody);
      requireCheck(tamper.status===422&&collide.status===409,'CROSS_ACCOUNT_WRITE_NOT_REJECTED');
      const after=success(await api('B','GET',`/api/v1/progress/lessons/${c.lessonId}`));
      requireCheck(JSON.stringify(before)===JSON.stringify(after),'B_DATA_CHANGED_ON_REJECTED_WRITE');
    });
  }
  await check('practice_history',async()=>{const rows=success(await api('A','GET','/api/v1/progress/practice-sessions?page_size=50'));
    requireCheck(Array.isArray(rows)&&rows.every(r=>r.user_id===sessions.A.id),'PRACTICE_OWNER_INVALID');
    if(practiceSaved)requireCheck(rows.filter(r=>r.id===practiceSaved.id).length===1,'PRACTICE_NOT_PERSISTED');
    else throw new Check('BLOCKED','NEW_SESSION_REQUIRED_FOR_READBACK');});
  await check('daily_statistics',async()=>{const rows=success(await api('A','GET','/api/v1/progress/daily?days=7'));
    requireCheck(Array.isArray(rows)&&rows.length===7&&new Set(rows.map(r=>r.date)).size===7&&rows.every(r=>/^\d{4}-\d{2}-\d{2}$/.test(r.date)&&r.total_learning_ms>=0&&r.total_practice_ms>=0),'INVALID_DAILY_MAPPING');
    if(results.save_lesson_progress.status==='PASS')requireCheck(rows.reduce((n,r)=>n+r.total_learning_ms,0)>=progressSaved.credited_ms,'DAILY_LEARNING_NOT_REFRESHED');
    if(results.save_practice_session.status==='PASS')requireCheck(rows.reduce((n,r)=>n+r.practice_sessions,0)>=1,'DAILY_PRACTICE_NOT_REFRESHED');});
  report.counts={PASS:0,FAIL:0,BLOCKED:0};for(const r of Object.values(results))report.counts[r.status]++;
  // Never return sessions, passwords, emails or API response records.
  return report;
}

export function localConfig(env=process.env){
  const backendFile=fileURLToPath(new URL('../.env',import.meta.url));
  const backend=existsSync(backendFile)?dotenv.parse(readFileSync(backendFile)):{};
  const localFile=env.ACCEPTANCE_ENV_FILE?resolve(env.ACCEPTANCE_ENV_FILE):fileURLToPath(new URL('../.env.acceptance.local',import.meta.url));
  const local=existsSync(localFile)?dotenv.parse(readFileSync(localFile)):{};
  const e={...local,...env};
  return {supabaseUrl:e.SUPABASE_URL||backend.SUPABASE_URL||'',publicKey:e.SUPABASE_PUBLIC_KEY||backend.SUPABASE_PUBLIC_KEY||'',
    apiBase:e.ACCEPTANCE_API_BASE_URL||'http://127.0.0.1:3000',lessonId:e.ACCEPTANCE_LESSON_ID,practiceBlockId:e.ACCEPTANCE_PRACTICE_BLOCK_ID,
    allowWrites:e.ACCEPTANCE_ALLOW_WRITES==='true',accounts:Object.fromEntries(['A','B','C'].map(l=>[l,{email:e[`ACCEPTANCE_${l}_EMAIL`],password:e[`ACCEPTANCE_${l}_PASSWORD`],id:e[`ACCEPTANCE_${l}_USER_ID`]}]))};
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  try{
    const c=localConfig();let sdk;
    const auth=async(email,password)=>{
      sdk??=createClient(c.supabaseUrl,c.publicKey,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false,debug:false},
        global:{fetch:(u,i)=>fetch(u,{...i,signal:AbortSignal.timeout(12000)})}});
      const {data,error}=await sdk.auth.signInWithPassword({email,password});
      if(error||!data.session)throw Error('AUTH_REJECTED');
      return {token:data.session.access_token,id:data.user.id};
    };
    const report=await runAcceptance(c,{auth});console.log(JSON.stringify(report,null,2));
    process.exitCode=report.counts?.FAIL?1:report.counts?.BLOCKED||report.blocker?2:0;
  }catch{console.log(JSON.stringify({status:'BLOCKED',reason:'LOCAL_CONFIGURATION_OR_STARTUP_UNAVAILABLE'}));process.exitCode=2;}
}

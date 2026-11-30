// A small test-only Supabase query adapter backed by disposable PG17. No HTTP,
// credentials or auth bypass in application code; fake identities exist only here.
import assert from 'node:assert/strict';
import {MvpService} from '../../../backend/dist/services/mvp.service.js';
import {LearningProgressService} from '../../../backend/dist/services/learning-progress.service.js';

const ident=v=>{assert.match(v,/^[a-z_][a-z_0-9]*$/i);return `"${v}"`;};
const columns=v=>v==='*'?'*':v.split(',').map(ident).join(',');
function client(db,role,uid) {
  async function run(sql,args) {
    await db.exec('SAVEPOINT fixture_client');
    try {
      await db.exec(`SET LOCAL ROLE ${ident(role)}`);
      await db.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[uid]);
      const r=await db.query(sql,args);
      await db.exec('RESET ROLE; RELEASE SAVEPOINT fixture_client');
      return {data:JSON.parse(JSON.stringify(r.rows)),error:null};
    } catch(e) {
      await db.exec('ROLLBACK TO SAVEPOINT fixture_client; RELEASE SAVEPOINT fixture_client');
      return {data:null,error:{code:e.code,message:e.message}};
    }
  }
  return {
    async rpc(name,p) {
      assert.equal(name,'stage54_progress');
      const r=await run('SELECT public.stage54_progress($1,$2,$3::jsonb) AS data',[p.p_user_id,p.p_action,JSON.stringify(p.p_payload)]);
      return {data:r.data?.[0]?.data,error:r.error};
    },
    from(table) {
      let action='select',selected='*',values={},single=false,limit,ordering=[];
      const filters=[],params=[];
      const bind=v=>{params.push(v);return `$${params.length}`;};
      const q={
        select(v='*'){selected=v;return q;},
        insert(v){action='insert';values=v;return q;},
        update(v){action='update';values=v;return q;},
        eq(k,v){filters.push(`${ident(k)}=${bind(v)}`);return q;},
        is(k,v){assert.equal(v,null);filters.push(`${ident(k)} IS NULL`);return q;},
        in(k,v){filters.push(`${ident(k)}=ANY(${bind(v)})`);return q;},
        order(k,o={}){ordering.push(`${ident(k)} ${o.ascending===false?'DESC':'ASC'}`);return q;},
        limit(n){limit=n;return q;},
        maybeSingle(){single=true;return q;},single(){single=true;return q;},
        async then(resolve,reject) {
          try {
            const where=filters.length?` WHERE ${filters.join(' AND ')}`:'';
            let sql;
            if(action==='select') sql=`SELECT ${columns(selected)} FROM public.${ident(table)}${where}${ordering.length?` ORDER BY ${ordering.join(',')}`:''}${limit?` LIMIT ${Number(limit)}`:''}`;
            else if(action==='insert') sql=`INSERT INTO public.${ident(table)}(${Object.keys(values).map(ident).join(',')}) VALUES(${Object.values(values).map(bind).join(',')}) RETURNING ${columns(selected)}`;
            else sql=`UPDATE public.${ident(table)} SET ${Object.entries(values).map(([k,v])=>`${ident(k)}=${bind(v)}`).join(',')}${where} RETURNING ${columns(selected)}`;
            const r=await run(sql,params);
            resolve({...r,data:single?(r.data?.[0]??null):r.data});
          } catch(e) {reject(e);}
        },
      };
      return q;
    },
  };
}
export async function verifyLegacyServices(db,uid,lid) {
  const c=client(db,'authenticated',uid),system=client(db,'service_role',uid);
  const old=new MvpService(),modern=new LearningProgressService();
  const config={chord_ids:['11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222'],target_seconds:60,interval_seconds:2};
  const saved=await old.saveStep(c,system,uid,lid,1);
  assert.equal(saved.current_step,1);
  assert.equal(saved.is_completed,true); // Stage5.4 completion was not regressed.
  const listed=await old.lessonProgress(c,uid);
  assert.equal(listed.find(r=>r.lesson_id===lid).current_step,1);
  const active=await old.startPractice(c,system,uid,{exercise_type:'chord_transition',notes:'PG17 fixture only',practice_config:config});
  assert.deepEqual(active.practice_config,config);
  assert.equal((await old.startPractice(c,system,uid,{exercise_type:'free',notes:''})).id,active.id);
  // No wait: modify the isolated fixture's clock, not any Development record.
  await db.query("UPDATE practice_sessions SET practiced_at=clock_timestamp()-interval '5 seconds' WHERE id=$1",[active.id]);
  const finished=await old.finishPractice(c,system,uid,active.id);
  assert.ok(finished.duration_seconds>=4 && finished.duration_seconds<=6);
  assert.equal((await old.finishPractice(c,system,uid,active.id)).duration_seconds,finished.duration_seconds);
  const modernRows=await modern.call(system,uid,'lessons',{});
  assert.equal(modernRows.find(r=>r.lesson_id===lid).current_step,1);
  assert.equal((await modern.call(system,uid,'summary',{})).completed_lessons,1);
  const offline=(await modern.call(system,uid,'practice',{})).find(r=>r.completed_at && r.duration_seconds===0);
  assert.ok(offline);
  assert.equal((await old.finishPractice(c,system,uid,offline.id)).duration_seconds,0);
  return true;
}

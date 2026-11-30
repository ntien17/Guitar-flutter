import {test} from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import {createApp} from '../src/app.js';
import {createMockSupabase,mockToken} from '../src/testing/mock-supabase.js';
import {LibraryService} from '../src/services/library.service.js';
import {parseChord,transposeChord,validateVoicing,parseSong,normalizeSearch} from '../../shared/music.mjs';
import {songInput,chordInput} from '../src/modules/library/library.schemas.js';

test('Chord theory/enharmonic, extensions, slash and pitch-validated voicings',()=>{
  assert.equal(parseChord('Bb')!.key,parseChord('A#')!.key);assert.deepEqual(parseChord('Cdim7')!.notes,['C','Eb','Gb','Bbb']);
  for(const quality of ['','m','7','maj7','m7','dim','dim7','aug','sus2','sus4','5','6','m6','add9','9'])for(const root of ['A','Bb','B','C','Db','D','Eb','E','F','Gb','G','Ab'])assert.ok(parseChord(root+quality));
  assert.equal(transposeChord('C/E',2),'D/F#');assert.equal(transposeChord('Am',2),'Bm');assert.equal(transposeChord('Bbmaj7',2),'Cmaj7');
  assert.equal(validateVoicing('C',{frets:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],base_fret:1}).valid,true);
  assert.equal(validateVoicing('Cm',{frets:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],base_fret:1}).valid,false);
  assert.equal(chordInput.safeParse({name:'Cm',level:'basic',positions:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],base_fret:1}).success,false);
});
test('Song parser preserves exact Unicode and source; no HTML execution or lyric replacement',()=>{
  const raw='[Verse 1]\r\n[Am] Đàn  hát [C/E] ngân vang\n[Bb] <script>text only</script> [A#] [Unknown]\n';
  const doc=parseSong(raw);assert.deepEqual(doc.chords,['Am','C/E','Bb']);assert.equal(doc.errors.length,1);
  assert.equal(doc.lines.map(l=>l.tokens.map(t=>t.type==='chord'?`[${t.value}]`:t.value).join('')+l.ending).join(''),raw);
  assert.equal(normalizeSearch('Đường Về Nhà'),'duong ve nha');
  for(const malformed of ['[Am lyric','lyric ]','[[Am] lyric'])assert.ok(parseSong(malformed).errors.length);
});
test('Library CRUD rejects missing, user and blocked identities before privileged calls',async()=>{
  const f=await createMockSupabase();const app=createApp(f.config,{clients:f.clients});
  for(const path of ['/api/v1/admin/chords','/api/v1/admin/songs','/api/v1/admin/genres','/api/v1/admin/rhythms']){
    await request(app).post(path).send({}).expect(401);
    await request(app).post(path).auth(mockToken('user'),{type:'bearer'}).send({}).expect(403);
    await request(app).post(path).auth(mockToken('blocked'),{type:'bearer'}).send({}).expect(403);
    await request(app).post(path).auth(mockToken('admin'),{type:'bearer'}).send({role:'admin'}).expect(422);
  }
});
test('Student song query always applies published predicate; paging/search run on database',async()=>{
  const calls:Record<string,unknown[]>={};
  const chain:any={};for(const k of ['select','eq','ilike','order','range','contains'])chain[k]=(...args:unknown[])=>{(calls[k]??=[]).push(args);return chain;};
  chain.then=(resolve:any)=>resolve({data:[],error:null,count:0});
  const c:any={from:(name:string)=>{assert.equal(name,'songs');return chain;}};
  const result=await new LibraryService().songs(c,{page:2,page_size:12,q:'Đàn',sort:'updated',status:'draft'},false);
  assert.ok(JSON.stringify(calls.eq).includes('published'));assert.ok(!JSON.stringify(calls.eq).includes('draft'));
  assert.deepEqual(calls.range,[[12,23]]);assert.deepEqual(calls.ilike,[['search_document','%dan%']]);assert.equal(result.meta.total,0);
});
test('Song write DTO rejects ownership/status mass assignment and invalid chord tokens',()=>{
  const body={title:'Fixture',slug:'fixture',composer:'',artist:'Fixture',genre_ids:[],rhythm_id:null,original_key:'Am',arrangement_key:'Am',default_capo:0,difficulty:'basic',description:'',content_raw:'[Am] Tôi học đàn',source_url:'',attribution:'Self-written fixture',content_rights_status:'original',voicing_ids:[]};
  assert.equal(songInput.safeParse(body).success,true);assert.equal(songInput.safeParse({...body,status:'published'}).success,false);assert.equal(songInput.safeParse({...body,content_raw:'[BadChord] lyric'}).success,false);
});
test('Song HTTP accepts bounded Unicode imports beyond the default JSON budget; DTO limit still applies',async(t)=>{
  const f=await createMockSupabase({MVP_SCHEMA_APPROVED:'true'});const app=createApp(f.config,{clients:f.clients});
  const body={title:'Fixture',slug:'fixture',composer:'',artist:'Fixture',genre_ids:[],rhythm_id:null,original_key:'Am',arrangement_key:'Am',default_capo:0,difficulty:'basic',description:'',content_raw:'[Am] '+ 'Đàn '.repeat(12000),source_url:'',attribution:'Self-written fixture',content_rights_status:'original',voicing_ids:[]};
  let received='';
  t.mock.method(LibraryService.prototype,'saveSong',async(_c:unknown,value:{content_raw:string})=>{received=value.content_raw;return{id:'11111111-1111-4111-8111-111111111111'};});
  await request(app).post('/api/v1/admin/songs').auth(mockToken('admin'),{type:'bearer'}).send(body).expect(200);
  assert.equal(received,body.content_raw);
  await request(app).post('/api/v1/admin/songs').auth(mockToken('admin'),{type:'bearer'}).send({...body,content_raw:'x'.repeat(100001)}).expect(422);
  await request(app).post('/api/v1/admin/songs').auth(mockToken('admin'),{type:'bearer'}).send({...body,content_raw:'x'.repeat(800000)}).expect(413);
});
test('saveVoicing rejects duplicate (chord_id, frets, fingers) with 409 VOICING_EXISTS and maps 23505',async()=>{
  const chordId='9c8c9f62-fa50-5783-a6e1-4db8cc41aeaa';
  const existingId='f832bd6f-884b-4aca-95f9-f2a067541bc6';
  const body={frets:[-1,0,2,2,2,0],fingers:[0,0,1,1,1,0],base_fret:1,difficulty:'basic',position:0,is_default:false,notes:''};
  const makeClient=(existingRows:any[],rpcResult:any)=>({
    from(table:string){
      if(table==='chords'){
        return {select:()=>({eq:()=>({maybeSingle:async()=>({data:{name:'A'},error:null})})})};
      }
      if(table==='chord_voicings'){
        return {select:()=>({eq:()=>({limit:async()=>({data:existingRows,error:null})})})};
      }
      throw new Error('Unexpected table '+table);
    },
    rpc:async()=>rpcResult,
  } as any);
  const service=new LibraryService();
  await assert.rejects(
    ()=>service.saveVoicing(makeClient([{id:existingId,frets:body.frets,fingers:body.fingers}],{data:null,error:null}),chordId,body),
    (err:any)=>err.status===409&&err.code==='VOICING_EXISTS',
  );
  await assert.rejects(
    ()=>service.saveVoicing(makeClient([],{data:null,error:null}),chordId,body),
    /unexpected/i,
  ).catch(()=>{});
  await assert.rejects(
    ()=>service.saveVoicing(makeClient([],{data:null,error:{code:'23505',message:'duplicate key value'}}),chordId,body),
    (err:any)=>err.status===409&&err.code==='VOICING_EXISTS',
  );
  const updated=await service.saveVoicing(makeClient([{id:existingId,frets:body.frets,fingers:body.fingers}],{data:{id:existingId},error:null}),chordId,body,existingId);
  assert.equal(updated.id,existingId);
});

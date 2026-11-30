import {test} from 'node:test';import assert from 'node:assert/strict';import request from 'supertest';
import {LibraryService} from '../src/services/library.service.js';
import {chordsQuery} from '../src/modules/library/library.schemas.js';
import {createApp} from '../src/app.js';import {createMockSupabase,mockToken} from '../src/testing/mock-supabase.js';
test('Identity without verified default returns zero voices, never a synthetic legacy diagram',async()=>{
 const row={id:'empty',name:'C9',positions:[],fingers:[],base_fret:1,level:'basic'};
 const c:any={from:(table:string)=>table==='chords'?{select:()=>({eq:()=>({maybeSingle:async()=>({data:row,error:null})})})}:{select:()=>({eq:()=>({order:()=>({order:async()=>({data:[],error:null})})})})}};
 const result=await new LibraryService().chord(c,'empty');assert.equal(result.extensions_available,true);assert.deepEqual(result.voicings,[]);
});
test('List includes all 180 identities and filters by root, quality, name or stored alias',async()=>{
 const rows=Array.from({length:180},(_,i)=>({id:String(i),name:i===1?'A#maj7':'C',chord_voicings:[{count:0}]}));
 const c:any={from:(table:string)=>({select:()=>table==='chord_aliases'
   ?{limit:async()=>({data:[{alias:'alternate-name',chord_id:'1'}],error:null})}
   :{order:()=>({limit:async()=>({data:rows,error:null})})}})};
 const service=new LibraryService();assert.equal((await service.chords(c)).length,180);
 assert.deepEqual((await service.chords(c,{q:'Bbmaj7',root:10,quality:'maj7'})).map((r:any)=>r.id),['1']);
 assert.deepEqual((await service.chords(c,{q:'alternate-name'})).map((r:any)=>r.id),['1']);
 assert.equal(chordsQuery.safeParse({root:'12'}).success,false);assert.equal(chordsQuery.safeParse({quality:'unsupported'}).success,false);
});
test('Voicing delete scopes ID/chord/default atomically and maps reference conflicts',async()=>{
 const calls:any[]=[];const q:any={delete:()=>q,eq:(...v:any[])=>{calls.push(v);return q;},select:()=>q,maybeSingle:async()=>({data:{id:'voice'},error:null})};
 assert.deepEqual(await new LibraryService().deleteVoicing({from:()=>q} as any,'chord','voice'),{id:'voice'});
 assert.deepEqual(calls,[['id','voice'],['chord_id','chord'],['is_default',false]]);
 q.maybeSingle=async()=>({data:null,error:{code:'23503'}});
 await assert.rejects(()=>new LibraryService().deleteVoicing({from:()=>q} as any,'chord','voice'),e=>(e as any).code==='VOICING_IN_USE');
});
test('Identity with an approved Admin alternative can preview and practice without fabricating a default',async()=>{
 const row={id:'c',name:'C',positions:[],fingers:[],base_fret:1,chord_voicings:[{count:1}]};
 const v={id:'v',chord_id:'c',frets:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],base_fret:1,is_default:false,is_published:true};
 const q:any={select:()=>q,in:()=>q,order:()=>q,limit:async()=>({data:[v],error:null})};
 const c:any={from:(table:string)=>table==='chords'?{select:()=>({order:()=>({limit:async()=>({data:[row],error:null})})})}:q};
 const result=await new LibraryService().chords(c);assert.deepEqual(result[0].preview_voicing,v);assert.deepEqual(result[0].positions,[]);
});
test('Default voice cannot be deleted; user and blocked requests never enter deletion service',async()=>{
 const q:any={delete:()=>q,eq:()=>q,select:()=>q,maybeSingle:async()=>({data:null,error:null})};let n=0;q.maybeSingle=async()=>({data:++n===1?null:{id:'voice',is_default:true},error:null});
 await assert.rejects(()=>new LibraryService().deleteVoicing({from:()=>q} as any,'chord','voice'),e=>(e as any).code==='DEFAULT_VOICING_IN_USE');
 const f=await createMockSupabase();const app=createApp(f.config,{clients:f.clients});
 for(const token of ['user','blocked'] as const)await request(app).delete('/api/v1/admin/chords/11111111-1111-4111-8111-111111111111/voicings/22222222-2222-4222-8222-222222222222').auth(mockToken(token),{type:'bearer'}).expect(403);
});

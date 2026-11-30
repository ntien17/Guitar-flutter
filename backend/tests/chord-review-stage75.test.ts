// Service/HTTP fixtures; hosted acceptance is separately reported.
import {test} from 'node:test';import assert from 'node:assert/strict';import request from 'supertest';
import {ChordReviewService,reviewValidation} from '../src/services/chord-review.service.js';
import {LibraryService} from '../src/services/library.service.js';
import {createApp} from '../src/app.js';import {createMockSupabase,mockToken} from '../src/testing/mock-supabase.js';
const service=new ChordReviewService(),candidate=service.candidates.find(c=>c.name==='C'&&c.payload.base_fret===1)!;
function client(saved:any[]=[],missing=false){const calls:any[]=[];return{calls,c:{from:(table:string)=>({select:()=>({limit:async()=>table==='chords'?{data:[{id:'chord-c',name:'C'}],error:null}:{data:saved,error:missing?{code:'PGRST205'}:null}})}),rpc:async(name:string,args:any)=>{calls.push({name,args});return{data:{id:args.p_id,status:'APPROVED'},error:null};}} as any};}
test('All 188 candidates preserve source IDs; no pitch-valid candidate is automatically approved',async()=>{
 assert.equal(service.candidates.length,188);assert.equal(new Set(service.candidates.map(v=>v.id)).size,188);
 assert.ok(service.candidates.every(v=>v.status==='NEEDS_REVIEW'&&v.source_hash.length===64));
 assert.equal(service.candidates.filter(v=>v.source.voicing.replaces_source_voicing_id).length,29);
 const f=client([],true),queue=await service.queue(f.c);assert.equal(queue.persistence_available,false);assert.deepEqual(queue.counts,{NEEDS_REVIEW:188,APPROVED:0,REJECTED:0,PUBLISHED:0});assert.equal(f.calls.length,0);
 await assert.rejects(()=>service.action(f.c,'admin',candidate.id,{action:'approve',version:0,human_confirmed:true,human_review:'Physical review checked'}),e=>(e as any).code==='CHORD_REVIEW_SCHEMA_REQUIRED');assert.equal(f.calls.length,0);
});
test('Structural, note/bass, fingering/barre and human decisions are distinct',()=>{
 assert.equal(reviewValidation('C',candidate.payload).valid,true);assert.equal(reviewValidation('C',{...candidate.payload,frets:[]}).structural.valid,false);
 const wrongNotes=reviewValidation('Cm',candidate.payload);assert.equal(wrongNotes.structural.valid,true);assert.equal(wrongNotes.musical.valid,false);assert.equal(wrongNotes.human.automatic_approval,false);
 assert.equal(reviewValidation('C/E',candidate.payload).musical.valid,false);
 assert.equal(reviewValidation('C',{...candidate.payload,fingers:[0,0,0,0,0,0]}).musical.valid,false);
 assert.equal(reviewValidation('C',{...candidate.payload,base_fret:13}).structural.valid,false);
});
test('Approval requires physical confirmation; Backend resolves actor, source and identity rather than trusting body',async()=>{
 const f=client();await assert.rejects(()=>service.action(f.c,'verified-admin',candidate.id,{action:'approve',version:0,human_confirmed:false,human_review:'Pitch check only'}),e=>(e as any).code==='HUMAN_REVIEW_REQUIRED');assert.equal(f.calls.length,0);
 await service.action(f.c,'verified-admin',candidate.id,{action:'approve',version:0,human_confirmed:true,human_review:'Played and checked fingering physically'});
 assert.equal(f.calls[0].name,'stage75_review_voicing');assert.equal(f.calls[0].args.p_actor,'verified-admin');assert.equal(f.calls[0].args.p_chord_id,'chord-c');assert.deepEqual(f.calls[0].args.p_source,candidate.source);assert.equal(f.calls[0].args.p_default,false);
});
test('Persistence overlays local candidates; stale versions and source drift block writes without losing originals',async()=>{
 const f=client([{...candidate,status:'APPROVED',version:2}]);const q=await service.queue(f.c);assert.equal(q.counts.APPROVED,1);
 await assert.rejects(()=>service.action(f.c,'admin',candidate.id,{action:'publish',version:1}),e=>(e as any).code==='REVIEW_VERSION_CONFLICT');assert.equal(f.calls.length,0);
 const drift=client([{...candidate,source_hash:'b'.repeat(64)}]);await assert.rejects(()=>service.queue(drift.c),e=>(e as any).code==='REVIEW_SOURCE_DRIFT');
 assert.equal(service.candidates.find(v=>v.id===candidate.id)?.status,'NEEDS_REVIEW');
});
test('Invalid musical edit may be saved for review; invalid payload cannot be approved/published',async()=>{
 const bad={...candidate.payload,frets:[-1,3,2,1,1,0]};const f=client();await service.action(f.c,'admin',candidate.id,{action:'save',version:0,payload:bad});assert.equal(f.calls.length,1);
 const invalid=client([{...candidate,payload:bad,version:1,status:'NEEDS_REVIEW'}]);await assert.rejects(()=>service.action(invalid.c,'admin',candidate.id,{action:'approve',version:1,human_confirmed:true,human_review:'Physical review noted'}),e=>(e as any).code==='INVALID_VOICING');assert.equal(invalid.calls.length,0);
});
test('Review routes deny ordinary/blocked users and reject client actor/status mass assignment',async()=>{
 const f=await createMockSupabase();const app=createApp(f.config,{clients:f.clients});
 await request(app).get('/api/v1/admin/chords/reviews').expect(401);
 for(const token of ['user','blocked'] as const){await request(app).get('/api/v1/admin/chords/reviews').auth(mockToken(token),{type:'bearer'}).expect(403);await request(app).patch(`/api/v1/admin/chords/reviews/${candidate.id}`).auth(mockToken(token),{type:'bearer'}).send({action:'approve',version:0}).expect(403);}
 await request(app).patch(`/api/v1/admin/chords/reviews/${candidate.id}`).auth(mockToken('admin'),{type:'bearer'}).send({action:'approve',version:0,status:'PUBLISHED',actor:'forged'}).expect(422);
});
test('Student detail excludes unpublished normalized voices; seven legacy shapes remain available',async()=>{
 const voices=[{id:'published',is_published:true,is_default:false,...candidate.payload},{id:'pending',is_published:false,is_default:false,...candidate.payload}];
 const c:any={from:(table:string)=>table==='chords'?{select:()=>({eq:()=>({maybeSingle:async()=>({data:{id:'c',name:'C',positions:candidate.payload.frets,fingers:candidate.payload.fingers,base_fret:1,level:'basic'},error:null})})})}:{select:()=>({eq:()=>({order:()=>({order:async()=>({data:voices,error:null})})})})}};
 const user=await new LibraryService().chord(c,'c');assert.deepEqual(user.voicings.map((v:any)=>v.id),['legacy:c','published']);
 const admin=await new LibraryService().chord(c,'c',true);assert.equal(admin.voicings.length,3);
});
test('Existing Admin alternatives join the queue without overwriting source IDs or granting approval',async()=>{
 const voice={id:'admin-existing',chord_id:'chord-c',frets:candidate.payload.frets,fingers:candidate.payload.fingers,barres:[],base_fret:1,difficulty:'basic',position:4,is_default:false,notes:'Admin original'};
 const c:any={from:(table:string)=>({select:()=>({limit:async()=>({data:table==='chords'?[{id:'chord-c',name:'C'}]:table==='chord_voicings'?[voice]:[],error:table==='chord_voicing_reviews'?{code:'PGRST205'}:null})})})};
 const q=await service.queue(c);assert.equal(q.manifest_count,188);assert.equal(q.existing_admin_count,1);assert.equal(q.candidates.length,189);const row=q.candidates.find(v=>v.id===voice.id)!;assert.equal(row.status,'NEEDS_REVIEW');assert.equal(row.source.kind,'EXISTING_ADMIN_VOICING');assert.deepEqual(row.source.voicing,voice);
});

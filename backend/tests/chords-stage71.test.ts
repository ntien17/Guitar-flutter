import {test} from 'node:test';
import assert from 'node:assert/strict';
import {LibraryService} from '../src/services/library.service.js';
const shape={level:'basic',positions:[-1,1,3,3,3,1],fingers:[0,1,2,3,4,1],base_fret:1};
function client(rows:any[]){let inserted:any;const c:any={from:()=>({select:()=>({limit:async()=>({data:rows,error:null})}),insert:(value:any)=>{inserted=value;return{select:()=>({single:async()=>({data:{id:'new',...value},error:null})})};}})};return{c,get inserted(){return inserted;}};}
test('Create chord rejects existing enharmonic identity before any INSERT',async()=>{
 const f=client([{id:'old',name:'Bb'}]);
 await assert.rejects(()=>new LibraryService().saveChord(f.c,{name:'A#',...shape}),e=>(e as any).code==='CHORD_EXISTS');
 assert.equal(f.inserted,undefined);
});
test('New identity uses canonical pitch spelling so concurrent aliases share the unique name',async()=>{
 const f=client([]);const result=await new LibraryService().saveChord(f.c,{name:'Bb',...shape});
 assert.equal(result.name,'A#');assert.equal(f.inserted.name,'A#');
});
test('Missing normalized voicing schema returns explicit legacy capability without inventing data',async()=>{
 const row={id:'old',name:'C',positions:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],base_fret:1,level:'basic'};
 const c:any={from:(name:string)=>name==='chords'?{select:()=>({eq:()=>({maybeSingle:async()=>({data:row,error:null})})})}:{select:()=>({eq:()=>({order:()=>({order:async()=>({data:null,error:{code:'PGRST205'}})})})})}};
 const detail=await new LibraryService().chord(c,'old');assert.equal(detail.extensions_available,false);assert.equal(detail.voicings.length,1);assert.equal(detail.voicings[0].id,'legacy:old');assert.equal(detail.voicings[0].validation.valid,true);
});
test('Chord list uses embedded voicing counts without changing legacy fields',async()=>{
 const c:any={from:()=>({select:()=>({order:()=>({limit:async()=>({data:[{id:'c',name:'C',chord_voicings:[{count:3}]}],error:null})})})})};
 assert.deepEqual(await new LibraryService().chords(c),[{id:'c',name:'C',voicing_count:3}]);
});
test('Missing count relation keeps legacy chord list usable and reports unknown instead of zero',async()=>{
 let reads=0;const c:any={from:()=>({select:()=>({order:()=>({limit:async()=>++reads===1?{data:null,error:{code:'PGRST200'}}:{data:[{id:'c',name:'C'}],error:null}})})})};
 assert.deepEqual(await new LibraryService().chords(c),[{id:'c',name:'C',voicing_count:null}]);assert.equal(reads,2);
});

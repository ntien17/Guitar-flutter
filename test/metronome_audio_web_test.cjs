const {test}=require('node:test');
const assert=require('node:assert/strict');
const {readFileSync}=require('node:fs');
const {runInNewContext}=require('node:vm');
function engine(){
  class Context {
    constructor(){this.currentTime=10;this.sampleRate=22050;this.state='suspended';this.destination={};this.nodes=[];}
    createBuffer(channels,length){const data=new Float32Array(length);return {getChannelData:()=>data,data};}
    createGain(){return {gain:{value:0},connect(){},disconnect(){}};}
    createBufferSource(){const node={connect(){},disconnect(){this.disconnected=true;},start(at){this.at=at;},stop(){this.stopped=true;}};this.nodes.push(node);return node;}
    async resume(){this.state='running';}
    async close(){this.state='closed';}
  }
  const sandbox={AudioContext:Context};
  runInNewContext(readFileSync('web/metronome_audio.js','utf8'),sandbox);
  return new sandbox.GuitarMetronomeAudio();
}
test('generated samples distinguish sounds, accents and secondary layer',()=>{
  const audio=engine();
  assert.equal(audio.buffers.size,12);
  for(const sound of ['click','wood','hat']){
    const primary=audio.buffers.get(`${sound}:false:false`).data;
    const secondary=audio.buffers.get(`${sound}:false:true`).data;
    assert.notDeepEqual(primary,secondary);
    assert(primary.every(Number.isFinite));
  }
});
test('audio clock timestamps, mute/stale suppression, cancel and close',async()=>{
  const audio=engine();await audio.resume();
  assert.equal(audio.now,10);
  audio.schedule(10.2,'wood',.7,true,false);
  audio.schedule(10.4,'hat',.5,false,true);
  audio.schedule(10.6,'click',0,false,false);
  audio.schedule(9,'click',1,false,false);
  assert.equal(audio.sources.size,2);
  assert.deepEqual(audio.context.nodes.map(n=>n.at),[10.2,10.4]);
  audio.cancel();
  assert.equal(audio.sources.size,0);
  assert(audio.context.nodes.every(n=>n.stopped&&n.disconnected));
  audio.schedule(11,'click',1,false,false);audio.close();
  assert.equal(audio.context.state,'closed');assert.equal(audio.sources.size,0);
  audio.schedule(12,'click',1,false,false);assert.equal(audio.sources.size,0);
});

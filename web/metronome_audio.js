// Original synthesized percussion; no external samples or network requests.
// AudioContext.currentTime is the scheduling clock (Web Audio specification).
class GuitarMetronomeAudio {
  constructor() {
    const Context = globalThis.AudioContext || globalThis.webkitAudioContext;
    if (!Context) throw new Error('Web Audio unavailable');
    this.context = new Context({latencyHint: 'interactive'});
    this.sources = new Set();
    this.buffers = new Map();
    for (const sound of ['click','wood','hat']) {
      for (const accent of [false,true]) for (const secondary of [false,true]) {
        const rate = this.context.sampleRate, length = Math.round(rate * .045);
        const buffer = this.context.createBuffer(1,length,rate);
        const data = buffer.getChannelData(0);
        const hz = (sound === 'wood' ? 650 : sound === 'hat' ? 6000 : 1300) * (accent ? 1.6 : 1) * (secondary ? .65 : 1);
        let seed = 12345;
        for (let i=0;i<length;i++) {
          seed = (seed * 1664525 + 1013904223) >>> 0;
          const t = i/rate, envelope = Math.exp(-t*(sound==='wood'?110:180));
          const wave = sound==='hat' ? (seed/4294967296*2-1)*Math.sin(2*Math.PI*hz*t) : Math.sin(2*Math.PI*hz*t);
          data[i] = wave*envelope*.65;
        }
        this.buffers.set(`${sound}:${accent}:${secondary}`,buffer);
      }
    }
  }
  get now() { return this.context.currentTime; }
  get available() { return this.context.state === 'running'; }
  async resume() { await this.context.resume(); if (!this.available) throw new Error('Audio blocked'); }
  schedule(at,sound,volume,accent,secondary) {
    if (!this.available || at < this.now-.02 || volume <= 0) return;
    const source=this.context.createBufferSource(), gain=this.context.createGain();
    source.buffer=this.buffers.get(`${sound}:${accent}:${secondary}`);
    gain.gain.value=Math.min(1,Math.max(0,volume));
    source.connect(gain); gain.connect(this.context.destination);
    this.sources.add(source);
    source.onended=()=>{this.sources.delete(source); source.disconnect();gain.disconnect();};
    source.start(Math.max(at,this.now));
  }
  cancel() {
    for (const source of this.sources) { try { source.stop(); source.disconnect(); } catch (_) {} }
    this.sources.clear();
  }
  close() { this.cancel(); void this.context.close(); }
}
globalThis.GuitarMetronomeAudio=GuitarMetronomeAudio;

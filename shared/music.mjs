// Pure music rules shared by Backend and React. No network, lyrics or voicing seeds.
export const sharpNotes = ['C','C#','D','D#','E','F','F#','G','G#','A','A#','B'];
export const flatNotes = ['C','Db','D','Eb','E','F','Gb','G','Ab','A','Bb','B'];
export const chordQualities = {
  '': [0,4,7], m:[0,3,7], '7':[0,4,7,10], maj7:[0,4,7,11], m7:[0,3,7,10],
  dim:[0,3,6], dim7:[0,3,6,9], aug:[0,4,8], sus2:[0,2,7], sus4:[0,5,7],
  '5':[0,7], '6':[0,4,7,9], m6:[0,3,7,9], add9:[0,4,7,14], '9':[0,4,7,10,14],
};
const natural = {C:0,D:2,E:4,F:5,G:7,A:9,B:11};
const mod = n => (n % 12 + 12) % 12;
const pitch = note => mod(natural[note[0]] + (note[1] === '#' ? 1 : note[1] === 'b' ? -1 : 0));
export function parseChord(value) {
  if (typeof value !== 'string') return null;
  const name = value.trim().replaceAll('♯','#').replaceAll('♭','b');
  const m = /^([A-G][#b]?)(maj7|m7|dim7|dim|aug|sus2|sus4|add9|m6|m|7|5|6|9|M7|\+|o7|o)?(?:\/([A-G][#b]?))?$/.exec(name);
  if (!m) return null;
  const quality = ({M7:'maj7','+':'aug',o:'dim',o7:'dim7'})[m[2]] ?? m[2] ?? '';
  const root = pitch(m[1]), bass = m[3] ? pitch(m[3]) : null;
  const intervals = chordQualities[quality];
  const degrees = quality === 'sus2' ? [1,2,5] : quality === 'sus4' ? [1,4,5]
    : quality === '5' ? [1,5] : ['6','m6'].includes(quality) ? [1,3,5,6]
    : quality === 'add9' ? [1,3,5,9] : quality === '9' ? [1,3,5,7,9]
    : intervals.length === 4 ? [1,3,5,7] : [1,3,5];
  const letters = 'CDEFGAB';
  const notes = intervals.map((interval,i) => {
    const letter = letters[(letters.indexOf(m[1][0]) + degrees[i] - 1) % 7];
    let delta = mod(root + interval - natural[letter]); if (delta > 6) delta -= 12;
    return letter + (delta >= 0 ? '#'.repeat(delta) : 'b'.repeat(-delta));
  });
  return {name:m[1]+quality+(m[3]?'/'+m[3]:''),root,quality,bass,notes,
    pitchClasses:intervals.map(n=>mod(root+n)),key:`${root}:${quality}:${bass??''}`};
}
export function transposeChord(name, semitones, preferFlats = name.includes('b')) {
  const chord = parseChord(name);
  if (!chord || !Number.isInteger(semitones)) throw Error('INVALID_CHORD');
  if (mod(semitones) === 0) return chord.name;
  const notes = preferFlats ? flatNotes : sharpNotes;
  return notes[mod(chord.root+semitones)]+chord.quality+(chord.bass===null?'':'/'+notes[mod(chord.bass+semitones)]);
}
export function normalizeSearch(value) {
  return value.normalize('NFD').replace(/[\u0300-\u036f]/g,'').replaceAll('đ','d').replaceAll('Đ','D').toLowerCase();
}
export function inferBarres(frets, fingers) {
  const barres=[];
  for (let finger=1;finger<=4;finger++) {
    const indices=fingers.map((f,i)=>f===finger&&frets[i]>0?i:-1).filter(i=>i>=0);
    if(indices.length>1 && indices.every(i=>frets[i]===frets[indices[0]]))
      barres.push({fret:frets[indices[0]],from_string:6-indices[0],to_string:6-indices.at(-1),finger});
  }
  return barres;
}
export function validateVoicing(name, voicing) {
  const chord=parseChord(name), frets=voicing.frets??voicing.positions, fingers=voicing.fingers;
  const errors=[]; const bad=reason=>errors.push(reason);
  if(!chord) bad('Tên hợp âm chưa được hỗ trợ.');
  if(!Array.isArray(frets)||frets.length!==6||!frets.every(n=>Number.isInteger(n)&&n>=-1&&n<=24)) bad('Cần 6 phím nguyên từ -1 đến 24.');
  if(!Array.isArray(fingers)||fingers.length!==6||!fingers.every(n=>Number.isInteger(n)&&n>=0&&n<=4)) bad('Cần 6 số ngón từ 0 đến 4.');
  if(!Number.isInteger(voicing.base_fret)||voicing.base_fret<1||voicing.base_fret>20) bad('Ngăn bắt đầu phải từ 1 đến 20.');
  if(errors.length)return {valid:false,errors,notes:[]};
  const midi=[40,45,50,55,59,64], played=[];
  frets.forEach((f,i)=>{
    if(f>0&&(f<voicing.base_fret||f>voicing.base_fret+4))bad('Phím nằm ngoài cửa sổ 5 ngăn.');
    if(f<=0?fingers[i]!==0:fingers[i]===0)bad('Ngón tay không khớp dây buông/tắt hoặc dây bấm.');
    if(f>=0)played.push(midi[i]+f);
  });
  const pcs=new Set(played.map(mod));
  if(!played.length)bad('Cần ít nhất một dây phát âm.');
  if(played.some(n=>!chord.pitchClasses.includes(mod(n))&&mod(n)!==chord.bass))bad('Có nốt không thuộc hợp âm.');
  if(chord.pitchClasses.some(n=>!pcs.has(n)))bad('Thế bấm thiếu nốt cấu thành (chưa hỗ trợ voicing lược nốt).');
  if(chord.bass!==null&&mod(Math.min(...played))!==chord.bass)bad('Nốt trầm nhất không đúng slash bass.');
  const barres=voicing.barres??inferBarres(frets,fingers);
  for(let finger=1;finger<=4;finger++){
    const indices=fingers.map((f,i)=>f===finger&&frets[i]>0?i:-1).filter(i=>i>=0);
    if(indices.length>1&&!barres.some(b=>b.finger===finger&&indices.every(i=>b.fret===frets[i]&&6-i<=b.from_string&&6-i>=b.to_string)))bad('Ngón lặp cần một barre hợp lệ.');
  }
  for(const b of barres){
    if(!Number.isInteger(b.fret)||b.fret<voicing.base_fret||b.fret>voicing.base_fret+4||!Number.isInteger(b.finger)||b.finger<1||b.finger>4||!Number.isInteger(b.from_string)||!Number.isInteger(b.to_string)||b.to_string<1||b.from_string>6||b.from_string<=b.to_string){bad('Barre không hợp lệ.');continue;}
    if([6-b.from_string,6-b.to_string].some(i=>frets[i]!==b.fret||fingers[i]!==b.finger))bad('Hai đầu barre phải đúng phím và ngón chặn.');
    for(let i=6-b.from_string;i<=6-b.to_string;i++)if(frets[i]>=0&&frets[i]<b.fret)bad('Barre không thể đi qua dây buông hoặc phím thấp hơn.');
  }
  return {valid:errors.length===0,errors:[...new Set(errors)],notes:played.map(n=>sharpNotes[mod(n)])};
}
export function parseSong(source) {
  const lines=[],errors=[],chords=new Map(); let offset=0;
  for(const raw of source.match(/[^\r\n]*(?:\r\n|\r|\n|$)/g)??[]){
    if(!raw)continue;
    const ending=raw.match(/(?:\r\n|\r|\n)$/)?.[0]??'', body=raw.slice(0,raw.length-ending.length);
    const section=/^\s*\[(Intro|Verse(?:\s+\d+)?|Chorus|Bridge|Outro|Điệp khúc)\]\s*$/i.test(body)||/^\s*\{(?:start_of_|end_of_)(?:chorus|verse|bridge).*\}\s*$/.test(body);
    const tokens=[];let cursor=0;
    if(!section){
      let open=-1;
      for(let i=0;i<body.length;i++){
        if(body[i]==='['){if(open>=0)errors.push({line:lines.length+1,column:open+1,offset:offset+open,value:'['});open=i;}
        else if(body[i]===']'){if(open<0)errors.push({line:lines.length+1,column:i+1,offset:offset+i,value:']'});open=-1;}
      }
      if(open>=0)errors.push({line:lines.length+1,column:open+1,offset:offset+open,value:'['});
    }
    if(section)tokens.push({type:'text',value:body,offset});
    else for(const m of body.matchAll(/\[([^\]\r\n]*)\]/g)){
      if(m.index>cursor)tokens.push({type:'text',value:body.slice(cursor,m.index),offset:offset+cursor});
      const chord=parseChord(m[1]);
      if(chord){tokens.push({type:'chord',value:m[1],offset:offset+m.index});if(!chords.has(chord.key))chords.set(chord.key,chord.name);}
      else{tokens.push({type:'text',value:m[0],offset:offset+m.index});errors.push({line:lines.length+1,column:m.index+1,offset:offset+m.index,value:m[1]});}
      cursor=m.index+m[0].length;
    }
    if(!section&&cursor<body.length)tokens.push({type:'text',value:body.slice(cursor),offset:offset+cursor});
    lines.push({kind:section?'section':'line',tokens,ending});offset+=raw.length;
  }
  return {lines,chords:[...chords.values()],errors};
}

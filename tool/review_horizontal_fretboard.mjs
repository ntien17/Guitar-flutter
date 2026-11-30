// Local review/fixture generation only. Does not alter the approved manifest.
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {fretboardGeometry} from '../shared/fretboard.mjs';
import {parseChord,validateVoicing} from '../shared/music.mjs';
const path='supabase/review/data/stage7_1_chord_import.json',raw=readFileSync(path),manifest=JSON.parse(raw),keys=new Set(),ids=new Set();
const voices=[],issues=[];
for(const c of manifest.identities){
 if(keys.has(c.key))issues.push({identity:c.name,error:'duplicate_identity'});keys.add(c.key);
 const shapes=new Set();
 for(const v of c.voicings){const result=validateVoicing(c.name,v),shape=JSON.stringify([v.frets,v.fingers,v.barres,v.base_fret]),duplicate=shapes.has(shape)||ids.has(v.id);shapes.add(shape);ids.add(v.id);
  voices.push({identity:c.name,id:v.id,frets:v.frets,valid_pitch_and_fingers:result.valid,in_1_12:v.frets.every(f=>f>=-1&&f<=12),duplicate,wide_stretch:Math.max(...v.frets)-Math.min(...v.frets.filter(f=>f>0))>=4,barre_count:v.barres.length,human_playability:'NOT_VERIFIED'});
  if(!result.valid||duplicate||parseChord(c.name)?.key!==c.key)issues.push({identity:c.name,id:v.id,errors:result.errors,duplicate});
 }
}
const report={source:path,source_sha256:createHash('sha256').update(raw).digest('hex'),identities:keys.size,voicings:voices.length,valid:voices.filter(v=>v.valid_pitch_and_fingers).length,within_1_12:voices.filter(v=>v.in_1_12).length,outside_1_12:voices.filter(v=>!v.in_1_12).length,identities_without_1_12_voicing:manifest.identities.filter(c=>!c.voicings.some(v=>v.frets.every(f=>f<=12))).map(c=>c.name),issues,hosted_import:'BLOCKED_PENDING_SCHEMA_DATA_APPROVAL_AND_FRET_RANGE_REVIEW',voices};
const coordinates=[];for(const [width,height,start,count]of [[656,338,1,12],[272,190,8,5]])for(const flipped of [false,true]){
 const g=fretboardGeometry(width,height,start,count,flipped);
 coordinates.push({width,height,start,count,flipped,nut:g.nut,points:Array.from({length:6},(_,i)=>Array.from({length:count},(_,k)=>{const fret=start+k;return{index:i,string:6-i,fret,x:g.x(fret),y:g.y(i),hit:g.hit(g.x(fret),g.y(i))};})).flat()});
}
for(const [name,value]of [['supabase/review/data/stage7_2_chord_audit.json',report],['test/fixtures/fretboard_coordinates.json',coordinates]]){
 const data=JSON.stringify(value,null,2)+'\n';if(process.argv.includes('--check')){if(readFileSync(name,'utf8')!==data)throw Error('Stale '+name);}else writeFileSync(name,data);
}
if(issues.length)throw Error('Manifest validation issues');console.log(JSON.stringify({identities:keys.size,voicings:voices.length,within12:report.within_1_12,outside12:report.outside_1_12,withoutVoicingWithin12:report.identities_without_1_12_voicing.length,import:report.hosted_import}));

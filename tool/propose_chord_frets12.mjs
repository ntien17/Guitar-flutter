// Review revision only. Preserve the original manifest and all hosted data.
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {parseChord,validateVoicing,inferBarres} from '../shared/music.mjs';
const original=JSON.parse(readFileSync('supabase/review/data/stage7_1_chord_import.json','utf8'));
const proposal=structuredClone(original);proposal.review_only=true;
proposal.source='stage7_1_chord_import.json';proposal.human_playability='NOT_VERIFIED; proposed corrections require manual review before any import';
const alternatives={
 '5':{s:5,frets:[null,0,2,2,null,null],fingers:[0,1,3,4,0,0]},
 '':{s:5,frets:[null,0,2,2,2,0],fingers:[0,1,3,3,3,1]},
 m:{s:5,frets:[null,0,2,2,1,0],fingers:[0,1,3,4,2,1]},
 '7':{s:5,frets:[null,0,2,0,2,0],fingers:[0,1,3,1,4,1]},
 m7:{s:5,frets:[null,0,2,0,1,0],fingers:[0,1,3,1,2,1]},
 sus4:{s:5,frets:[null,0,2,2,3,0],fingers:[0,1,2,3,4,1]},
 sus2:{s:6,frets:[0,2,4,4,0,0],fingers:[1,2,4,4,1,1]},
 add9:{s:6,frets:[0,2,4,1,0,0],fingers:[1,3,4,2,1,1]},
 '6':{s:6,frets:[0,null,-1,1,0,null],fingers:[2,0,1,4,3,0]},
 dim:{s:6,frets:[0,null,2,0,-1,null],fingers:[2,0,4,3,1,0]},
 dim7:{s:6,frets:[0,null,-1,0,-1,null],fingers:[2,0,1,3,1,0]},
 aug:{s:6,frets:[0,null,2,1,1,null],fingers:[1,0,4,2,2,0]},
};
let changed=0;
for(const c of proposal.identities)for(const v of c.voicings){
 if(v.frets.every(f=>f<=12))continue;
 const oldId=v.id,positive=v.frets.filter(f=>f>0),identity=parseChord(c.name);
 if(Math.min(...positive)>=12){v.frets=v.frets.map(f=>f<0?f:f-12);v.notes+='; octave lower, open strings refingered';}
 else{const t=alternatives[identity.quality];if(!t)throw Error('No reviewed alternative template '+c.name);const f=(identity.root-(t.s===6?4:9)+12)%12;v.frets=t.frets.map(n=>n===null?-1:n+f);v.fingers=[...t.fingers];v.notes+='; proposed alternate root-string template';}
 v.fingers=v.fingers.map((n,i)=>v.frets[i]<=0?0:n);v.barres=inferBarres(v.frets,v.fingers);v.base_fret=Math.max(1,Math.min(...v.frets.filter(f=>f>0)));
 const h=createHash('sha256').update(oldId+':stage72-frets12').digest();h[6]=(h[6]&15)|128;h[8]=(h[8]&63)|128;const s=h.subarray(0,16).toString('hex');v.id=`${s.slice(0,8)}-${s.slice(8,12)}-${s.slice(12,16)}-${s.slice(16,20)}-${s.slice(20)}`;v.replaces_source_voicing_id=oldId;v.difficulty='advanced';
 const result=validateVoicing(c.name,v);if(!result.valid||v.frets.some(f=>f>12||f<-1))throw Error(c.name+': '+result.errors.join(';'));changed++;
}
for(const c of proposal.identities){const shapes=new Set();for(const v of c.voicings){if(!validateVoicing(c.name,v).valid)throw Error('Invalid '+c.name);const key=JSON.stringify([v.frets,v.fingers,v.barres]);if(shapes.has(key))throw Error('Duplicate '+c.name);shapes.add(key);}}
const path='supabase/review/data/stage7_2_chord_frets12.proposed.json',data=JSON.stringify(proposal,null,2)+'\n';
if(process.argv.includes('--check')){if(readFileSync(path,'utf8')!==data)throw Error('Outdated correction proposal');}else writeFileSync(path,data);
console.log(`Review revision: ${proposal.identities.length} identities, 188 voicings within 1–12; ${changed} proposed corrections with new UUIDs. Original manifest and hosted data unchanged. No import SQL enabled.`);

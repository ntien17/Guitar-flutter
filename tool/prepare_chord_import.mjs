// Produces REVIEW artifacts only. No HTTP, env, SQL client or hosted writes.
import {createHash} from 'node:crypto';
import {readFileSync,writeFileSync} from 'node:fs';
import {chordQualities,sharpNotes,flatNotes,parseChord,validateVoicing,inferBarres} from '../shared/music.mjs';
const uuid=key=>{const h=createHash('sha256').update('guitar-stage71:'+key).digest();h[6]=(h[6]&15)|80;h[8]=(h[8]&63)|128;const s=h.subarray(0,16).toString('hex');return `${s.slice(0,8)}-${s.slice(8,12)}-${s.slice(12,16)}-${s.slice(16,20)}-${s.slice(20)}`;};
// Established movable shapes, transposed along the fretboard, not searched or
// invented per chord. Each shape is independently pitch/finger/barre validated.
const templates={
 '':{rootString:6,frets:[0,2,2,1,0,0],fingers:[1,3,4,2,1,1],source:'E-form major'},
 m:{rootString:6,frets:[0,2,2,0,0,0],fingers:[1,3,4,1,1,1],source:'E-form minor'},
 '7':{rootString:6,frets:[0,2,0,1,0,0],fingers:[1,3,1,2,1,1],source:'E-form dominant 7'},
 maj7:{rootString:6,frets:[0,null,1,1,0,0],fingers:[1,0,2,3,1,1],source:'Sixth-string major 7'},
 m7:{rootString:6,frets:[0,2,0,0,0,0],fingers:[1,3,1,1,1,1],source:'E-form minor 7'},
 dim:{rootString:5,frets:[null,0,1,2,1,null],fingers:[0,1,2,4,3,0],source:'Fifth-string diminished triad'},
 dim7:{rootString:5,frets:[null,0,1,-1,1,null],fingers:[0,2,3,1,4,0],source:'Fifth-string diminished 7'},
 aug:{rootString:5,frets:[null,0,-1,-2,-2,null],fingers:[0,4,3,1,1,0],source:'Fifth-string augmented triad'},
 sus2:{rootString:5,frets:[null,0,2,2,0,0],fingers:[0,1,3,4,1,1],source:'A-form suspended 2'},
 sus4:{rootString:6,frets:[0,2,2,2,0,0],fingers:[1,3,3,3,1,1],source:'E-form suspended 4'},
 '5':{rootString:6,frets:[0,2,2,null,null,null],fingers:[1,3,4,0,0,0],source:'Sixth-string power chord'},
 '6':{rootString:5,frets:[null,0,2,2,2,2],fingers:[0,1,3,3,3,3],source:'A-form major 6'},
 m6:{rootString:6,frets:[0,null,-1,0,0,null],fingers:[2,0,1,3,3,0],source:'Sixth-string minor 6'},
 add9:{rootString:5,frets:[null,0,2,4,2,0],fingers:[0,1,2,4,3,1],source:'Fifth-string add 9, wide stretch'},
 '9':{rootString:5,frets:[null,0,-1,0,0,0],fingers:[0,2,1,3,3,3],source:'Fifth-string dominant 9'},
};
const open=[['C',[-1,3,2,0,1,0],[0,3,2,0,1,0]],['G',[3,2,0,0,0,3],[2,1,0,0,0,3]],['D',[-1,-1,0,2,3,2],[0,0,0,1,3,2]],['A',[-1,0,2,2,2,0],[0,0,1,2,3,0]],['E',[0,2,2,1,0,0],[0,2,3,1,0,0]],['Am',[-1,0,2,2,1,0],[0,0,2,3,1,0]],['Em',[0,2,2,0,0,0],[0,2,3,0,0,0]],['Dm',[-1,-1,0,2,3,1],[0,0,0,2,3,1]]];
const identities=[];
for(let root=0;root<12;root++)for(const quality of Object.keys(chordQualities)){
 const name=sharpNotes[root]+quality,identity=parseChord(name),template=templates[quality];
 let fret=(root-(template.rootString===6?4:9)+12)%12;
 const low=Math.min(...template.frets.filter(f=>f!==null));
 while(fret+low<1)fret+=12;
 const frets=template.frets.map(f=>f===null?-1:f+fret),base_fret=fret+low;
 const voices=[{id:uuid(identity.key+':movable'),frets,fingers:template.fingers,base_fret,difficulty:'intermediate',position:1,notes:template.source}];
 const known=open.find(v=>v[0]===name);if(known)voices.unshift({id:uuid(identity.key+':open'),frets:known[1],fingers:known[2],base_fret:1,difficulty:'basic',position:0,notes:'Reviewed open-position shape'});
 for(const v of voices){v.barres=inferBarres(v.frets,v.fingers);const result=validateVoicing(name,v);if(!result.valid)throw Error(`${name}: ${result.errors.join('; ')}`);}
 identities.push({id:uuid(identity.key),key:identity.key,name,root,quality,aliases:[...new Set([name,flatNotes[root]+quality])],voicings:voices});
}
const manifest={version:1,review_only:true,physical_playability:'Named movable templates and open shapes; pitch/finger validation is not human playability acceptance.',identities};
const head=`-- REVIEW ONLY. No hosted seed approval. Does not update existing rows.\nBEGIN;\nDO $guard$ DECLARE review_approved boolean := false; confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__'; BEGIN\n IF NOT review_approved OR confirmed_project_ref <> 'tegpwgotenoqisbwigqv' THEN RAISE EXCEPTION 'Chord import approval gate closed'; END IF;\n IF current_database()<>'postgres' OR current_user<>'postgres' THEN RAISE EXCEPTION 'Wrong Development session'; END IF;\n IF to_regclass('public.chord_voicings') IS NULL THEN RAISE EXCEPTION 'Chord schema prerequisite missing'; END IF;\nEND $guard$;\n`;
const sql=head+`DO $import$\nDECLARE data jsonb := $manifest$${JSON.stringify(identities)}$manifest$; item jsonb; voice jsonb; target uuid; matches integer; created boolean;\nBEGIN\n FOR item IN SELECT value FROM jsonb_array_elements(data) LOOP\n  SELECT count(*),min(id::text)::uuid INTO matches,target FROM public.chords WHERE name=ANY(ARRAY(SELECT jsonb_array_elements_text(item->'aliases')));\n  IF matches>1 THEN RAISE EXCEPTION 'Duplicate enharmonic identity requires manual review: %',item->>'name'; END IF;\n  created:=matches=0;\n  IF created THEN\n   target:=(item->>'id')::uuid; voice:=item->'voicings'->0;\n   INSERT INTO public.chords(id,name,level,positions,fingers,base_fret) VALUES(target,item->>'name',voice->>'difficulty',ARRAY(SELECT jsonb_array_elements_text(voice->'frets')::int),ARRAY(SELECT jsonb_array_elements_text(voice->'fingers')::int),(voice->>'base_fret')::int);\n  END IF;\n  IF EXISTS(SELECT 1 FROM public.chord_aliases WHERE alias=ANY(ARRAY(SELECT jsonb_array_elements_text(item->'aliases'))) AND chord_id<>target) THEN RAISE EXCEPTION 'Alias conflict requires manual review'; END IF;\n  INSERT INTO public.chord_aliases(alias,chord_id) SELECT jsonb_array_elements_text(item->'aliases'),target ON CONFLICT(alias) DO NOTHING;\n  FOR voice IN SELECT value FROM jsonb_array_elements(item->'voicings') LOOP\n   IF EXISTS(SELECT 1 FROM public.chord_voicings WHERE id=(voice->>'id')::uuid AND chord_id<>target) THEN RAISE EXCEPTION 'Import UUID collision'; END IF;\n   INSERT INTO public.chord_voicings(id,chord_id,frets,fingers,barres,base_fret,difficulty,position,is_default,notes)\n   SELECT (voice->>'id')::uuid,target,ARRAY(SELECT jsonb_array_elements_text(voice->'frets')::int),ARRAY(SELECT jsonb_array_elements_text(voice->'fingers')::int),voice->'barres',(voice->>'base_fret')::int,voice->>'difficulty',(voice->>'position')::int,created AND voice=item->'voicings'->0,voice->>'notes' WHERE NOT EXISTS(SELECT 1 FROM public.chord_voicings existing WHERE existing.chord_id=target AND existing.frets=ARRAY(SELECT jsonb_array_elements_text(voice->'frets')::int) AND existing.fingers=ARRAY(SELECT jsonb_array_elements_text(voice->'fingers')::int) AND existing.base_fret=(voice->>'base_fret')::int AND existing.barres=voice->'barres') ON CONFLICT(id) DO NOTHING;\n  END LOOP;\n END LOOP;\nEND $import$;\nROLLBACK;\n`;
const artifacts=[['supabase/review/data/stage7_1_chord_import.json',JSON.stringify(manifest,null,2)+'\n'],['supabase/review/stage7_1_chord_import.proposed.sql',sql]];
for(const [path,content]of artifacts){if(process.argv.includes('--check')){if(readFileSync(path,'utf8')!==content)throw Error('Outdated '+path);}else writeFileSync(path,content);}
console.log(`${identities.length} identities / ${identities.reduce((n,c)=>n+c.voicings.length,0)} pitch-validated voicings; review artifacts only.`);

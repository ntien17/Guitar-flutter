import { z } from 'zod';
import { page, chordDiagram } from '../mvp/mvp.schemas.js';
import { parseChord, parseSong, validateVoicing, chordQualities } from '../../../../shared/music.mjs';
export const chordsQuery=z.object({q:z.string().trim().max(100).optional(),root:z.coerce.number().int().min(0).max(11).optional(),quality:z.string().refine(v=>Object.hasOwn(chordQualities,v),'Unsupported quality').optional()}).strict();
export type ChordsQuery=z.infer<typeof chordsQuery>;
export const chordInput = chordDiagram.superRefine((v,ctx)=>{
  if(!validateVoicing(v.name,{...v,frets:v.positions}).valid)ctx.addIssue({code:'custom',path:['positions'],message:'Invalid chord voicing'});
});
export const voicingInput = z.object({frets:z.array(z.number().int().min(-1).max(24)).length(6),fingers:z.array(z.number().int().min(0).max(4)).length(6),
  barres:z.array(z.object({fret:z.number().int(),from_string:z.number().int(),to_string:z.number().int(),finger:z.number().int()}).strict()).max(4).optional(),
  base_fret:z.number().int().min(1).max(20),difficulty:z.enum(['basic','intermediate','advanced']),position:z.number().int().min(0).max(100),is_default:z.boolean(),notes:z.string().max(1000).default('')}).strict();
export const voicingSaveInput = voicingInput.extend({ publish: z.boolean().optional() });
const key=z.string().refine(v=>{const c=parseChord(v);return c!==null&&c.bass===null&&['','m'].includes(c.quality);},'Major/minor key required');
export const songInput=z.object({
  title:z.string().trim().min(1).max(200),slug:z.string().regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/).max(200),composer:z.string().trim().max(200),artist:z.string().trim().min(1).max(200),
  genre_ids:z.array(z.string().uuid()).max(12).refine(v=>new Set(v).size===v.length),rhythm_id:z.string().uuid().nullable(),
  original_key:key,arrangement_key:key,default_capo:z.number().int().min(0).max(12),difficulty:z.enum(['basic','intermediate','advanced']),
  description:z.string().max(4000),content_raw:z.string().min(1).max(100000),source_url:z.union([z.literal(''),z.string().url().startsWith('https://')]),
  attribution:z.string().max(2000),content_rights_status:z.enum(['unknown','original','licensed','public_domain','permission']),voicing_ids:z.array(z.string().uuid()).max(100).refine(v=>new Set(v).size===v.length).default([]),
}).strict().superRefine((v,ctx)=>{if(parseSong(v.content_raw).errors.length)ctx.addIssue({code:'custom',path:['content_raw'],message:'Unrecognized chord token'});});
export const songsQuery=page.extend({genre_id:z.string().uuid().optional(),rhythm_id:z.string().uuid().optional(),key:key.optional(),difficulty:z.enum(['basic','intermediate','advanced']).optional(),
  chords:z.string().max(300).optional(),sort:z.enum(['title','updated']).default('title'),status:z.enum(['draft','published','archived']).optional()});
export const taxonomyInput=z.object({name:z.string().trim().min(1).max(100),active:z.boolean().default(true)}).strict();
export const publishInput=z.object({rights_confirmed:z.literal(true)}).strict();
export const chordParams=z.object({id:z.string().uuid(),voicingId:z.string().uuid().optional()}).strict();
export const reviewAction=z.object({action:z.enum(['save','approve','reject','publish','unpublish','default']),version:z.number().int().min(0),payload:voicingInput.optional(),human_review:z.string().max(2000).default(''),human_confirmed:z.boolean().default(false),set_default:z.boolean().default(false)}).strict();
export const reviewValidate=z.object({name:z.string().max(30),payload:voicingInput}).strict();
export type SongInput=z.infer<typeof songInput>;
export type SongsQuery=z.infer<typeof songsQuery>;

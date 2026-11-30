import { z } from 'zod';
const uuid = z.string().uuid();
export const progressId = z.object({ id: uuid }).strict();
export const clockInput = z.object({ operation_id: uuid, kind: z.enum(['lesson','practice']), lesson_id: uuid.nullable() }).strict();
const base = { operation_id: uuid, elapsed_ms: z.number().int().min(0).max(14_400_000) };
export const blockProgress = z.object({ ...base,
  completed_block_ids: z.array(z.string().min(1).max(80)).max(50).refine(v => new Set(v).size === v.length),
}).strict();
export const practiceResult = z.object({ ...base, lesson_id: uuid.nullable(), practice_block_id: uuid.nullable(),
  chord_sequence: z.array(z.string().trim().min(1).max(30)).min(2).max(12),
  bpm: z.number().int().min(30).max(240).nullable(), beats_per_chord: z.union([z.literal(2),z.literal(4),z.literal(8),z.literal(16)]).nullable(),
  expected_changes: z.number().int().min(0).max(28800), successful_changes: z.number().int().min(0).max(28800),
  missed_changes: z.number().int().min(0).max(28800), confirmation: z.literal('manual'),
}).strict().superRefine((v,c) => {
  if (v.successful_changes + v.missed_changes !== v.expected_changes)
    c.addIssue({code:'custom',path:['missed_changes'],message:'Counts must add up'});
  // Studio permits tempo changes during a session. The final BPM is not an
  // average; bound by the maximum supported tempo, never invent a fixed-tempo score.
  const maximum = v.bpm!=null && v.beats_per_chord!=null ? Math.ceil(v.elapsed_ms * 240 / (60000 * v.beats_per_chord))+1:null;
  if ((v.bpm==null)!==(v.beats_per_chord==null) || (maximum!=null && v.expected_changes > maximum))
    c.addIssue({code:'custom',path:['expected_changes'],message:'Counts inconsistent with active duration and tempo'});
  if (v.practice_block_id && !v.lesson_id)
    c.addIssue({code:'custom',path:['lesson_id'],message:'Block requires lesson'});
});
export const historyQuery = z.object({page:z.coerce.number().int().min(1).max(10000).default(1),page_size:z.coerce.number().int().min(1).max(50).default(20)}).strict();
export const dailyQuery = z.object({ days:z.coerce.number().int().min(1).max(30).default(7) }).strict();

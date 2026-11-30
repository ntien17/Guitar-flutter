import { z } from 'zod';
import type { LessonContent, PublicLessonContent } from '../../../shared/lesson-content.js';
const contentByteLimit = 64 * 1024;
const contentBlockLimit = 50;
import { ApiError } from './api-error.js';

const text = (max: number) => z.string().trim().min(1).max(max);
const base = { id: z.string().uuid(), order: z.number().int().min(0).max(contentBlockLimit - 1) };
const chordData = z.object({
  name: text(30), positions: z.array(z.number().int().min(-1).max(24)).length(6),
  fingers: z.array(z.number().int().min(0).max(4)).length(6), base_fret: z.number().int().min(1).max(20),
  instructions: text(2000),
}).strict().superRefine((v, ctx) => {
  if (!v.positions.some(p => p >= 0)) ctx.addIssue({ code: 'custom', message: 'Chord must have a playable string' });
  v.positions.forEach((p, i) => {
    if (p > 0 && (p < v.base_fret || p > v.base_fret + 4))
      ctx.addIssue({ code: 'custom', path: ['positions', i], message: 'Fret must be inside the five-fret diagram window' });
    if (p <= 0 && v.fingers[i] !== 0 || p > 0 && v.fingers[i] === 0)
      ctx.addIssue({ code: 'custom', path: ['fingers', i], message: 'Finger must match fretted/open/muted string' });
  });
});
const quizData = z.object({
  question: text(2000), options: z.array(z.object({ id: z.string().uuid(), text: text(500) }).strict()).min(2).max(6),
  correct_option_id: z.string().uuid(), explanation: z.string().trim().max(2000),
}).strict().superRefine((v, ctx) => {
  if (new Set(v.options.map(o => o.id)).size !== v.options.length || new Set(v.options.map(o => o.text.toLocaleLowerCase())).size !== v.options.length)
    ctx.addIssue({ code: 'custom', path: ['options'], message: 'Unique choices required' });
  if (!v.options.some(o => o.id === v.correct_option_id)) ctx.addIssue({ code: 'custom', path: ['correct_option_id'], message: 'Answer must reference a choice' });
});
export const lessonContentSchema = z.object({
  version: z.literal(1), blocks: z.array(z.discriminatedUnion('type', [
    z.object({ ...base, type: z.literal('text'), data: z.object({ title: text(150), text: text(50000) }).strict() }).strict(),
    z.object({ ...base, type: z.literal('image'), data: z.object({ media_id: z.string().uuid(), alt: text(200), caption: z.string().trim().max(1000) }).strict() }).strict(),
    z.object({ ...base, type: z.literal('chord'), data: chordData }).strict(),
    z.object({ ...base, type: z.literal('quiz'), data: quizData }).strict(),
    z.object({ ...base, type: z.literal('practice'), data: z.object({ title: text(150), duration_seconds: z.number().int().min(5).max(3600), chords: z.array(text(30)).min(2).max(12).refine(v => new Set(v).size === v.length), target_changes: z.number().int().min(1).max(1000), instructions: text(2000) }).strict() }).strict(),
  ])).min(1).max(contentBlockLimit),
}).strict().superRefine((v, ctx) => {
  if (new Set(v.blocks.map(b => b.id)).size !== v.blocks.length) ctx.addIssue({ code: 'custom', path: ['blocks'], message: 'Duplicate block IDs' });
  if (v.blocks.some((b, i) => b.order !== i)) ctx.addIssue({ code: 'custom', path: ['blocks'], message: 'Orders must match array positions' });
  if (v.blocks.filter(b => b.type === 'chord').length > 12) ctx.addIssue({ code: 'custom', path: ['blocks'], message: 'At most 12 chord diagrams for legacy compatibility' });
  if (Buffer.byteLength(JSON.stringify(v), 'utf8') > contentByteLimit) ctx.addIssue({ code: 'custom', message: 'Content exceeds 64 KiB' });
});
export function parseBlocks(value: unknown): LessonContent {
  const result = lessonContentSchema.safeParse(value);
  if (!result.success) throw new ApiError(422, 'LESSON_CONTENT_INVALID', 'Lesson blocks are invalid.', result.error.issues.map(i => ({ path: `body.content.${i.path.join('.')}`, code: i.code })));
  return result.data;
}
export function publicBlocks(content: LessonContent): PublicLessonContent {
  return { version: 1, blocks: content.blocks.map(b => {
    if (b.type !== 'quiz') return b;
    const { correct_option_id: _answer, explanation: _explanation, ...data } = b.data;
    return { ...b, data };
  }) };
}
// Safe compatibility projection for the existing Markdown/step player. Answers
// and explanations are NEVER put in a client-readable legacy column.
export function blocksMarkdown(content: LessonContent): string {
  const source = content.blocks.map(b => {
    switch (b.type) {
      case 'text': return `## ${b.data.title}\n${b.data.text}`;
      case 'image': return `## ${b.data.alt}\n${b.data.caption || b.data.alt}`;
      case 'chord': return `## Hợp âm ${b.data.name}\n${b.data.instructions}\n\n\`\`\`chord\n${JSON.stringify({ name: b.data.name, positions: b.data.positions, fingers: b.data.fingers, base_fret: b.data.base_fret })}\n\`\`\``;
      case 'quiz': return `## Trắc nghiệm\n${b.data.question}\n${b.data.options.map(o => `- ${o.text}`).join('\n')}`;
      case 'practice': return `## ${b.data.title}\n${b.data.instructions}\n${b.data.chords.join(' → ')} · ${b.data.duration_seconds} giây · mục tiêu ${b.data.target_changes} lần chuyển.`;
    }
  }).join('\n\n');
  if (source.length > 50000) throw new ApiError(422, 'LESSON_CONTENT_INVALID', 'Compatibility instructions exceed 50000 characters.');
  return source;
}

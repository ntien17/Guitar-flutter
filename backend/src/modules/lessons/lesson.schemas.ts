import { z } from "zod";
import { lessonContentSchema } from '../../lib/lesson-blocks.js';

export const lessonColumns =
  "id,title,topic,level,duration_minutes,order_index,thumbnail_url,video_url,content_markdown,is_locked_by_default,created_at,description,status,cover_media_id";
export const lessonSummaryColumns =
  "id,title,topic,level,duration_minutes,order_index,is_locked_by_default,created_at,description,status,cover_media_id";
export const mediaColumns =
  "id,bucket_id,object_path,file_name,mime_type,size_bytes,created_at";
const fields = {
  title: z.string().trim().min(1).max(200),
  topic: z.string().trim().min(1).max(100),
  level: z.string().trim().min(1).max(50),
  duration_minutes: z.number().int().min(1).max(600),
  order_index: z.number().int().min(0).max(1_000_000),
  content_markdown: z.string().trim().min(1).max(50000),
  description: z.string().trim().max(2000),
  cover_media_id: z.string().uuid().nullable(),
  content: lessonContentSchema.nullable().optional(),
};
export const createLesson = z
  .object({
    ...fields,
    description: fields.description.default(""),
    cover_media_id: fields.cover_media_id.default(null),
    content_markdown: z.string().trim().max(50000).default(''),
  })
  .strict()
  .refine(v => !!v.content || !!v.content_markdown.trim(), { path: ['content_markdown'], message: 'Instructions or blocks required' });
export const patchLesson = z
  .object(fields)
  .partial()
  .extend({ status: z.enum(["draft", "archived"]).optional(), content_markdown: z.string().trim().max(50000).optional() })
  .strict()
  .refine(v => v.content != null || v.content_markdown === undefined || !!v.content_markdown.trim(), { path: ['content_markdown'], message: 'Instructions required without blocks' })
  .refine(
    (input) => Object.keys(input).length > 0,
    "At least one field is required",
  );
const pageFields = {
  page: z.coerce.number().int().min(1).max(10000).default(1),
  page_size: z.coerce.number().int().min(1).max(50).default(12),
  q: z.string().trim().max(100).default(""),
  level: z.string().trim().max(50).optional(),
  practice: z.enum(["fretboard"]).optional(),
};
export const pagination = z.object(pageFields).strict();
export const adminPagination = z
  .object({
    ...pageFields,
    status: z.enum(["draft", "published", "archived"]).optional(),
    sort: z.literal("newest").optional(),
  })
  .strict();
export const idParams = z.object({ id: z.string().uuid() }).strict();
export const empty = z.object({}).strict();
export const requestSchema = (
  body: z.ZodType = empty,
  params: z.ZodType = empty,
  query: z.ZodType = empty,
) => z.object({ body, params, query });
export type LessonInput = z.infer<typeof createLesson>;
export type LessonPatch = z.infer<typeof patchLesson>;
export type PageInput = z.infer<typeof adminPagination>;

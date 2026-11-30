import type { SupabaseClient } from "@supabase/supabase-js";
import { ApiError } from "../lib/api-error.js";
import { stage3Error } from "../lib/stage3-error.js";
import {
  lessonColumns,
  lessonSummaryColumns,
  type LessonInput,
  type LessonPatch,
  type PageInput,
} from "../modules/lessons/lesson.schemas.js";
import { MediaService } from "./media.service.js";
import { parseLessonContent } from "../lib/lesson-content.js";
import { blocksMarkdown, parseBlocks, publicBlocks } from '../lib/lesson-blocks.js';
import type { LessonContent } from '../../../shared/lesson-content.js';

export class LessonService {
  constructor(private readonly media = new MediaService()) {}
  private async contentShape(client: SupabaseClient) {
    const probes = await Promise.all([
      client.from('lessons').select('id,content').limit(0),
      client.from('lesson_content_media').select('lesson_id,media_id').limit(0),
    ]);
    if (probes.some(r => r.error)) throw new ApiError(503, 'LESSON_CONTENT_SCHEMA_UNAVAILABLE', 'Lesson Content schema awaits approval.');
  }
  async list(client: SupabaseClient, input: PageInput, admin: boolean) {
    const from = (input.page - 1) * input.page_size;
    let query = client
      .from("lessons")
      .select(lessonSummaryColumns, { count: "exact" });
    query = admin && input.sort === "newest"
      ? query.order("created_at", { ascending: false, nullsFirst: false })
      : query.order("order_index");
    query = query.order("id");
    if (!admin) query = query.eq("status", "published");
    else if (input.status) query = query.eq("status", input.status);
    if (input.level) query = query.eq("level", input.level);
    if (input.practice === "fretboard")
      query = query.ilike("content_markdown", "%```fretboard%");
    // Single ilike filter, not an interpolated PostgREST .or expression.
    if (input.q)
      query = query.ilike("title", `%${input.q.replace(/[\\%_]/g, "\\$&")}%`);
    const { data, count, error } = await query.range(
      from,
      from + input.page_size - 1,
    );
    if (error) throw stage3Error(error);
    const safe = (data ?? []).filter(
      (row) => admin || row.status === "published",
    );
    return {
      data: safe,
      meta: { page: input.page, page_size: input.page_size, total: count ?? 0 },
    };
  }
  async get(client: SupabaseClient, id: string, admin: boolean, protectedClient?: SupabaseClient) {
    let query = client.from("lessons").select(lessonColumns).eq("id", id);
    if (!admin) query = query.eq("status", "published");
    const { data, error } = await query.maybeSingle();
    if (error) throw stage3Error(error);
    if (!data || (!admin && data.status !== "published"))
      throw new ApiError(404, "LESSON_NOT_FOUND", "Lesson not found.");
    let content: LessonContent | null | undefined;
    if (protectedClient) content = await this.content(protectedClient, id, false, !admin);
    if (admin) return content == null ? data : { ...data, content };
    const learning = parseLessonContent(String(data.content_markdown ?? ""));
    return {
      ...data,
      content_markdown: learning.markdown,
      learning_content: learning,
      ...(content == null ? {} : { content: publicBlocks(content) }),
    };
  }
  private async content(client: SupabaseClient, id: string, required: boolean, published = false): Promise<LessonContent | null | undefined> {
    let query = client.from('lessons').select('id,content').eq('id', id);
    if (published) query = query.eq('status', 'published');
    const r = await query.maybeSingle();
    if (r.error && ['42703', 'PGRST204'].includes(r.error.code)) {
      if (!required) return undefined;
      throw new ApiError(503, 'LESSON_CONTENT_SCHEMA_UNAVAILABLE', 'Lesson Content schema awaits approval. Markdown lessons remain available.');
    }
    if (r.error) throw stage3Error(r.error);
    if (!r.data) throw new ApiError(404, 'LESSON_NOT_FOUND', 'Lesson not found.');
    if (required || r.data.content != null) await this.contentShape(client);
    return r.data.content == null ? null : parseBlocks(r.data.content);
  }
  private async validateBlocks(client: SupabaseClient, input: unknown) {
    const content = parseBlocks(input);
    const ids = new Set(content.blocks.flatMap(b => b.type === 'image' ? [b.data.media_id] : []));
    for (const id of ids) await this.cover(client, id);
    return content;
  }
  private async cover(client: SupabaseClient, id: string | null | undefined) {
    if (id) await this.media.download(client, id, true);
  }
  async create(client: SupabaseClient, input: LessonInput) {
    const { content: supplied, ...fields } = input;
    let content: LessonContent | null | undefined = supplied;
    if (supplied != null) {
      // Probe before INSERT; a pending migration must never leave a partial row.
      await this.contentShape(client);
      content = await this.validateBlocks(client, supplied);
      fields.content_markdown = blocksMarkdown(content);
    }
    parseLessonContent(fields.content_markdown);
    await this.cover(client, input.cover_media_id);
    const result = await client
      .from("lessons")
      .insert({ ...fields, ...(content == null ? {} : { content }), status: "draft" })
      .select(lessonColumns)
      .single();
    if (result.error) throw stage3Error(result.error);
    return content == null ? result.data : { ...result.data, content };
  }
  async patch(client: SupabaseClient, id: string, input: LessonPatch) {
    const { content: supplied, ...fields } = input;
    let content: LessonContent | null | undefined;
    if (supplied !== undefined) {
      await this.content(client, id, true);
      content = supplied === null ? null : await this.validateBlocks(client, supplied);
      if (content) fields.content_markdown = blocksMarkdown(content);
    } else if (fields.content_markdown !== undefined) {
      const stored = await this.content(client, id, false);
      if (stored) throw new ApiError(409, 'LESSON_CONTENT_EDITOR_REQUIRED', 'Use the block editor or explicitly clear content before replacing Markdown.');
    }
    const current = input.status ? await this.get(client, id, true) : undefined;
    if (fields.content_markdown !== undefined)
      parseLessonContent(fields.content_markdown);
    await this.cover(client, input.cover_media_id);
    let query = client
      .from("lessons")
      .update({ ...fields, ...(supplied === undefined ? {} : { content }) })
      .eq("id", id);
    // Legacy PATCH status remains supported, but must not overwrite a concurrent
    // publish/archive decision made after this request read the lesson.
    if (current) query = query.eq("status", current.status);
    const result = await query
      .select(lessonColumns)
      .maybeSingle();
    if (result.error) throw stage3Error(result.error);
    if (!result.data)
      throw new ApiError(
        current ? 409 : 404,
        current ? "DATA_CONFLICT" : "LESSON_NOT_FOUND",
        current ? "Lesson changed. Reload and retry." : "Lesson not found.",
      );
    return supplied === undefined ? result.data : { ...result.data, content };
  }
  async archive(client: SupabaseClient, id: string) {
    return this.patch(client, id, { status: "archived" });
  }
  async restore(client: SupabaseClient, id: string) {
    const current = await this.get(client, id, true, client);
    // Retrying a successful restore is harmless. Published lessons must use
    // the existing PATCH status=draft flow when an Admin wants to unpublish.
    if (current.status === "draft") return current;
    if (current.status !== "archived")
      throw new ApiError(409, "INVALID_LESSON_TRANSITION", "Only archived lessons can be restored to draft.");
    const { data, error } = await client.from("lessons")
      .update({ status: "draft" }).eq("id", id).eq("status", "archived")
      .select(lessonColumns).maybeSingle();
    if (error) throw stage3Error(error);
    if (!data)
      throw new ApiError(409, "DATA_CONFLICT", "Lesson changed. Reload and retry.");
    return data;
  }
  async publish(client: SupabaseClient, id: string) {
    const current = await this.get(client, id, true, client);
    const storedContent = 'content' in current ? current.content : null;
    if (storedContent) {
      const content = await this.validateBlocks(client, storedContent);
      if (blocksMarkdown(content) !== current.content_markdown)
        throw new ApiError(422, 'LESSON_CONTENT_INVALID', 'Instructions must match validated blocks. Save before publishing.');
    }
    const learning = parseLessonContent(String(current.content_markdown ?? ""));
    if (!learning.steps.length)
      throw new ApiError(
        422,
        "LESSON_INCOMPLETE",
        "Learning steps are required.",
      );
    if (current.status === "archived")
      throw new ApiError(
        409,
        "LESSON_ARCHIVED",
        "Save the archived lesson as a draft before publishing.",
      );
    if (
      !String(current.title ?? "").trim() ||
      !String(current.content_markdown ?? "").trim()
    ) {
      throw new ApiError(
        422,
        "LESSON_INCOMPLETE",
        "Title and instructions are required.",
      );
    }
    await this.cover(client, current.cover_media_id);
    let query = client
      .from("lessons")
      .update({ status: "published" })
      .eq("id", id)
      .eq("status", current.status)
      .eq("title", current.title)
      .eq("content_markdown", current.content_markdown);
    query = current.cover_media_id
      ? query.eq("cover_media_id", current.cover_media_id)
      : query.is("cover_media_id", null);
    if (storedContent) query = query.eq('content', JSON.stringify(storedContent));
    else if ('content' in current) query = query.is('content', null);
    const { data, error } = await query.select(lessonColumns).maybeSingle();
    if (error) throw stage3Error(error);
    if (!data)
      throw new ApiError(
        409,
        "DATA_CONFLICT",
        "Lesson changed during publication. Reload and retry.",
      );
    return data;
  }
}

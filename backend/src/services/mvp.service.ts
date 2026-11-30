import type { SupabaseClient } from "@supabase/supabase-js";
import { randomUUID } from "node:crypto";
import { parseLessonContent } from "../lib/lesson-content.js";
import { ApiError } from "../lib/api-error.js";
import { stage3Error } from "../lib/stage3-error.js";
import { LessonService } from "./lesson.service.js";
import type {
  ExerciseInput,
  PracticeInput,
} from "../modules/mvp/mvp.schemas.js";

type Row = Record<string, any>;
export const questionColumns =
  "id,type,question_text,from_chord,to_chord,audio_url,options,duration_seconds,lesson_id,is_published";
export function lessonSteps(
  content: string,
): { title: string; content: string }[] {
  return parseLessonContent(content).steps;
}

export function gradeAnswer(
  options: unknown,
  correct: unknown,
  answer: string,
) {
  if (
    !Array.isArray(options) ||
    !options.every((o) => typeof o === "string") ||
    typeof correct !== "string" ||
    !options.includes(correct)
  )
    throw new ApiError(
      409,
      "EXERCISE_NOT_READY",
      "Question is not configured for grading.",
    );
  if (!options.includes(answer))
    throw new ApiError(422, "VALIDATION_ERROR", "Choose an available option.");
  return {
    is_correct: answer === correct,
    score: answer === correct ? 100 : 0,
  };
}
export function elapsedSeconds(start: string, now = Date.now()): number {
  const elapsed = now - Date.parse(start);
  if (!Number.isFinite(elapsed) || elapsed < 0)
    throw new ApiError(
      409,
      "INVALID_SESSION_CLOCK",
      "Session clock is invalid.",
    );
  return Math.max(1, Math.min(14400, Math.floor(elapsed / 1000)));
}
function result<T extends { error: any; data: any }>(
  r: T,
): NonNullable<T["data"]> {
  if (r.error) throw stage3Error(r.error);
  return r.data ?? [];
}
export class MvpService {
  private lessons = new LessonService();
  async learning(c: SupabaseClient, uid: string, id: string) {
    const lesson = await this.lessons.get(c, id, false);
    const progress = result(
      await c
        .from("user_lesson_progress")
        .select("*")
        .eq("user_id", uid)
        .eq("lesson_id", id)
        .maybeSingle(),
    );
    const chords = result(
      await c
        .from("chords")
        .select("id,name,positions,fingers,base_fret,level")
        .order("name"),
    );
    const content = String(lesson.content_markdown);
    const learning = 'learning_content' in lesson ? lesson.learning_content : parseLessonContent(content);
    if (!content.trim())
      throw new ApiError(
        409,
        "LESSON_INCOMPLETE",
        "Lesson has no learning instructions.",
      );
    return {
      lesson,
      steps: learning.steps,
      goals: learning.goals,
      fretboards: learning.fretboards,
      chord_diagrams: learning.chords,
      progress: Array.isArray(progress) ? null : progress,
      chords: chords.filter((r: Row) =>
        new RegExp(
          `(^|[^A-Za-z])${String(r.name).replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}($|[^A-Za-z])`,
        ).test(content),
      ),
    };
  }
  async saveStep(
    c: SupabaseClient,
    system: SupabaseClient,
    uid: string,
    id: string,
    step: number,
    complete = false,
  ) {
    const data = await this.learning(c, uid, id);
    const last = Math.max(0, data.steps.length - 1);
    const current = Number(data.progress?.current_step ?? 0);
    if (step > last || step > current + 1 || (complete && current < last))
      throw new ApiError(
        409,
        "STEP_OUT_OF_ORDER",
        "Finish the preceding learning step first.",
      );
    const values = {
      user_id: uid,
      lesson_id: id,
      current_step: Math.max(current, step),
      is_completed: complete || data.progress?.is_completed === true,
      completed_at:
        data.progress?.completed_at ??
        (complete ? new Date().toISOString() : null),
    };
    // Conditional updates preserve completion and the furthest step under races.
    if (data.progress) {
      let update = system
        .from("user_lesson_progress")
        .update(values)
        .eq("user_id", uid)
        .eq("lesson_id", id)
        .eq("current_step", current);
      update =
        data.progress.is_completed == null
          ? update.is("is_completed", null)
          : update.eq("is_completed", data.progress.is_completed);
      const saved = result(await update.select().maybeSingle());
      if (Array.isArray(saved))
        throw new ApiError(409, "DATA_CONFLICT", "Progress changed; reload.");
      return saved;
    }
    const inserted = await system
      .from("user_lesson_progress")
      .insert(values)
      .select()
      .single();
    if (inserted.error?.code === "23505")
      throw new ApiError(409, "DATA_CONFLICT", "Progress changed; reload.");
    return result(inserted);
  }
  async exercises(
    c: SupabaseClient,
    query: { page: number; page_size: number; q: string; lesson_id?: string },
    admin = false,
  ) {
    let q = c
      .from("exercises")
      .select(admin ? "*" : questionColumns, { count: "exact" })
      .order("id");
    if (!admin) {
      const lessons: Row[] = result(
        await c.from("lessons").select("id").eq("status", "published"),
      );
      const ids = lessons
        .map((r) => String(r.id))
        .filter((id) => /^[0-9a-f-]{36}$/i.test(id));
      q = q
        .eq("is_published", true)
        .or(
          `lesson_id.is.null${ids.length ? `,lesson_id.in.(${ids.join(",")})` : ""}`,
        );
    }
    if (query.lesson_id) q = q.eq("lesson_id", query.lesson_id);
    if (query.q)
      q = q.ilike("question_text", `%${query.q.replace(/[%_\\]/g, "\\$&")}%`);
    const r = await q.range(
      (query.page - 1) * query.page_size,
      query.page * query.page_size - 1,
    );
    return {
      data: result(r),
      pagination: {
        page: query.page,
        page_size: query.page_size,
        total: r.count ?? 0,
      },
    };
  }
  async answer(
    c: SupabaseClient,
    system: SupabaseClient,
    uid: string,
    id: string,
    answer: string,
    requestId: string,
  ) {
    // Establish publication + RLS visibility before using the privileged answer key.
    const visible = result(
      await c
        .from("exercises")
        .select("id")
        .eq("id", id)
        .eq("is_published", true)
        .maybeSingle(),
    );
    if (Array.isArray(visible))
      throw new ApiError(404, "EXERCISE_NOT_FOUND", "Question not found.");
    const row = result(
      await system
        .from("exercises")
        .select("id,options,correct_answer,explanation,is_published,lesson_id")
        .eq("id", id)
        .eq("is_published", true)
        .single(),
    );
    if (row.lesson_id) await this.lessons.get(c, row.lesson_id, false);
    const grade = gradeAnswer(row.options, row.correct_answer, answer);
    const previous = result(
      await c
        .from("exercise_attempts")
        .select("*")
        .eq("id", requestId)
        .eq("user_id", uid)
        .maybeSingle(),
    );
    if (!Array.isArray(previous)) {
      if (previous.exercise_id !== id || previous.answer !== answer)
        throw new ApiError(409, "DATA_CONFLICT", "Request ID already used.");
      return {
        ...previous,
        correct_answer: row.correct_answer,
        explanation: row.explanation,
      };
    }
    const r = await system
      .from("exercise_attempts")
      .insert({
        id: requestId,
        user_id: uid,
        exercise_id: id,
        answer,
        ...grade,
      })
      .select()
      .single();
    if (r.error?.code === "23505")
      throw new ApiError(
        409,
        "DATA_CONFLICT",
        "Submission already received; retry with the same request ID.",
      );
    return {
      ...result(r),
      correct_answer: row.correct_answer,
      explanation: row.explanation,
    };
  }
  async saveExercise(c: SupabaseClient, input: ExerciseInput, id?: string) {
    const r = id
      ? await c.from("exercises").update(input).eq("id", id).select().single()
      : await c.from("exercises").insert(input).select().single();
    return result(r);
  }
  async progress(c: SupabaseClient, uid: string) {
    const [l, p, a, s] = await Promise.all([
      c
        .from("lessons")
        .select("id,title,level,duration_minutes")
        .eq("status", "published")
        .order("order_index"),
      c.from("user_lesson_progress").select("*").eq("user_id", uid),
      c
        .from("exercise_attempts")
        .select("id,exercise_id,is_correct,score,created_at")
        .eq("user_id", uid)
        .order("created_at", { ascending: false })
        .limit(1000),
      c
        .from("practice_sessions")
        .select("*")
        .eq("user_id", uid)
        .gt("duration_seconds", 0)
        .order("practiced_at", { ascending: false })
        .limit(1000),
    ]);
    const lessons: Row[] = result(l),
      progress: Row[] = result(p),
      attempts: Row[] = result(a),
      practice: Row[] = result(s);
    const visible = new Set(lessons.map((r) => r.id));
    return {
      total_lessons: lessons.length,
      completed_lessons: progress.filter(
        (r) => r.is_completed && visible.has(r.lesson_id),
      ).length,
      practice_minutes: Math.floor(
        practice.reduce((n, r) => n + r.duration_seconds, 0) / 60,
      ),
      average_score: attempts.length
        ? Math.round(
            attempts.reduce((n, r) => n + r.score, 0) / attempts.length,
          )
        : 0,
      lessons: lessons.map((r) => ({
        ...r,
        ...progress.find((p) => p.lesson_id === r.id),
        lesson_id: r.id,
      })),
      attempts,
      practice,
      recommended: lessons
        .filter(
          (l) => !progress.some((p) => p.lesson_id === l.id && p.is_completed),
        )
        .slice(0, 4),
      recent_practice: practice.slice(0, 3).map((r) => ({
        ...r,
        label: r.notes || r.exercise_type,
        created_at: r.practiced_at,
      })),
      history_limit: 1000,
    };
  }
  async lessonProgress(c: SupabaseClient, uid: string) {
    return result(
      await c
        .from("user_lesson_progress")
        .select("lesson_id,is_completed,current_step,completed_at")
        .eq("user_id", uid),
    );
  }
  async catalog(c: SupabaseClient, table: "chords" | "songs", id?: string) {
    if (id) {
      const r = result(
        await c.from(table).select("*").eq("id", id).maybeSingle(),
      );
      if (Array.isArray(r))
        throw new ApiError(404, "NOT_FOUND", "Item not found.");
      return r;
    }
    return result(
      await c
        .from(table)
        .select("*")
        .order(table === "chords" ? "name" : "title")
        .limit(500),
    );
  }
  private async favoriteTarget(
    c: SupabaseClient,
    type: string,
    id: string,
  ): Promise<Row | null> {
    const table = (
      {
        lesson: "lessons",
        chord: "chords",
        song: "songs",
        exercise: "exercises",
      } as Record<string, string>
    )[type]!;
    let q = c
      .from(table)
      .select(
        type === "chord"
          ? "id,name"
          : type === "exercise"
            ? "id,question_text"
            : "id,title",
      )
      .eq("id", id);
    if (type === "lesson" || type === "song") q = q.eq("status", "published");
    if (type === "exercise") q = q.eq("is_published", true);
    const row = result(await q.maybeSingle());
    return Array.isArray(row) ? null : row;
  }
  async favorites(c: SupabaseClient, uid: string) {
    const rows: Row[] = result(
      await c
        .from("favorites")
        .select("*")
        .eq("user_id", uid)
        .order("created_at", { ascending: false })
        .limit(500),
    );
    // Four bounded catalog reads instead of one HTTP round trip per favorite.
    const items = new Map<string, Row>();
    await Promise.all(
      ["lesson", "chord", "song", "exercise"].map(async (type) => {
        const ids = rows
          .filter((r) => r.item_type === type)
          .map((r) => r.item_id);
        if (!ids.length) return;
        const table = (
          {
            lesson: "lessons",
            chord: "chords",
            song: "songs",
            exercise: "exercises",
          } as Record<string, string>
        )[type]!;
        let q = c
          .from(table)
          .select(
            type === "chord"
              ? "id,name"
              : type === "exercise"
                ? "id,question_text"
                : "id,title",
          )
          .in("id", ids);
        if (type === "lesson" || type === "song") q = q.eq("status", "published");
        if (type === "exercise") q = q.eq("is_published", true);
        for (const item of result(await q))
          items.set(`${type}:${item.id}`, item);
      }),
    );
    const hydrated = rows.map((r) => {
      const item = items.get(`${r.item_type}:${r.item_id}`);
      const paths: Record<string, string> = {
        lesson: `/lessons/${r.item_id}`,
        chord: `/chords?name=${encodeURIComponent(item?.name ?? "")}`,
        song: `/songs/${r.item_id}`,
        exercise: "/exercises",
      };
      return item
        ? {
            ...r,
            title: item.title ?? item.name ?? item.question_text,
            path: paths[r.item_type],
            item_type_label: r.item_type,
          }
        : null;
    });
    return hydrated.filter(Boolean);
  }
  async favorite(
    c: SupabaseClient,
    uid: string,
    value: { item_type: string; item_id: string },
  ) {
    if (!(await this.favoriteTarget(c, value.item_type, value.item_id)))
      throw new ApiError(404, "NOT_FOUND", "Item not found.");
    const r = await c
      .from("favorites")
      .insert({ user_id: uid, ...value })
      .select()
      .single();
    if (r.error?.code === "23505")
      return result(
        await c
          .from("favorites")
          .select("*")
          .eq("user_id", uid)
          .eq("item_type", value.item_type)
          .eq("item_id", value.item_id)
          .single(),
      );
    return result(r);
  }
  async unfavorite(c: SupabaseClient, uid: string, id: string) {
    result(await c.from("favorites").delete().eq("user_id", uid).eq("id", id));
  }
  async activePractice(c: SupabaseClient, uid: string) {
    const modern = await c.from('practice_sessions').select('*').eq('user_id',uid)
      .eq('duration_seconds',0).is('completed_at',null).order('practiced_at',{ascending:false}).limit(1).maybeSingle();
    if (!modern.error) return modern.data;
    if (!['42703','PGRST204'].includes(modern.error.code)) throw stage3Error(modern.error);
    // Pre-5.4 compatibility while the review-only migration is not installed.
    const r = result(
      await c
        .from("practice_sessions")
        .select("*")
        .eq("user_id", uid)
        .eq("duration_seconds", 0)
        .order("practiced_at", { ascending: false })
        .limit(1)
        .maybeSingle(),
    );
    return Array.isArray(r) ? null : r;
  }
  async startPractice(
    c: SupabaseClient,
    system: SupabaseClient,
    uid: string,
    value: PracticeInput,
  ) {
    const active = await this.activePractice(c, uid);
    if (active) return active;
    if (value.practice_config) {
      const chords = result(
        await c
          .from("chords")
          .select("id")
          .in("id", value.practice_config.chord_ids),
      );
      if (chords.length !== value.practice_config.chord_ids.length)
        throw new ApiError(
          422,
          "CHORD_NOT_FOUND",
          "Select existing catalog chords.",
        );
    }
    const r = await system
      .from("practice_sessions")
      .insert({
        id: randomUUID(),
        user_id: uid,
        ...value,
        duration_seconds: 0,
        success_count: 0,
        total_attempts: 0,
        score_percent: 0,
      })
      .select()
      .single();
    if (r.error?.code === "23505") return this.activePractice(c, uid);
    return result(r);
  }
  async finishPractice(
    c: SupabaseClient,
    system: SupabaseClient,
    uid: string,
    id: string,
  ) {
    const row = result(
      await c
        .from("practice_sessions")
        .select("*")
        .eq("user_id", uid)
        .eq("id", id)
        .maybeSingle(),
    );
    if (Array.isArray(row))
      throw new ApiError(404, "NOT_FOUND", "Session not found.");
    if (row.duration_seconds > 0 || row.completed_at != null) return row;
    result(
      await system
        .from("practice_sessions")
        .update({
          duration_seconds: Math.min(
            elapsedSeconds(row.practiced_at),
            row.practice_config?.target_seconds ?? 14400,
          ),
        })
        .eq("user_id", uid)
        .eq("id", id)
        .eq("duration_seconds", 0),
    );
    return result(
      await c
        .from("practice_sessions")
        .select("*")
        .eq("user_id", uid)
        .eq("id", id)
        .single(),
    );
  }
}

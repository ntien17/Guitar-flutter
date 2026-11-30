import { z } from "zod";
export const uuid = z.string().uuid();
export const id = z.object({ id: uuid }).strict();
export const curriculumSlug = z
  .object({ slug: z.string().regex(/^[a-z0-9-]{1,80}$/) })
  .strict();
export const page = z
  .object({
    page: z.coerce.number().int().min(1).max(10000).default(1),
    page_size: z.coerce.number().int().min(1).max(50).default(20),
    q: z.string().trim().max(100).default(""),
  })
  .strict();
export const exerciseQuery = page.extend({ lesson_id: uuid.optional() });
export const exercise = z
  .object({
    type: z.enum([
      "chord_transition",
      "chord_recognition",
      "rhythm_recognition",
    ]),
    question_text: z.string().trim().min(1).max(2000),
    options: z
      .array(z.string().trim().min(1).max(500))
      .min(2)
      .max(6)
      .refine((a) => new Set(a).size === a.length),
    correct_answer: z.string().trim().min(1).max(500),
    explanation: z.string().trim().max(4000).default(""),
    from_chord: z.string().trim().max(30).nullable().default(null),
    to_chord: z.string().trim().max(30).nullable().default(null),
    audio_url: z.string().url().startsWith("https://").nullable().default(null),
    duration_seconds: z.number().int().min(5).max(3600).default(30),
    lesson_id: uuid.nullable().default(null),
    is_published: z.boolean().default(false),
  })
  .strict()
  .refine(
    (v) => v.options.includes(v.correct_answer),
    "Answer must match an option",
  );
export const answer = z
  .object({ answer: z.string().min(1).max(500), request_id: uuid })
  .strict();
export const step = z
  .object({ step_index: z.number().int().min(0).max(500) })
  .strict();
export const favorite = z
  .object({
    item_type: z.enum(["lesson", "chord", "song", "exercise"]),
    item_id: uuid,
  })
  .strict();
export const chordDiagram = z
  .object({
    name: z.string().trim().min(1).max(30),
    level: z.enum(["basic", "intermediate", "advanced"]),
    positions: z.array(z.number().int().min(-1).max(24)).length(6),
    fingers: z.array(z.number().int().min(0).max(4)).length(6),
    base_fret: z.number().int().min(1).max(20).default(1),
  })
  .strict();
export const guidedPractice = z
  .object({
    chord_ids: z
      .array(uuid)
      .min(2)
      .max(8)
      .refine((a) => new Set(a).size === a.length),
    target_seconds: z.number().int().min(30).max(1800),
    interval_seconds: z.number().int().min(1).max(30),
  })
  .strict();
export const practice = z
  .object({
    exercise_type: z.enum(["chord_transition", "metronome", "tuner", "free"]),
    notes: z.string().trim().max(500).default(""),
    practice_config: guidedPractice.optional(),
  })
  .strict()
  .refine(
    (v) => !v.practice_config || v.exercise_type === "chord_transition",
    "Guided settings require chord transition practice.",
  );
export type PracticeInput = z.infer<typeof practice>;
export const userStatus = z
  .object({ status: z.enum(["active", "blocked"]) })
  .strict();
export type ExerciseInput = z.infer<typeof exercise>;

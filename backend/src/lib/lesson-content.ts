import { z } from "zod";
import { ApiError } from "./api-error.js";

const chord = z
  .object({
    name: z.string().trim().min(1).max(30),
    positions: z.array(z.number().int().min(-1).max(24)).length(6),
    fingers: z.array(z.number().int().min(0).max(4)).length(6),
    base_fret: z.number().int().min(1).max(20).default(1),
  })
  .strict();
const fretboard = z
  .object({
    title: z.string().trim().min(1).max(120),
    positions: z
      .array(
        z
          .object({
            string: z.number().int().min(1).max(6),
            fret: z.number().int().min(0).max(24),
            label: z.string().min(1).max(20),
            finger: z.number().int().min(0).max(4).optional(),
          })
          .strict(),
      )
      .min(2)
      .max(64),
  })
  .strict();

// Structured diagrams live in standard fenced Markdown, preserving all existing
// lesson columns. They are data, never HTML, executable scripts or remote URLs.
export function parseLessonContent(source: string) {
  const chords: z.infer<typeof chord>[] = [],
    fretboards: z.infer<typeof fretboard>[] = [];
  const markdown = source
    .replace(
      /^```(chord|fretboard)\s*\r?\n([\s\S]*?)^```\s*$/gm,
      (_block, kind: string, body: string) => {
        try {
          if (kind === "chord") chords.push(chord.parse(JSON.parse(body)));
          else fretboards.push(fretboard.parse(JSON.parse(body)));
        } catch {
          throw new ApiError(
            422,
            "LESSON_CONTENT_INVALID",
            "A chord or fretboard block is invalid.",
          );
        }
        return "";
      },
    )
    .trim();
  if (chords.length > 12 || fretboards.length > 8)
    throw new ApiError(422, "LESSON_CONTENT_INVALID", "Too many diagrams.");
  const sections = markdown
    .split(/^##\s+/m)
    .map((s) => s.trim())
    .filter(Boolean);
  const goals: string[] = [];
  const steps = sections.flatMap((s, i) => {
    const n = s.indexOf("\n");
    const title =
      n < 0
        ? `Bước ${i + 1}`
        : s
            .slice(0, n)
            .replace(/^#+\s*/, "")
            .trim();
    const content = n < 0 ? s : s.slice(n + 1).trim() || s;
    if (title.toLocaleLowerCase("vi") === "mục tiêu") {
      goals.push(
        ...content
          .split("\n")
          .map((s) => s.replace(/^[-*]\s*/, "").trim())
          .filter(Boolean),
      );
      return [];
    }
    return [{ title, content }];
  });
  if (steps.length > 500)
    throw new ApiError(
      422,
      "LESSON_CONTENT_INVALID",
      "At most 500 learning steps are supported.",
    );
  return { markdown, goals, steps, chords, fretboards };
}

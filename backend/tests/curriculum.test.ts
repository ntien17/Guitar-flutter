import { test } from "node:test";
import assert from "node:assert/strict";
import { parseLessonContent } from "../src/lib/lesson-content.js";
import {
  guitarCurriculum,
  curriculumChords,
} from "../src/content/guitar_curriculum.js";
import { createLesson } from "../src/modules/lessons/lesson.schemas.js";
import { exercise, practice } from "../src/modules/mvp/mvp.schemas.js";

test("curriculum contains validated real lessons, objectives, steps, diagrams and answer explanations", () => {
  assert.equal(guitarCurriculum.length, 21);
  assert.equal(new Set(guitarCurriculum.map((l) => l.slug)).size, 21);
  let questions = 0;
  for (const entry of guitarCurriculum) {
    assert.equal(
      createLesson.safeParse(entry.lesson).success,
      true,
      entry.slug,
    );
    const content = parseLessonContent(entry.lesson.content_markdown);
    assert.ok(content.goals.length >= 2, entry.slug);
    assert.ok(content.steps.length >= 3, entry.slug);
    assert.ok(!content.markdown.includes("```chord"));
    for (const q of entry.questions) {
      assert.equal(
        exercise.safeParse({ ...q, lesson_id: null }).success,
        true,
        entry.slug,
      );
      assert.ok(q.explanation.length > 30);
      questions++;
    }
  }
  assert.equal(questions, 42);
  assert.equal(curriculumChords.length, 6);
});
test("all scale and finger exercise labels match standard tuning", () => {
  const pc = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"];
  const open = [0, 64, 59, 55, 50, 45, 40];
  for (const entry of guitarCurriculum)
    for (const pattern of parseLessonContent(entry.lesson.content_markdown)
      .fretboards)
      for (const position of pattern.positions) {
        assert.equal(
          position.label,
          pc[(open[position.string]! + position.fret) % 12],
          `${entry.slug}: ${position.string}:${position.fret}`,
        );
      }
});
test("rich content rejects malformed diagrams and extracts objectives without consuming instructions", () => {
  assert.throws(
    () => parseLessonContent('```chord\n{"name":"bad","positions":[1]}\n```'),
    { code: "LESSON_CONTENT_INVALID" },
  );
  assert.throws(
    () =>
      parseLessonContent(
        '```fretboard\n{"title":"bad","positions":[{"string":7,"fret":1,"label":"C"}]}\n```',
      ),
    { code: "LESSON_CONTENT_INVALID" },
  );
  const content = parseLessonContent(
    "## Mục tiêu\n- Play slowly\n## First\nPlay C\n## Second\nPlay G",
  );
  assert.deepEqual(content.goals, ["Play slowly"]);
  assert.deepEqual(
    content.steps.map((s) => s.title),
    ["First", "Second"],
  );
});
test("guided practice validates settings without accepting performance scores", () => {
  const id = "11111111-1111-4111-8111-111111111111",
    other = "22222222-2222-4222-8222-222222222222";
  const valid = {
    exercise_type: "chord_transition",
    practice_config: {
      chord_ids: [id, other],
      target_seconds: 120,
      interval_seconds: 8,
    },
  };
  assert.equal(practice.safeParse(valid).success, true);
  assert.equal(
    practice.safeParse({ ...valid, score_percent: 100 }).success,
    false,
  );
  assert.equal(
    practice.safeParse({ ...valid, exercise_type: "free" }).success,
    false,
  );
  assert.equal(
    practice.safeParse({
      ...valid,
      practice_config: { ...valid.practice_config, chord_ids: [id, id] },
    }).success,
    false,
  );
  assert.equal(
    practice.safeParse({
      ...valid,
      practice_config: { ...valid.practice_config, interval_seconds: 0 },
    }).success,
    false,
  );
});

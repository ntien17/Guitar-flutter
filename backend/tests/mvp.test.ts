import { test } from "node:test";
import assert from "node:assert/strict";
import request from "supertest";
import { createApp } from "../src/app.js";
import { parseEnv } from "../src/config/env.js";
import { SupabaseClientFactory } from "../src/lib/supabase.js";
import {
  elapsedSeconds,
  gradeAnswer,
  lessonSteps,
} from "../src/services/mvp.service.js";
import { exercise, answer, practice } from "../src/modules/mvp/mvp.schemas.js";

const a = "11111111-1111-4111-8111-111111111111",
  b = "22222222-2222-4222-8222-222222222222";
const lesson = "33333333-3333-4333-8333-333333333333",
  question = "44444444-4444-4444-8444-444444444444",
  attempt = "55555555-5555-4555-8555-555555555555";
function setup(approved = true) {
  const rows: Record<string, any[]> = {
    user_access: [
      { user_id: a, role: "admin", status: "active" },
      { user_id: b, role: "user", status: "active" },
    ],
    lessons: [
      {
        id: lesson,
        title: "Lesson",
        content_markdown: "## First\nDo this.\n## Second\nThen that.",
        status: "published",
      },
    ],
    chords: [],
    exercises: [
      {
        id: question,
        question_text: "Choose C",
        type: "chord_recognition",
        options: ["C", "D"],
        correct_answer: "C",
        explanation: "C major",
        is_published: true,
        lesson_id: null,
      },
    ],
    exercise_attempts: [],
    user_lesson_progress: [],
    practice_sessions: [],
    favorites: [],
  };
  const calls: {
    table: string;
    method: string;
    uid: string;
    body: any;
    query: URLSearchParams;
  }[] = [];
  const config = parseEnv({
    NODE_ENV: "test",
    CORS_ORIGINS: "http://localhost:5173",
    SUPABASE_URL: "https://example.supabase.co",
    SUPABASE_PUBLIC_KEY: "sb_publishable_test",
    SUPABASE_ADMIN_KEY: "sb_secret_test",
    ACCESS_SOURCE: "user_access",
    STAGE3_READ_ENABLED: "true",
    STAGE3_WRITE_ENABLED: "true",
    STAGE3_SCHEMA_APPROVED: "true",
    MVP_SCHEMA_APPROVED: String(approved),
  });
  const clients = new SupabaseClientFactory(config, async (input, init) => {
    const url = new URL(String(input));
    const h = new Headers(init?.headers);
    const token = h.get("Authorization")?.replace("Bearer ", "");
    const uid =
      token === "e30.e30.usera"
        ? a
        : token === "e30.e30.userb"
          ? b
          : token === "admin"
            ? a
            : token === "blocked"
              ? b
              : token === "sb_secret_test"
                ? "service"
                : "";
    const json = (data: any, status = 200) =>
      new Response(JSON.stringify(data), {
        status,
        headers: {
          "Content-Type": "application/json",
          "Content-Range": `0-19/${Array.isArray(data) ? data.length : 1}`,
        },
      });
    if (url.pathname === "/auth/v1/user")
      return uid && uid !== "service"
        ? json({
            id: uid,
            email: "test@example.invalid",
            app_metadata: {},
            user_metadata: {},
            aud: "authenticated",
            created_at: "2026-01-01T00:00:00Z",
          })
        : json({ message: "invalid token" }, 401);
    const table = url.pathname.split("/").at(-1)!;
    const method = init?.method ?? "GET";
    const body = init?.body ? JSON.parse(String(init.body)) : null;
    calls.push({ table, method, uid, body, query: url.searchParams });
    if (!rows[table]) return json({ code: "42P01" }, 404);
    let found = rows[table]!.filter((row) =>
      [
        "exercise_attempts",
        "practice_sessions",
        "user_lesson_progress",
        "favorites",
      ].includes(table) && uid !== "service"
        ? row.user_id === uid
        : true,
    );
    for (const [key, value] of url.searchParams) {
      if (value.startsWith("in.("))
        found = found.filter((r) =>
          value.slice(4, -1).split(",").includes(String(r[key])),
        );
      if (value.startsWith("eq."))
        found = found.filter((r) => String(r[key]) === value.slice(3));
      if (value === "is.null") found = found.filter((r) => r[key] == null);
      if (value.startsWith("gt."))
        found = found.filter((r) => r[key] > Number(value.slice(3)));
    }
    if (method === "POST") {
      if (body.user_id && uid !== "service" && body.user_id !== uid)
        return json({ code: "42501" }, 403);
      if (
        rows[table]!.some(
          (r) =>
            (r.id === body.id && body.id) ||
            (table === "favorites" &&
              r.user_id === body.user_id &&
              r.item_type === body.item_type &&
              r.item_id === body.item_id),
        )
      )
        return json({ code: "23505" }, 409);
      const row = {
        id: body.id ?? crypto.randomUUID(),
        created_at: new Date().toISOString(),
        practiced_at: new Date(Date.now() - 120000).toISOString(),
        ...body,
      };
      rows[table]!.push(row);
      found = [row];
    }
    if (method === "PATCH") found.forEach((r) => Object.assign(r, body));
    if (method === "DELETE")
      rows[table] = rows[table]!.filter((r) => !found.includes(r));
    const columns = url.searchParams.get("select");
    const data = found.map((r) =>
      columns && columns !== "*"
        ? Object.fromEntries(columns.split(",").map((k) => [k, r[k] ?? null]))
        : { ...r },
    );
    return json(h.get("Accept")?.includes("object") ? (data[0] ?? null) : data);
  });
  const app = createApp(config, {
    clients,
    access: {
      async resolve(user) {
        return {
          source: "trusted_server",
          role: user.id === a ? "admin" : "user",
          status:
            rows.user_access!.find((r) => r.user_id === user.id)?.status ??
            "blocked",
        };
      },
    },
  });
  return { app, rows, calls };
}
test("grading is computed from the private key, never from a client score", () => {
  assert.deepEqual(gradeAnswer(["C", "D"], "C", "D"), {
    is_correct: false,
    score: 0,
  });
  assert.deepEqual(gradeAnswer(["C", "D"], "C", "C"), {
    is_correct: true,
    score: 100,
  });
  assert.throws(() => gradeAnswer(["C", "D"], "C", "forged"));
  assert.throws(() => gradeAnswer(null, null, "C"));
  assert.equal(
    answer.safeParse({ answer: "C", request_id: attempt, score: 100 }).success,
    false,
  );
  assert.equal(
    practice.safeParse({ exercise_type: "free", duration_seconds: 9999 })
      .success,
    false,
  );
});
test("step derivation and server session duration handle boundaries", () => {
  assert.equal(lessonSteps("## One\nPlay C\n## Two\nPlay G").length, 2);
  assert.equal(lessonSteps("Simple instruction").length, 1);
  assert.equal(
    elapsedSeconds("2026-01-01T00:00:00Z", Date.parse("2026-01-01T00:02:00Z")),
    120,
  );
  assert.equal(
    elapsedSeconds("2026-01-01T00:00:00Z", Date.parse("2026-01-02T00:00:00Z")),
    14400,
  );
  assert.throws(() => elapsedSeconds("bad"));
});
test("Admin question validation requires unique choices and a matching answer", () => {
  assert.equal(
    exercise.safeParse({
      type: "chord_recognition",
      question_text: "?",
      options: ["C", "D"],
      correct_answer: "X",
    }).success,
    false,
  );
  assert.equal(
    exercise.safeParse({
      type: "chord_recognition",
      question_text: "?",
      options: ["C", "C"],
      correct_answer: "C",
    }).success,
    false,
  );
});
test("HTTP learning routes reject missing/expired JWT, role tampering and invalid fields", async () => {
  const { app } = setup();
  await request(app).get("/api/v1/me/progress").expect(401);
  await request(app)
    .get("/api/v1/me/progress")
    .auth("expired", { type: "bearer" })
    .expect(401);
  await request(app)
    .get("/api/v1/admin/users")
    .auth("e30.e30.userb", { type: "bearer" })
    .expect(403);
  await request(app)
    .post(`/api/v1/exercises/${question}/answer`)
    .auth("e30.e30.userb", { type: "bearer" })
    .send({ answer: "C", request_id: attempt, score: 100 })
    .expect(422);
  await request(app)
    .post("/api/v1/me/practice/start")
    .auth("e30.e30.userb", { type: "bearer" })
    .send({ exercise_type: "free", user_id: a })
    .expect(422);
});
test("HTTP exercise API hides answer key and saves idempotent server-graded results", async () => {
  const { app, rows } = setup();
  const list = await request(app)
    .get("/api/v1/exercises")
    .auth("e30.e30.userb", { type: "bearer" })
    .expect(200);
  assert.equal(list.body.data[0].correct_answer, undefined);
  assert.equal(list.body.data[0].explanation, undefined);
  for (let i = 0; i < 2; i++) {
    const r = await request(app)
      .post(`/api/v1/exercises/${question}/answer`)
      .auth("e30.e30.userb", { type: "bearer" })
      .send({ answer: "D", request_id: attempt })
      .expect(200);
    assert.equal(r.body.data.score, 0);
    assert.equal(r.body.data.correct_answer, "C");
  }
  assert.equal(rows.exercise_attempts!.length, 1);
  assert.equal(rows.exercise_attempts![0].user_id, b);
});
test("HTTP progress enforces step order and preserves completion", async () => {
  const { app, rows } = setup();
  await request(app)
    .post(`/api/v1/me/lessons/${lesson}/complete`)
    .auth("e30.e30.userb", { type: "bearer" })
    .send({})
    .expect(409);
  await request(app)
    .patch(`/api/v1/me/lessons/${lesson}/progress`)
    .auth("e30.e30.userb", { type: "bearer" })
    .send({ step_index: 1 })
    .expect(200);
  await request(app)
    .post(`/api/v1/me/lessons/${lesson}/complete`)
    .auth("e30.e30.userb", { type: "bearer" })
    .send({})
    .expect(200);
  assert.equal(rows.user_lesson_progress![0].is_completed, true);
  await request(app)
    .patch(`/api/v1/me/lessons/${lesson}/progress`)
    .auth("e30.e30.userb", { type: "bearer" })
    .send({ step_index: 0 })
    .expect(200);
  assert.equal(rows.user_lesson_progress![0].is_completed, true);
  assert.equal(rows.user_lesson_progress![0].current_step, 1);
});
test("HTTP practice uses a server clock and isolates simultaneous user contexts", async () => {
  const { app, rows, calls } = setup();
  const runs = await Promise.all(
    ["e30.e30.usera", "e30.e30.userb"].map((token) =>
      request(app)
        .post("/api/v1/me/practice/start")
        .auth(token, { type: "bearer" })
        .send({ exercise_type: "free", notes: "Guitar" })
        .expect(200),
    ),
  );
  assert.equal(rows.practice_sessions!.length, 2);
  await request(app)
    .post(`/api/v1/me/practice/${runs[0]!.body.data.id}/finish`)
    .auth("e30.e30.userb", { type: "bearer" })
    .send({})
    .expect(404);
  const finished = await request(app)
    .post(`/api/v1/me/practice/${runs[1]!.body.data.id}/finish`)
    .auth("e30.e30.userb", { type: "bearer" })
    .send({})
    .expect(200);
  assert.equal(finished.body.data.duration_seconds, 120);
  assert.equal(finished.body.data.score_percent, 0);
  assert.ok(
    calls
      .filter((c) => c.table === "practice_sessions" && c.method === "GET")
      .every((c) => c.query.get("user_id") === `eq.${c.uid}`),
  );
});
test("MVP mutation gate remains closed without approval", async () => {
  const { app, rows } = setup(false);
  await request(app)
    .post("/api/v1/me/practice/start")
    .auth("e30.e30.userb", { type: "bearer" })
    .send({ exercise_type: "free" })
    .expect(503);
  assert.equal(rows.practice_sessions!.length, 0);
});
test("HTTP favorites are idempotent and another user cannot remove the owner item", async () => {
  const { app, rows } = setup();
  for (let i = 0; i < 2; i++)
    await request(app)
      .post("/api/v1/me/favorites")
      .auth("e30.e30.userb", { type: "bearer" })
      .send({ item_type: "lesson", item_id: lesson })
      .expect(200);
  assert.equal(rows.favorites!.length, 1);
  const list = await request(app)
    .get("/api/v1/me/favorites")
    .auth("e30.e30.userb", { type: "bearer" })
    .expect(200);
  assert.equal(list.body.data[0].title, "Lesson");
  await request(app)
    .delete(`/api/v1/me/favorites/${rows.favorites![0].id}`)
    .auth("e30.e30.usera", { type: "bearer" })
    .expect(200);
  assert.equal(rows.favorites!.length, 1);
  await request(app)
    .delete(`/api/v1/me/favorites/${rows.favorites![0].id}`)
    .auth("e30.e30.userb", { type: "bearer" })
    .expect(200);
  assert.equal(rows.favorites!.length, 0);
});
test("Admin status changes deny self-modification and cannot promote roles; blocked user loses business access", async () => {
  const { app } = setup();
  await request(app)
    .patch(`/api/v1/admin/users/${a}/status`)
    .auth("e30.e30.usera", { type: "bearer" })
    .send({ status: "blocked" })
    .expect(409);
  await request(app)
    .patch(`/api/v1/admin/users/${b}/status`)
    .auth("e30.e30.usera", { type: "bearer" })
    .send({ status: "active", role: "admin" })
    .expect(422);
  await request(app)
    .patch(`/api/v1/admin/users/${b}/status`)
    .auth("e30.e30.usera", { type: "bearer" })
    .send({ status: "blocked" })
    .expect(200);
  await request(app)
    .get("/api/v1/exercises")
    .auth("e30.e30.userb", { type: "bearer" })
    .expect(403);
});
test("curriculum and chord writes require Admin; guided sessions persist only validated timing settings", async () => {
  const { app, rows } = setup();
  await request(app)
    .get("/api/v1/admin/curriculum")
    .auth("e30.e30.userb", { type: "bearer" })
    .expect(403);
  const pack = await request(app)
    .get("/api/v1/admin/curriculum")
    .auth("e30.e30.usera", { type: "bearer" })
    .expect(200);
  assert.equal(pack.body.data.lessons.length, 21);
  rows.chords!.push({ id: lesson, name: "C" }, { id: question, name: "G" });
  const response = await request(app)
    .post("/api/v1/me/practice/start")
    .auth("e30.e30.userb", { type: "bearer" })
    .send({
      exercise_type: "chord_transition",
      practice_config: {
        chord_ids: [lesson, question],
        target_seconds: 60,
        interval_seconds: 8,
      },
    })
    .expect(200);
  assert.equal(response.body.data.practice_config.target_seconds, 60);
  const finished = await request(app)
    .post(`/api/v1/me/practice/${response.body.data.id}/finish`)
    .auth("e30.e30.userb", { type: "bearer" })
    .send({})
    .expect(200);
  assert.equal(finished.body.data.duration_seconds, 60);
  assert.equal(finished.body.data.score_percent, 0);
  assert.equal(finished.body.data.success_count, 0);
});
test("curriculum artwork is private to active Admin and does not expose arbitrary filesystem paths", async () => {
  const { app } = setup();
  const path = "/api/v1/admin/curriculum/anatomy/cover";
  await request(app).get(path).expect(401);
  await request(app)
    .get(path)
    .auth("e30.e30.userb", { type: "bearer" })
    .expect(403);
  const image = await request(app)
    .get(path)
    .auth("e30.e30.usera", { type: "bearer" })
    .expect(200)
    .expect("Content-Type", /image\/png/);
  assert.ok(Buffer.isBuffer(image.body));
  assert.deepEqual([...image.body.subarray(0, 4)], [137, 80, 78, 71]);
  await request(app)
    .get("/api/v1/admin/curriculum/unknown/cover")
    .auth("e30.e30.usera", { type: "bearer" })
    .expect(404);
  await request(app)
    .get("/api/v1/admin/curriculum/bad_slug/cover")
    .auth("e30.e30.usera", { type: "bearer" })
    .expect(422);
});

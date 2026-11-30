import { Router, type RequestHandler } from "express";
import type { SupabaseClients } from "../../lib/supabase.js";
import type { Stage3Gate } from "../../services/stage3-gate.service.js";
import { mvpController } from "../../controllers/mvp.controller.js";
import { validate } from "../../middleware/validate.js";
import { requireRole } from "../../middleware/require-role.js";
import { requestSchema, empty } from "../lessons/lesson.schemas.js";
import * as s from "./mvp.schemas.js";
export function mvpRoutes(clients: SupabaseClients, gate: Stage3Gate) {
  const user = Router(),
    admin = Router();
  const c = mvpController(clients, gate);
  const read: RequestHandler = (_req, _res, next) => {
    gate.read();
    next();
  };
  const role = requireRole("user", "admin");
  user.get(
    "/lessons/:id/learning",
    role,
    read,
    validate(requestSchema(empty, s.id)),
    c.learning,
  );
  user.get("/me/overview", role, read, validate(requestSchema()), c.progress);
  user.get("/me/progress", role, read, validate(requestSchema()), c.progress);
  user.get(
    "/me/lesson-progress",
    role,
    read,
    validate(requestSchema()),
    c.lessonProgress,
  );
  user.patch(
    "/me/lessons/:id/progress",
    role,
    read,
    validate(requestSchema(s.step, s.id)),
    c.step,
  );
  user.post(
    "/me/lessons/:id/complete",
    role,
    read,
    validate(requestSchema(empty, s.id)),
    c.complete,
  );
  user.get(
    "/exercises",
    role,
    read,
    validate(requestSchema(empty, empty, s.exerciseQuery)),
    c.questions(false),
  );
  user.post(
    "/exercises/:id/answer",
    role,
    read,
    validate(requestSchema(s.answer, s.id)),
    c.answer,
  );
  user.get("/me/favorites", role, read, validate(requestSchema()), c.favorites);
  user.post(
    "/me/favorites",
    role,
    read,
    validate(requestSchema(s.favorite)),
    c.favorite,
  );
  user.delete(
    "/me/favorites/:id",
    role,
    read,
    validate(requestSchema(empty, s.id)),
    c.unfavorite,
  );
  user.get(
    "/me/practice/active",
    role,
    read,
    validate(requestSchema()),
    c.activePractice,
  );
  user.post(
    "/me/practice/start",
    role,
    read,
    validate(requestSchema(s.practice)),
    c.startPractice,
  );
  user.post(
    "/me/practice/:id/finish",
    role,
    read,
    validate(requestSchema(empty, s.id)),
    c.finishPractice,
  );
  admin.use(
    (req, _res, next) =>
      /^\/(exercises|users|curriculum)(\/|$)/.test(req.path)
        ? next()
        : next("router"),
    requireRole("admin"),
    read,
  );
  admin.get("/curriculum", validate(requestSchema()), c.curriculum);
  admin.get(
    "/curriculum/:slug/cover",
    validate(requestSchema(empty, s.curriculumSlug)),
    c.curriculumCover,
  );
  admin.get(
    "/exercises",
    validate(requestSchema(empty, empty, s.exerciseQuery)),
    c.questions(true),
  );
  admin.post("/exercises", validate(requestSchema(s.exercise)), c.saveExercise);
  admin.patch(
    "/exercises/:id",
    validate(requestSchema(s.exercise, s.id)),
    c.saveExercise,
  );
  admin.delete(
    "/exercises/:id",
    validate(requestSchema(empty, s.id)),
    c.hideExercise,
  );
  admin.get("/users", validate(requestSchema(empty, empty, s.page)), c.users);
  admin.patch(
    "/users/:id/status",
    validate(requestSchema(s.userStatus, s.id)),
    c.userStatus,
  );
  return { user, admin };
}

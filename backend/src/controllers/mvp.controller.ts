import type { Request, Response, RequestHandler } from "express";
import type { SupabaseClients } from "../lib/supabase.js";
import { ApiError } from "../lib/api-error.js";
import { stage3Error } from "../lib/stage3-error.js";
import type { Stage3Gate } from "../services/stage3-gate.service.js";
import { MvpService } from "../services/mvp.service.js";
import { readFile } from "node:fs/promises";
import {
  guitarCurriculum,
  curriculumChords,
} from "../content/guitar_curriculum.js";

export function mvpController(clients: SupabaseClients, gate: Stage3Gate) {
  const service = new MvpService();
  const ctx = (req: Request) => {
    if (!req.auth || !req.userSupabase)
      throw new ApiError(401, "UNAUTHENTICATED", "Sign in.");
    return { uid: req.auth.user.id, client: req.userSupabase, actor: req.auth };
  };
  const v = (res: Response) => res.locals.validated;
  const handler =
    (fn: (req: Request, res: Response) => Promise<unknown>): RequestHandler =>
    async (req, res) => {
      res.json({ data: await fn(req, res) });
    };
  const system = (req: Request) => {
    gate.mvpWrite();
    return clients.forSystem(ctx(req).actor);
  };
  return {
    curriculumCover: (async (_req, res) => {
      const entry = guitarCurriculum.find(
        (e) => e.slug === res.locals.validated.params.slug,
      );
      if (!entry)
        throw new ApiError(404, "NOT_FOUND", "Curriculum lesson not found.");
      const bytes = await readFile(
        new URL(`../../assets${entry.cover}`, import.meta.url),
      );
      res
        .type("image/png")
        .set("Content-Security-Policy", "default-src 'none'; sandbox")
        .send(bytes);
    }) as RequestHandler,
    curriculum: handler(async () => ({
      version: 1,
      lessons: guitarCurriculum,
      chords: curriculumChords,
    })),
    lessonProgress: handler((req) =>
      service.lessonProgress(ctx(req).client, ctx(req).uid),
    ),
    learning: handler((req, res) =>
      service.learning(ctx(req).client, ctx(req).uid, v(res).params.id),
    ),
    progress: handler((req) => service.progress(ctx(req).client, ctx(req).uid)),
    step: handler((req, res) =>
      service.saveStep(
        ctx(req).client,
        system(req),
        ctx(req).uid,
        v(res).params.id,
        v(res).body.step_index,
      ),
    ),
    complete: handler(async (req, res) => {
      const data = await service.learning(
        ctx(req).client,
        ctx(req).uid,
        v(res).params.id,
      );
      return service.saveStep(
        ctx(req).client,
        system(req),
        ctx(req).uid,
        v(res).params.id,
        data.steps.length - 1,
        true,
      );
    }),
    questions:
      (admin: boolean): RequestHandler =>
      async (req, res) => {
        res.json(
          await service.exercises(
            admin ? clients.forAdmin(ctx(req).actor) : ctx(req).client,
            v(res).query,
            admin,
          ),
        );
      },
    answer: handler((req, res) =>
      service.answer(
        ctx(req).client,
        system(req),
        ctx(req).uid,
        v(res).params.id,
        v(res).body.answer,
        v(res).body.request_id,
      ),
    ),
    saveExercise: handler((req, res) => {
      gate.mvpWrite();
      return service.saveExercise(
        clients.forAdmin(ctx(req).actor),
        v(res).body,
        v(res).params.id,
      );
    }),
    hideExercise: handler(async (req, res) => {
      gate.mvpWrite();
      const r = await clients
        .forAdmin(ctx(req).actor)
        .from("exercises")
        .update({ is_published: false })
        .eq("id", v(res).params.id)
        .select()
        .single();
      if (r.error) throw stage3Error(r.error);
      return r.data;
    }),
    catalog: (table: "chords" | "songs") =>
      handler((req, res) =>
        service.catalog(ctx(req).client, table, v(res).params.id),
      ),
    favorites: handler((req) =>
      service.favorites(ctx(req).client, ctx(req).uid),
    ),
    favorite: handler((req, res) => {
      gate.mvpWrite();
      return service.favorite(ctx(req).client, ctx(req).uid, v(res).body);
    }),
    unfavorite: handler(async (req, res) => {
      gate.mvpWrite();
      await service.unfavorite(ctx(req).client, ctx(req).uid, v(res).params.id);
      return null;
    }),
    activePractice: handler((req) =>
      service.activePractice(ctx(req).client, ctx(req).uid),
    ),
    startPractice: handler((req, res) =>
      service.startPractice(
        ctx(req).client,
        system(req),
        ctx(req).uid,
        v(res).body,
      ),
    ),
    saveChord: handler(async (req, res) => {
      gate.mvpWrite();
      const c = clients.forAdmin(ctx(req).actor);
      const r = await c.from("chords").insert(v(res).body).select().single();
      if (r.error?.code === "23505")
        throw new ApiError(
          409,
          "CHORD_EXISTS",
          "A chord with this name already exists; no content was overwritten.",
        );
      if (r.error) throw stage3Error(r.error);
      return r.data;
    }),
    finishPractice: handler((req, res) =>
      service.finishPractice(
        ctx(req).client,
        system(req),
        ctx(req).uid,
        v(res).params.id,
      ),
    ),
    users: handler(async (req, res) => {
      const q = v(res).query;
      const r = await clients.forAdmin(ctx(req).actor).rpc("mvp_admin_users", {
        p_query: q.q,
        p_limit: q.page_size,
        p_offset: (q.page - 1) * q.page_size,
      });
      if (r.error) throw stage3Error(r.error);
      return r.data;
    }),
    userStatus: handler(async (req, res) => {
      gate.mvpWrite();
      const { actor, uid } = ctx(req);
      const id = v(res).params.id;
      if (uid === id)
        throw new ApiError(
          409,
          "ADMIN_PROTECTED",
          "Cannot change your own access.",
        );
      const c = clients.forAdmin(actor);
      const r = await c
        .from("user_access")
        .update({ status: v(res).body.status })
        .eq("user_id", id)
        .eq("role", "user")
        .select("user_id,role,status")
        .maybeSingle();
      if (r.error) throw stage3Error(r.error);
      if (!r.data)
        throw new ApiError(
          409,
          "ADMIN_PROTECTED",
          "Only existing User access may be changed.",
        );
      return r.data;
    }),
  };
}

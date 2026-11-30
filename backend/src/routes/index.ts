import { Router, type RequestHandler } from "express";
import { health } from "../controllers/health.controller.js";
import { authRoutes } from "../modules/auth/auth.routes.js";
import { requireRole } from "../middleware/require-role.js";
import { requireAdmin } from "../middleware/require-admin.js";
import { requireActiveUser } from "../middleware/require-active-user.js";
import { meRoutes } from "../modules/me/me.routes.js";
import { learningRoutes } from "../modules/lessons/lesson.routes.js";
import type { SupabaseClients } from "../lib/supabase.js";
import type { Stage3Gate } from "../services/stage3-gate.service.js";
import { mvpRoutes } from "../modules/mvp/mvp.routes.js";
import { progressRoutes } from '../modules/mvp/progress.routes.js';
import { libraryRoutes } from '../modules/library/library.routes.js';

export function routes(
  authenticate: RequestHandler,
  clients: SupabaseClients,
  gate: Stage3Gate,
): Router {
  const router = Router();
  const learning = learningRoutes(clients, gate);
  const mvp = mvpRoutes(clients, gate);
  const library = libraryRoutes(clients,gate);
  router.use('/api/v1/chords',authenticate,library.chords);
  router.use('/api/v1/songs',authenticate,library.songs);
  router.use('/api/v1/library',authenticate,library.taxonomy);
  router.get("/health", health);
  router.use("/api/auth", authRoutes(authenticate));
  router.use("/api/v1/auth", authRoutes(authenticate));
  router.use("/api/v1/me", meRoutes(authenticate));
  router.use(
    "/api/v1/lessons",
    authenticate,
    requireActiveUser,
    learning.user,
  );
  router.use(
    "/api/v1/media",
    authenticate,
    requireRole("user", "admin"),
    learning.content,
  );
  router.use(
    "/api/v1/admin",
    authenticate,
    requireAdmin,
    library.admin,
    learning.admin,
    mvp.admin,
  );
  router.use('/api/v1/progress', authenticate, progressRoutes(clients,gate));
  router.use("/api/v1", authenticate, mvp.user);
  return router;
}

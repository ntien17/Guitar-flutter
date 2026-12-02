import type { IncomingMessage, ServerResponse } from "node:http";
import { randomUUID } from "node:crypto";
import express from "express";
import cors from "cors";
import { parseEnv, type AppConfig } from "./config/env.js";
import { SupabaseClientFactory, type SupabaseClients } from "./lib/supabase.js";
import { ApiError } from "./lib/api-error.js";
import { AuthService } from "./services/auth.service.js";
import {
  SupabaseAccessService,
  ClosedAccessService,
  type AccessSource,
} from "./services/access.service.js";
import { Stage3Gate } from "./services/stage3-gate.service.js";
import { authenticate } from "./middleware/authenticate.js";
import { errorHandler, notFound } from "./middleware/error-handler.js";
import { routes } from "./routes/index.js";

export interface AppDependencies {
  clients?: SupabaseClients;
  access?: AccessSource;
}

export function createApp(
  config: AppConfig,
  dependencies: AppDependencies = {},
) {
  const app = express();
  app.disable("x-powered-by");
  app.set("query parser", "simple");
  app.use((_req, res, next) => {
    res.locals.requestId = randomUUID();
    res.setHeader("X-Request-Id", res.locals.requestId as string);
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("X-Content-Type-Options", "nosniff");
    next();
  });
  app.use(
    cors({
      origin(origin, callback) {
        if (!origin || config.corsOrigins.includes(origin))
          callback(null, true);
        else
          callback(
            new ApiError(403, "ORIGIN_NOT_ALLOWED", "Origin is not allowed."),
          );
      },
      credentials: false,
      methods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
      allowedHeaders: ["Authorization", "Content-Type"],
      exposedHeaders: ["X-Request-Id"],
      maxAge: 600,
    }),
  );
  app.use(
    "/api/v1/admin/lessons",
    express.json({ limit: "256kb", strict: true }),
  );
  app.use(
    "/api/v1/admin/exercises",
    express.json({ limit: "64kb", strict: true }),
  );
  // Scoped budget for 100,000 Unicode characters plus song metadata.
  // Other endpoints retain their existing limits; DTO validation still applies.
  app.use("/api/v1/admin/songs", express.json({ limit: "768kb", strict: true }));
  app.use(express.json({ limit: "16kb", strict: true }));
  const clients = dependencies.clients ?? new SupabaseClientFactory(config);
  const access: AccessSource =
    dependencies.access ??
    (config.accessSource === "user_access"
      ? (client) => new SupabaseAccessService(client)
      : new ClosedAccessService());
  app.use(
    routes(
      authenticate(new AuthService(clients), access),
      clients,
      new Stage3Gate(config),
    ),
  );
  app.use(notFound);
  app.use(errorHandler);
  return app;
}

let vercelApp: ReturnType<typeof createApp> | null = null;
let vercelInitError: string | null = null;

export default function handler(req: IncomingMessage, res: ServerResponse) {
  if (!vercelApp && !vercelInitError) {
    try {
      vercelApp = createApp(parseEnv(process.env));
    } catch (err) {
      vercelInitError =
        err instanceof Error && err.message.startsWith("Invalid environment:")
          ? err.message
          : "Backend initialization failed.";
      console.error("[vercel-init]", err);
    }
  }
  if (vercelApp) {
    return vercelApp(req, res);
  }
  res.statusCode = 500;
  res.setHeader("Content-Type", "application/json; charset=utf-8");
  res.end(JSON.stringify({ ok: false, error: vercelInitError }));
}

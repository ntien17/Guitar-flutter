import { z } from "zod";

const schema = z.object({
  NODE_ENV: z
    .enum(["development", "test", "production"])
    .default("development"),
  HOST: z.string().trim().min(1).default("127.0.0.1"),
  PORT: z.coerce.number().int().min(1).max(65535).default(3000),
  CORS_ORIGINS: z.string().trim().min(1),
  SUPABASE_URL: z.string().trim().url(),
  SUPABASE_PUBLIC_KEY: z.string().trim().min(1),
  SUPABASE_ADMIN_KEY: z.string().trim().default(""),
  SUPABASE_TIMEOUT_MS: z.coerce
    .number()
    .int()
    .min(100)
    .max(30000)
    .default(5000),
  ACCESS_SOURCE: z.enum(["disabled", "user_access"]).default("user_access"),
  STAGE3_READ_ENABLED: z.enum(["false", "true"]).default("false"),
  STAGE3_WRITE_ENABLED: z.enum(["false", "true"]).default("false"),
  STAGE3_SCHEMA_APPROVED: z.enum(["false", "true"]).default("false"),
  MVP_SCHEMA_APPROVED: z.enum(["false", "true"]).default("false"),
});

export interface AppConfig {
  readonly nodeEnv: "development" | "test" | "production";
  readonly host: string;
  readonly port: number;
  readonly corsOrigins: readonly string[];
  readonly supabaseUrl: string;
  readonly supabasePublicKey: string;
  readonly supabaseAdminKey: string | undefined;
  readonly supabaseTimeoutMs: number;
  readonly accessSource: "disabled" | "user_access";
  readonly stage3ReadEnabled: boolean;
  readonly stage3WriteEnabled: boolean;
  readonly stage3SchemaApproved: boolean;
  readonly mvpSchemaApproved?: boolean;
}

function legacyRole(key: string): unknown {
  try {
    const parts = key.split(".");
    if (parts.length !== 3 || parts.some((part) => !part)) return undefined;
    const payload: unknown = JSON.parse(
      Buffer.from(parts[1]!, "base64url").toString("utf8"),
    );
    return typeof payload === "object" && payload !== null && "role" in payload
      ? payload.role
      : undefined;
  } catch {
    return undefined;
  }
}

function origin(value: string): boolean {
  try {
    const url = new URL(value);
    return ["http:", "https:"].includes(url.protocol) && url.origin === value;
  } catch {
    return false;
  }
}

export function parseEnv(input: NodeJS.ProcessEnv): AppConfig {
  const result = schema.safeParse(input);
  if (!result.success) {
    // Zod's raw message/input can contain secrets. Report variable NAMES only.
    throw new Error(
      `Invalid environment: ${[...new Set(result.error.issues.map((i) => i.path.join(".")))].join(", ")}`,
    );
  }
  const env = result.data;
  const bad = new Set<string>();
  const url = new URL(env.SUPABASE_URL);
  const local = ["localhost", "127.0.0.1", "[::1]"].includes(url.hostname);
  if (env.NODE_ENV === "production" && (local || url.hostname === "tegpwgotenoqisbwigqv.supabase.co")) {
    bad.add("SUPABASE_URL");
  }
  if (
    (url.protocol !== "https:" &&
      !(local && env.NODE_ENV !== "production" && url.protocol === "http:")) ||
    url.username ||
    url.password ||
    url.search ||
    url.hash ||
    url.pathname !== "/"
  )
    bad.add("SUPABASE_URL");
  const publicKey = env.SUPABASE_PUBLIC_KEY;
  if (
    !(
      publicKey.startsWith("sb_publishable_") &&
      /^sb_publishable_[A-Za-z0-9_-]+$/.test(publicKey)
    ) &&
    legacyRole(publicKey) !== "anon"
  )
    bad.add("SUPABASE_PUBLIC_KEY");
  const adminKey = env.SUPABASE_ADMIN_KEY;
  if (
    adminKey &&
    !(
      /^sb_secret_[A-Za-z0-9_-]+$/.test(adminKey) ||
      legacyRole(adminKey) === "service_role"
    )
  ) {
    bad.add("SUPABASE_ADMIN_KEY");
  }
  if (adminKey && adminKey === publicKey) bad.add("SUPABASE_ADMIN_KEY");
  const origins = [
    ...new Set(env.CORS_ORIGINS.split(",").map((s) => s.trim())),
  ];
  if (origins.some((s) => !origin(s))) bad.add("CORS_ORIGINS");
  if (
    env.STAGE3_WRITE_ENABLED === "true" &&
    (env.STAGE3_READ_ENABLED !== "true" ||
      env.STAGE3_SCHEMA_APPROVED !== "true" ||
      env.ACCESS_SOURCE !== "user_access" ||
      !adminKey)
  ) {
    bad.add("STAGE3_WRITE_ENABLED");
  }
  if (bad.size) throw new Error(`Invalid environment: ${[...bad].join(", ")}`);
  return Object.freeze({
    nodeEnv: env.NODE_ENV,
    host: env.HOST,
    port: env.PORT,
    corsOrigins: Object.freeze(origins),
    supabaseUrl: url.origin,
    supabasePublicKey: publicKey,
    supabaseAdminKey: adminKey || undefined,
    supabaseTimeoutMs: env.SUPABASE_TIMEOUT_MS,
    accessSource: env.ACCESS_SOURCE,
    stage3ReadEnabled: env.STAGE3_READ_ENABLED === "true",
    stage3WriteEnabled: env.STAGE3_WRITE_ENABLED === "true",
    stage3SchemaApproved: env.STAGE3_SCHEMA_APPROVED === "true",
    mvpSchemaApproved: env.MVP_SCHEMA_APPROVED === "true",
  });
}

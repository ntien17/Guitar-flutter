import { test } from "node:test";
import assert from "node:assert/strict";
import request from "supertest";
import { createApp } from "../src/app.js";
import { parseEnv } from "../src/config/env.js";
import { SupabaseClientFactory } from "../src/lib/supabase.js";
import { AuthService } from "../src/services/auth.service.js";
import {
  assertRole,
  UnconfiguredAccessService,
  type AccessService,
} from "../src/services/access.service.js";
import type { AuthContext } from "../src/modules/auth/auth.types.js";

const idA = "11111111-1111-4111-8111-111111111111";
const idB = "22222222-2222-4222-8222-222222222222";
const jwt = (sub: string, role = "authenticated") =>
  `${Buffer.from("{}").toString("base64url")}.${Buffer.from(JSON.stringify({ sub, role })).toString("base64url")}.fake_signature`;
const tokenA = jwt(idA),
  tokenB = jwt(idB),
  invalidToken = jwt("invalid");
const env = {
  NODE_ENV: "test",
  SUPABASE_URL: "https://unit-test.supabase.co",
  SUPABASE_PUBLIC_KEY: "sb_publishable_unit_test_only",
  CORS_ORIGINS: "http://localhost:5173",
};
const config = parseEnv(env);
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json",
      "X-Supabase-Api-Version": "2024-01-01",
    },
  });
function setup(
  options: {
    status?: number;
    network?: boolean;
    malformed?: boolean;
    access?: AccessService;
  } = {},
) {
  const calls: {
    path: string;
    authorization: string | null;
    apikey: string | null;
  }[] = [];
  const transport: typeof fetch = async (input, init) => {
    const url = new URL(input instanceof Request ? input.url : String(input));
    const headers = new Headers(init?.headers);
    const authorization = headers.get("Authorization");
    calls.push({
      path: url.pathname,
      authorization,
      apikey: headers.get("apikey"),
    });
    if (options.network) throw new Error("PRIVATE upstream network detail");
    if (options.status)
      return json(
        {
          code: options.status === 401 ? "bad_jwt" : "unexpected_failure",
          msg: "PRIVATE raw upstream detail",
        },
        options.status,
      );
    const id =
      authorization === `Bearer ${tokenA}`
        ? idA
        : authorization === `Bearer ${tokenB}`
          ? idB
          : undefined;
    if (url.pathname === "/auth/v1/user") {
      if (!id)
        return json({ code: "bad_jwt", msg: "PRIVATE token detail" }, 401);
      return json(
        options.malformed
          ? { id: "broken" }
          : {
              id,
              email: `${id}@example.test`,
              app_metadata: { role: "admin" },
              user_metadata: { role: "admin" },
            },
      );
    }
    if (url.pathname === "/rest/v1/user_access") {
      assert.equal(url.searchParams.get("user_id"), `eq.${id}`);
      return json([{ user_id: id, role: "user", status: "active" }]);
    }
    if (url.pathname === "/rest/v1/profiles") return json([{ id }]);
    throw new Error("Unexpected mock URL; external network is forbidden.");
  };
  const clients = new SupabaseClientFactory(config, transport);
  const app = createApp(config, {
    clients,
    ...(options.access ? { access: options.access } : {}),
  });
  return { app, clients, calls };
}
const context = (
  role: "user" | "admin",
  status: "active" | "blocked" = "active",
): AuthContext => ({
  user: { id: idA, email: null },
  access: { source: "trusted_server", role, status },
});

test("environment accepts public/optional admin keys and rejects unsafe configuration without exposing values", () => {
  assert.equal(config.supabaseAdminKey, undefined);
  assert.equal(
    parseEnv({
      ...env,
      SUPABASE_PUBLIC_KEY: jwt("key", "anon"),
      SUPABASE_ADMIN_KEY: jwt("key", "service_role"),
    }).supabaseAdminKey,
    jwt("key", "service_role"),
  );
  for (const change of [
    { SUPABASE_PUBLIC_KEY: "sb_secret_PRIVATE" },
    { SUPABASE_PUBLIC_KEY: jwt("key", "service_role") },
    { SUPABASE_ADMIN_KEY: "sb_publishable_PRIVATE" },
    { CORS_ORIGINS: "*" },
    { CORS_ORIGINS: "null" },
    { CORS_ORIGINS: "http://localhost/path" },
    { CORS_ORIGINS: "" },
    { SUPABASE_URL: "https://user:PRIVATE@example.test" },
    { SUPABASE_TIMEOUT_MS: "0" },
    { PORT: "70000" },
    { NODE_ENV: "production", SUPABASE_URL: "http://localhost:54321" },
    { NODE_ENV: "production", SUPABASE_URL: "https://tegpwgotenoqisbwigqv.supabase.co" },
  ])
    assert.throws(
      () => parseEnv({ ...env, ...change }),
      (error: unknown) =>
        error instanceof Error && !error.message.includes("PRIVATE"),
    );
  assert.equal(
    parseEnv({ ...env, SUPABASE_URL: "http://localhost:54321" }).supabaseUrl,
    "http://localhost:54321",
  );
});

test("role checks deny unknown, blocked and ordinary users; allow explicitly trusted roles", async () => {
  assert.throws(() => assertRole(undefined, ["admin"]), {
    code: "UNAUTHENTICATED",
  });
  const access = await new UnconfiguredAccessService().resolve({
    id: idA,
    email: null,
  });
  assert.throws(
    () => assertRole({ user: context("user").user, access }, ["admin"]),
    { code: "ROLE_SOURCE_UNAVAILABLE" },
  );
  assert.throws(() => assertRole(context("user"), ["admin"]), {
    code: "FORBIDDEN",
  });
  assert.throws(() => assertRole(context("admin", "blocked"), ["admin"]), {
    code: "ACCOUNT_BLOCKED",
  });
  assert.doesNotThrow(() => assertRole(context("admin"), ["admin"]));
  assert.doesNotThrow(() => assertRole(context("user"), ["user", "admin"]));
});

test("admin client requires trusted active admin before privileged key is used", async () => {
  const { clients } = setup();
  assert.throws(() => clients.forAdmin(context("user")), { code: "FORBIDDEN" });
  assert.throws(() => clients.forAdmin(context("admin")), {
    code: "ADMIN_CLIENT_NOT_CONFIGURED",
  });
  const headersSeen: Headers[] = [];
  const factory = new SupabaseClientFactory(
    parseEnv({ ...env, SUPABASE_ADMIN_KEY: "sb_secret_unit_test_only" }),
    async (_input, init) => {
      headersSeen.push(new Headers(init?.headers));
      return json([]);
    },
  );
  await factory.forAdmin(context("admin")).from("profiles").select("id");
  assert.equal(headersSeen[0]?.get("apikey"), "sb_secret_unit_test_only");
  assert.notEqual(headersSeen[0]?.get("authorization"), `Bearer ${tokenA}`);
});

test("health is public liveness and never calls Supabase", async () => {
  const { app, calls } = setup();
  const response = await request(app).get("/health").expect(200);
  assert.deepEqual(response.body, { data: { status: "ok" } });
  assert.equal(calls.length, 0);
  assert.equal(response.headers["cache-control"], "no-store");
  assert.equal(response.headers["x-powered-by"], undefined);
});

test("missing, malformed and rejected JWTs return sanitized 401", async () => {
  const { app } = setup();
  for (const authorization of [
    undefined,
    "Basic secret",
    "Bearer invalid",
    `Bearer ${invalidToken}`,
    `Bearer ${"a".repeat(8200)}`,
  ]) {
    let req = request(app).get("/api/v1/auth/me");
    if (authorization) req = req.set("Authorization", authorization);
    const response = await req.expect(401);
    assert.equal(response.headers["www-authenticate"], "Bearer");
    assert.equal(response.body.requestId, response.headers["x-request-id"]);
    assert.ok(!JSON.stringify(response.body).includes("PRIVATE"));
  }
});

test("valid JWT returns verified identity; metadata cannot promote admin", async () => {
  const { app, calls } = setup();
  const response = await request(app)
    .get("/api/v1/auth/me")
    .auth(tokenA, { type: "bearer" })
    .expect(200);
  assert.deepEqual(response.body.data, {
    id: idA,
    email: `${idA}@example.test`,
    role: "user",
    roleSource: "trusted_server",
    accountStatus: "active",
    adminEnabled: false,
  });
  assert.equal(calls[0]?.path, "/auth/v1/user");
  assert.equal(calls[0]?.apikey, config.supabasePublicKey);
  assert.ok(!JSON.stringify(response.body).includes(tokenA));
});

test("admin namespace denies unconfigured access even with verified metadata admin", async () => {
  const { app } = setup({ access: new UnconfiguredAccessService() });
  const response = await request(app)
    .get("/api/v1/admin")
    .auth(tokenA, { type: "bearer" })
    .expect(403);
  assert.equal(response.body.error.code, "ROLE_SOURCE_UNAVAILABLE");
  await request(app).get("/api/v1/admin").expect(401);
});

test("HTTP role middleware denies user/blocked admin; Admin business stays gated before approval", async () => {
  for (const [role, status, expected, code] of [
    ["user", "active", 403, "FORBIDDEN"],
    ["admin", "blocked", 403, "ACCOUNT_BLOCKED"],
    ["admin", "active", 503, "STAGE3_DISABLED"],
  ] as const) {
    const { app } = setup({
      access: { resolve: async () => context(role, status).access },
    });
    const response = await request(app)
      .get("/api/v1/admin/users")
      .auth(tokenA, { type: "bearer" })
      .expect(expected);
    assert.equal(response.body.error.code, code);
  }
});

test("upstream outage, throttling, malformed identity and network failures become safe 503", async () => {
  for (const options of [
    { status: 503 },
    { status: 429 },
    { network: true },
    { malformed: true },
  ]) {
    const { app } = setup(options);
    const response = await request(app)
      .get("/api/v1/auth/me")
      .auth(tokenA, { type: "bearer" })
      .expect(503);
    assert.equal(response.body.error.code, "AUTH_UPSTREAM_UNAVAILABLE");
    assert.ok(!JSON.stringify(response.body).includes("PRIVATE"));
  }
});

test("concurrent users keep separate verified identities and RLS Authorization headers", async () => {
  const { app, clients, calls } = setup();
  const tokens = Array.from({ length: 12 }, (_, index) =>
    index % 2 ? tokenA : tokenB,
  );
  const responses = await Promise.all(
    tokens.map((token) =>
      request(app)
        .get("/api/v1/auth/me")
        .auth(token, { type: "bearer" })
        .expect(200),
    ),
  );
  responses.forEach((response, index) =>
    assert.equal(response.body.data.id, tokens[index] === tokenA ? idA : idB),
  );
  assert.equal(
    new Set(responses.map((r) => r.headers["x-request-id"])).size,
    tokens.length,
  );
  const service = new AuthService(clients);
  const [a, b] = await Promise.all([
    service.verify(tokenA),
    service.verify(tokenB),
  ]);
  assert.notEqual(a.client, b.client);
  const [rowsA, rowsB] = await Promise.all([
    a.client.from("profiles").select("id"),
    b.client.from("profiles").select("id"),
  ]);
  assert.deepEqual(rowsA.data, [{ id: idA }]);
  assert.deepEqual(rowsB.data, [{ id: idB }]);
  assert.ok(calls.every((call) => call.apikey === config.supabasePublicKey));
});

test("CORS uses exact allowlist; preflight does not call Auth; native requests work", async () => {
  const { app, calls } = setup();
  const response = await request(app)
    .options("/api/v1/auth/me")
    .set("Origin", "http://localhost:5173")
    .set("Access-Control-Request-Method", "GET")
    .expect(204);
  assert.equal(
    response.headers["access-control-allow-origin"],
    "http://localhost:5173",
  );
  assert.equal(response.headers["access-control-allow-credentials"], undefined);
  assert.equal(calls.length, 0);
  await request(app)
    .get("/health")
    .set("Origin", "http://localhost:5173.evil.test")
    .expect(403);
  await request(app).get("/health").expect(200);
});

test("validation, JSON limit and missing routes use unified errors without echoing input", async () => {
  const { app } = setup();
  const response = await request(app)
    .get("/api/v1/auth/me?role=PRIVATE")
    .auth(tokenA, { type: "bearer" })
    .expect(422);
  assert.equal(response.body.error.code, "VALIDATION_ERROR");
  assert.ok(!JSON.stringify(response.body).includes("PRIVATE"));
  await request(app)
    .post("/missing")
    .set("Content-Type", "application/json")
    .send("{broken")
    .expect(400);
  await request(app)
    .post("/missing")
    .send({ data: "x".repeat(17000) })
    .expect(413);
  await request(app).get("/missing").expect(404);
});

test("transport timeout aborts verification and returns service unavailable", async () => {
  const shortConfig = parseEnv({ ...env, SUPABASE_TIMEOUT_MS: "100" });
  const clients = new SupabaseClientFactory(
    shortConfig,
    async (_input, init) =>
      new Promise((_resolve, reject) => {
        const timer = setTimeout(
          () => reject(new Error("Mock did not receive abort")),
          1500,
        );
        init?.signal?.addEventListener(
          "abort",
          () => {
            clearTimeout(timer);
            reject(new Error("Aborted"));
          },
          { once: true },
        );
      }),
  );
  await assert.rejects(new AuthService(clients).verify(tokenA), {
    code: "AUTH_UPSTREAM_UNAVAILABLE",
  });
});

test("unexpected service errors never expose internal details", async () => {
  const { app } = setup({
    access: {
      resolve: async () => {
        throw new Error("PRIVATE service key and stack");
      },
    },
  });
  const response = await request(app)
    .get("/api/v1/auth/me")
    .auth(tokenA, { type: "bearer" })
    .expect(500);
  assert.equal(response.body.error.code, "INTERNAL_ERROR");
  assert.ok(!JSON.stringify(response.body).includes("PRIVATE"));
});

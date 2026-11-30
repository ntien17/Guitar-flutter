import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import type { AppConfig } from "../config/env.js";
import type { AuthContext } from "../modules/auth/auth.types.js";
import { assertRole } from "../services/access.service.js";
import { ApiError } from "./api-error.js";

const serverAuth = {
  persistSession: false,
  autoRefreshToken: false,
  detectSessionInUrl: false,
} as const;
export interface SupabaseClients {
  forUser(accessToken: string): SupabaseClient;
  forAdmin(actor: AuthContext): SupabaseClient;
  forSystem(actor: AuthContext): SupabaseClient;
}

export class SupabaseClientFactory implements SupabaseClients {
  #admin: SupabaseClient | undefined;
  readonly #fetch: typeof fetch;
  constructor(
    private readonly config: AppConfig,
    transport: typeof fetch = fetch,
  ) {
    this.#fetch = (input, init) =>
      transport(input, {
        ...init,
        signal: AbortSignal.any([
          AbortSignal.timeout(config.supabaseTimeoutMs),
          ...(init?.signal ? [init.signal] : []),
        ]),
      });
  }

  forUser(accessToken: string): SupabaseClient {
    // New client/Authorization header per request. No setSession, shared token,
    // mutable global authorization or session persistence on the server.
    return createClient(
      this.config.supabaseUrl,
      this.config.supabasePublicKey,
      {
        auth: serverAuth,
        global: {
          headers: { Authorization: `Bearer ${accessToken}` },
          fetch: this.#fetch,
        },
      },
    );
  }

  forAdmin(actor: AuthContext): SupabaseClient {
    // A configured key never grants admin access by itself.
    assertRole(actor, ["admin"]);
    return this.forSystem(actor);
  }

  // Only server services compute grades, clocks and progress. Never expose this
  // client or accept a table/column name from a request.
  forSystem(actor: AuthContext): SupabaseClient {
    assertRole(actor, ["user", "admin"]);
    if (!this.config.supabaseAdminKey) {
      throw new ApiError(
        503,
        "ADMIN_CLIENT_NOT_CONFIGURED",
        "Privileged operations are unavailable.",
      );
    }
    this.#admin ??= createClient(
      this.config.supabaseUrl,
      this.config.supabaseAdminKey,
      {
        auth: serverAuth,
        global: { fetch: this.#fetch },
      },
    );
    return this.#admin;
  }
}

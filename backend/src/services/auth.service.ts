import { z } from 'zod';
import type { VerifiedSession } from '../modules/auth/auth.types.js';
import type { SupabaseClients } from '../lib/supabase.js';
import { ApiError } from '../lib/api-error.js';

const verifiedUserSchema = z.object({ id: z.string().uuid(), email: z.string().nullable().optional() });
const unauthorized = () => new ApiError(401, 'INVALID_TOKEN', 'Access token is invalid or expired.');

export class AuthService {
  constructor(private readonly clients: SupabaseClients) {}

  async verify(accessToken: string): Promise<VerifiedSession> {
    try {
      const client = this.clients.forUser(accessToken);
      // Auth server verifies the token against THIS configured Supabase project.
      // Do not replace this with decoding a JWT or trusting a client session.
      const { data, error } = await client.auth.getUser(accessToken);
      if (error) {
        if (['bad_jwt', 'session_not_found', 'session_expired', 'user_not_found', 'user_banned'].includes(error.code ?? '')
          || (!error.code && [401, 403].includes(error.status ?? 0))) throw unauthorized();
        throw new ApiError(503, 'AUTH_UPSTREAM_UNAVAILABLE', 'Authentication service is unavailable.');
      }
      const user = verifiedUserSchema.safeParse(data.user);
      if (!user.success) throw new ApiError(503, 'AUTH_UPSTREAM_UNAVAILABLE', 'Authentication service is unavailable.');
      return { client, user: Object.freeze({ id: user.data.id, email: user.data.email ?? null }) };
    } catch (error) {
      if (error instanceof ApiError) throw error;
      // No raw upstream errors, tokens, URLs, metadata or stacks reach the caller.
      throw new ApiError(503, 'AUTH_UPSTREAM_UNAVAILABLE', 'Authentication service is unavailable.');
    }
  }
}

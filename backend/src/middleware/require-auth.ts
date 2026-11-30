import type { RequestHandler } from 'express';
import type { AuthService } from '../services/auth.service.js';
import type { AccessSource } from '../services/access.service.js';
import { ApiError } from '../lib/api-error.js';

// Resolve identity with Supabase Auth, then fetch this user's server-managed
// access row. Pair with requireActiveUser/requireAdmin for protected endpoints.
export function requireAuth(auth: AuthService, access: AccessSource): RequestHandler {
  return async (req, _res, next) => {
    const count = req.rawHeaders.filter((_, index) => index % 2 === 0)
      .filter(header => header.toLowerCase() === 'authorization').length;
    const header = req.get('authorization');
    const match = header?.length && header.length <= 8192
      ? /^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(header) : null;
    if (count !== 1 || !match?.[1]) {
      throw new ApiError(401, 'UNAUTHENTICATED', 'A Bearer access token is required.');
    }
    const session = await auth.verify(match[1]);
    const source = typeof access === 'function' ? access(session.client) : access;
    const decision = await source.resolve(session.user);
    req.auth = Object.freeze({ user: session.user, access: Object.freeze(decision) });
    req.userSupabase = session.client;
    next();
  };
}

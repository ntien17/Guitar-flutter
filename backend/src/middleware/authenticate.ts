import type { RequestHandler } from 'express';
import type { AuthService } from '../services/auth.service.js';
import type { AccessSource } from '../services/access.service.js';
import { requireAuth } from './require-auth.js';
import { requireActiveUser } from './require-active-user.js';

export function authenticate(auth: AuthService, access: AccessSource): RequestHandler {
  const verify = requireAuth(auth, access);
  // Keep the existing route contract while enforcing the two explicit stages.
  return async (req, res, next) => {
    await verify(req, res, error => {
      if (error) { next(error); return; }
      requireActiveUser(req, res, next);
    });
  };
}

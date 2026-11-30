import type { RequestHandler } from 'express';
import type { AppRole } from '../modules/auth/auth.types.js';
import { assertRole } from '../services/access.service.js';

export function requireRole(...roles: AppRole[]): RequestHandler {
  return (req, _res, next) => { assertRole(req.auth, roles); next(); };
}

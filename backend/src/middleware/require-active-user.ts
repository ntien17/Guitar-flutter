import type { RequestHandler } from 'express';
import { assertRole } from '../services/access.service.js';

export const requireActiveUser: RequestHandler = (req, _res, next) => {
  assertRole(req.auth, ['user', 'admin']);
  next();
};

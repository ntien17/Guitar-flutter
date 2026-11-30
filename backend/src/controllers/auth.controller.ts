import type { RequestHandler } from 'express';
import { ApiError } from '../lib/api-error.js';

export const me: RequestHandler = (req, res) => {
  if (!req.auth) throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  const { user, access } = req.auth;
  res.json({ data: {
    id: user.id, email: user.email,
    role: access.role, roleSource: access.source, accountStatus: access.status,
    adminEnabled: access.source === 'trusted_server' && access.role === 'admin' && access.status === 'active',
  } });
};

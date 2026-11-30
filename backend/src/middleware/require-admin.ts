import type { RequestHandler } from 'express';
import { requireRole } from './require-role.js';

// A client-supplied role, Auth metadata, or a configured service key cannot
// satisfy assertRole: it requires the active server-managed access decision.
export const requireAdmin: RequestHandler = requireRole('admin');

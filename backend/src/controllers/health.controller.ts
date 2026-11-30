import type { RequestHandler } from 'express';

// Liveness only. Never performs a database/Auth write or claims upstream readiness.
export const health: RequestHandler = (_req, res) => { res.json({ data: { status: 'ok' } }); };

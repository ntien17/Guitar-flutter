import { Router, type RequestHandler } from 'express';
import { z } from 'zod';
import { me } from '../../controllers/auth.controller.js';
import { validate } from '../../middleware/validate.js';

export function authRoutes(authenticate: RequestHandler): Router {
  const router = Router();
  router.get('/me', authenticate, validate(z.object({
    query: z.object({}).strict(), params: z.object({}).strict(), body: z.object({}).strict(),
  })), me);
  return router;
}

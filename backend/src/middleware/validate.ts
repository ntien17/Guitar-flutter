import type { RequestHandler } from 'express';
import type { z } from 'zod';
import { ApiError } from '../lib/api-error.js';

export function validate(schema: z.ZodType): RequestHandler {
  return (req, res, next) => {
    const result = schema.safeParse({ query: req.query, params: req.params, body: req.body ?? {} });
    if (!result.success) {
      throw new ApiError(422, 'VALIDATION_ERROR', 'Request validation failed.',
        result.error.issues.map((i) => ({ path: i.path.join('.'), code: i.code })));
    }
    // Express 5 query is a getter. Store validated data separately, not on req.query.
    res.locals.validated = result.data;
    next();
  };
}

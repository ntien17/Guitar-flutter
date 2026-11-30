import type { ErrorRequestHandler, RequestHandler } from 'express';
import { ApiError } from '../lib/api-error.js';

export const notFound: RequestHandler = (_req, _res, next) => {
  next(new ApiError(404, 'NOT_FOUND', 'Endpoint not found.'));
};

export const errorHandler: ErrorRequestHandler = (error: unknown, _req, res, next) => {
  if (res.headersSent) { next(error); return; }
  let safe: ApiError;
  if (error instanceof ApiError) safe = error;
  else if (typeof error === 'object' && error !== null && 'type' in error && error.type === 'entity.parse.failed') {
    safe = new ApiError(400, 'INVALID_JSON', 'Request body must be valid JSON.');
  } else if (typeof error === 'object' && error !== null && 'type' in error && error.type === 'entity.too.large') {
    safe = new ApiError(413, 'PAYLOAD_TOO_LARGE', 'Request body is too large.');
  } else safe = new ApiError(500, 'INTERNAL_ERROR', 'An unexpected error occurred.');
  if (safe.status === 401) res.setHeader('WWW-Authenticate', 'Bearer');
  res.status(safe.status).json({
    error: { code: safe.code, message: safe.message, ...(safe.fields ? { fields: safe.fields } : {}) },
    requestId: res.locals.requestId,
  });
};

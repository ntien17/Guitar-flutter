import { ApiError } from './api-error.js';

export function databaseError(error: { code?: string }): ApiError {
  if (error.code === '42501') return new ApiError(403, 'DATA_ACCESS_DENIED', 'Data access is not permitted.');
  if (error.code === '23503') return new ApiError(409, 'PROFILE_REQUIRED', 'Prepare your profile before saving reminders.');
  if (error.code === '23505') return new ApiError(409, 'DATA_CONFLICT', 'The record changed concurrently. Retry the request.');
  if (error.code === '23514' || error.code === '23502') return new ApiError(422, 'DATA_CONSTRAINT', 'Data does not satisfy the database constraints.');
  return new ApiError(503, 'DATA_UNAVAILABLE', 'Data service is unavailable.');
}

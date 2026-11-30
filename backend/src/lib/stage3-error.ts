import { ApiError } from './api-error.js';

export function stage3Error(error: { code?: string }): ApiError {
  if (error.code === '42501')
    return new ApiError(403, 'DATA_ACCESS_DENIED', 'Data access is not permitted.');
  if (error.code === '23503')
    return new ApiError(
      409,
      'REFERENCE_CONFLICT',
      'A referenced record is missing or still in use.',
    );
  if (error.code === '23505')
    return new ApiError(409, 'DATA_CONFLICT', 'The record changed concurrently.');
  if (['23514', '23502'].includes(error.code ?? ''))
    return new ApiError(422, 'DATA_CONSTRAINT', 'Data does not satisfy constraints.');
  return new ApiError(
    503,
    'STAGE3_DATA_UNAVAILABLE',
    'Learning data is unavailable. Check approved schema and permissions.',
  );
}

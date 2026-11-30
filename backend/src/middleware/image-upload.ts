import multer from 'multer';
import type { RequestHandler } from 'express';
import { ApiError } from '../lib/api-error.js';
import { imageLimit } from '../services/media.service.js';

const parse = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: imageLimit, files: 1, fields: 0, parts: 1, fieldNameSize: 100 },
}).single('file');
export const imageUpload: RequestHandler = (req, res, next) => {
  parse(req, res, (error: unknown) => {
    if (error instanceof multer.MulterError) {
      next(
        new ApiError(
          error.code === 'LIMIT_FILE_SIZE' ? 413 : 422,
          error.code === 'LIMIT_FILE_SIZE' ? 'IMAGE_TOO_LARGE' : 'INVALID_UPLOAD',
          'Upload one image file, at most 10 MiB.',
        ),
      );
    } else if (error) next(new ApiError(422, 'INVALID_UPLOAD', 'Invalid multipart upload.'));
    else if (!req.file) next(new ApiError(422, 'INVALID_UPLOAD', 'An image file is required.'));
    else next();
  });
};

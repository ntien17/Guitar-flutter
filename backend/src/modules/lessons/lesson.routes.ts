import { Router, type RequestHandler } from 'express';
import type { SupabaseClients } from '../../lib/supabase.js';
import { validate } from '../../middleware/validate.js';
import { imageUpload } from '../../middleware/image-upload.js';
import { learningController } from '../../controllers/lesson.controller.js';
import { Stage3Gate } from '../../services/stage3-gate.service.js';
import {
  requestSchema,
  pagination,
  adminPagination,
  idParams,
  createLesson,
  patchLesson,
  empty,
} from './lesson.schemas.js';

export function learningRoutes(clients: SupabaseClients, gate: Stage3Gate) {
  const user = Router();
  const admin = Router();
  const content = Router();
  const controller = learningController(clients, gate);
  const read: RequestHandler = (_req, _res, next) => {
    gate.read();
    next();
  };
  const write: RequestHandler = (_req, _res, next) => {
    gate.writable();
    next();
  };
  user.get('/', read, validate(requestSchema(empty, empty, pagination)), controller.list(false));
  user.get('/:id', read, validate(requestSchema(empty, idParams)), controller.detail(false));
  content.get(
    '/:id/content',
    read,
    validate(requestSchema(empty, idParams)),
    controller.mediaContent,
  );
  admin.get('/dashboard', read, validate(requestSchema()), controller.dashboard);
  admin.get(
    '/lessons',
    read,
    validate(requestSchema(empty, empty, adminPagination)),
    controller.list(true),
  );
  admin.get(
    '/lessons/:id',
    read,
    validate(requestSchema(empty, idParams)),
    controller.detail(true),
  );
  admin.post('/lessons', write, validate(requestSchema(createLesson)), controller.create);
  admin.patch(
    '/lessons/:id',
    write,
    validate(requestSchema(patchLesson, idParams)),
    controller.patch,
  );
  admin.delete('/lessons/:id', write, validate(requestSchema(empty, idParams)), controller.archive);
  admin.post('/lessons/:id/archive', write, validate(requestSchema(empty, idParams)), controller.archive);
  admin.post('/lessons/:id/restore', write, validate(requestSchema(empty, idParams)), controller.restore);
  admin.post(
    '/lessons/:id/publish',
    write,
    validate(requestSchema(empty, idParams)),
    controller.publish,
  );
  admin.get(
    '/media',
    read,
    validate(requestSchema(empty, empty, pagination)),
    controller.mediaList,
  );
  admin.post('/media', write, imageUpload, validate(requestSchema()), controller.mediaUpload);
  admin.delete(
    '/media/:id',
    write,
    validate(requestSchema(empty, idParams)),
    controller.mediaDelete,
  );
  return { user, admin, content };
}

import { Router, type RequestHandler } from 'express';
import { meController } from '../../controllers/me.controller.js';
import { validate } from '../../middleware/validate.js';
import { readRequest, patchRequest, profilePatch, reminderPatch } from './me.schemas.js';

export function meRoutes(authenticate: RequestHandler) {
  const router = Router();
  const controller = meController();
  router.use(authenticate);
  router.get('/profile', validate(readRequest), controller.getProfile);
  router.post('/profile/ensure', validate(readRequest), controller.ensureProfile);
  router.patch('/profile', validate(patchRequest(profilePatch)), controller.patchProfile);
  router.get('/reminders', validate(readRequest), controller.getReminders);
  router.patch('/reminders', validate(patchRequest(reminderPatch)), controller.patchReminders);
  return router;
}

import type { RequestHandler, Request } from 'express';
import { ApiError } from '../lib/api-error.js';
import { ProfileService } from '../services/profile.service.js';
import { ReminderService } from '../services/reminder.service.js';
import type { ProfilePatch, ReminderPatch } from '../modules/me/me.schemas.js';

function ownContext(req: Request) {
  if (!req.auth || !req.userSupabase) throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  return { client: req.userSupabase, id: req.auth.user.id };
}
export function meController(profiles = new ProfileService(), reminders = new ReminderService()) {
  const getProfile: RequestHandler = async (req, res) => {
    const { client, id } = ownContext(req);
    res.json({ data: await profiles.get(client, id) });
  };
  const ensureProfile: RequestHandler = async (req, res) => {
    const { client, id } = ownContext(req);
    res.json({ data: await profiles.ensure(client, id) });
  };
  const patchProfile: RequestHandler = async (req, res) => {
    const { client, id } = ownContext(req);
    res.json({ data: await profiles.patch(client, id, (res.locals.validated as { body: ProfilePatch }).body) });
  };
  const getReminders: RequestHandler = async (req, res) => {
    const { client, id } = ownContext(req);
    const result = await reminders.get(client, id);
    res.json({ data: result.reminder, meta: { persisted: result.persisted } });
  };
  const patchReminders: RequestHandler = async (req, res) => {
    const { client, id } = ownContext(req);
    const result = await reminders.patch(client, id, (res.locals.validated as { body: ReminderPatch }).body);
    res.json({ data: result.reminder, meta: { persisted: result.persisted } });
  };
  return { getProfile, ensureProfile, patchProfile, getReminders, patchReminders };
}

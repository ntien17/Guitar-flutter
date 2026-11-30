import { z } from 'zod';

const empty = z.object({}).strict();
export const readRequest = z.object({ query: empty, params: empty, body: empty });
export const profilePatch = z.object({
  full_name: z.string().trim().min(1).max(100).optional(),
  avatar_url: z.string().trim().max(2048).url().refine((value) => {
    try {
      const url = new URL(value);
      return url.protocol === 'https:' && !url.username && !url.password;
    } catch { return false; }
  }, 'HTTPS URL required').nullable().optional(),
}).strict().refine((value) => Object.keys(value).length > 0, 'At least one field required');
export const reminderPatch = z.object({
  is_enabled: z.boolean().optional(),
  reminder_time: z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/).optional(),
  days_of_week: z.array(z.number().int().min(1).max(7)).max(7)
    .refine((days) => new Set(days).size === days.length, 'Duplicate weekdays').optional(),
}).strict().refine((value) => Object.keys(value).length > 0, 'At least one field required');
export const patchRequest = (body: typeof profilePatch | typeof reminderPatch) => z.object({ query: empty, params: empty, body });
export type ProfilePatch = z.infer<typeof profilePatch>;
export type ReminderPatch = z.infer<typeof reminderPatch>;

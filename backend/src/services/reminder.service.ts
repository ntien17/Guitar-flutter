import type { SupabaseClient } from '@supabase/supabase-js';
import { ApiError } from '../lib/api-error.js';
import { databaseError } from '../lib/database-error.js';
import type { ReminderPatch } from '../modules/me/me.schemas.js';

const columns = 'user_id,is_enabled,reminder_time,days_of_week,updated_at';
export class ReminderService {
  async get(client: SupabaseClient, userId: string) {
    const { data, error } = await client.from('reminders').select(columns).eq('user_id', userId).maybeSingle();
    if (error) throw databaseError(error);
    // A missing row is a virtual default, not a GET-side database write.
    return { reminder: data ?? { user_id: userId, is_enabled: true, reminder_time: '20:00', days_of_week: [1, 2, 3, 4, 5], updated_at: null }, persisted: data !== null };
  }

  async patch(client: SupabaseClient, userId: string, input: ReminderPatch) {
    // Update first, then INSERT only when missing. PK conflict retries the PATCH
    // against the winning row, preserving fields not supplied by this request.
    for (let attempt = 0; attempt < 2; attempt++) {
      const { data, error } = await client.from('reminders').update(input).eq('user_id', userId).select(columns).maybeSingle();
      if (error) throw databaseError(error);
      if (data) return { reminder: data, persisted: true };
      if (attempt === 1) break;
      const inserted = await client.from('reminders').insert({ user_id: userId, ...input }).select(columns).maybeSingle();
      if (inserted.error && inserted.error.code !== '23505') throw databaseError(inserted.error);
      if (inserted.data) return { reminder: inserted.data, persisted: true };
    }
    throw new ApiError(409, 'REMINDER_NOT_VISIBLE', 'Reminders could not be saved. Retry or check access permissions.');
  }
}

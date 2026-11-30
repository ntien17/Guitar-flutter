import type { SupabaseClient } from '@supabase/supabase-js';
import { ApiError } from '../lib/api-error.js';
export class LearningProgressService {
  async call(client: SupabaseClient, uid: string, action: string, payload: Record<string,unknown>) {
    const r = await client.rpc('stage54_progress', { p_user_id:uid,p_action:action,p_payload:payload });
    if (r.error) {
      if (r.error.code === 'P5403') throw new ApiError(403,'ACCOUNT_BLOCKED','Active account required.');
      if (r.error.code === '22023' || r.error.code === '23514') throw new ApiError(422,'INVALID_PROGRESS','Invalid lesson blocks or session values.');
      if (r.error.code === '23505') throw new ApiError(409,'PROGRESS_CONFLICT','Operation UUID already used for different data.');
      if (r.error.code === 'P0002') throw new ApiError(404,'LESSON_NOT_FOUND','Published lesson not found.');
      throw new ApiError(503,'PROGRESS_SCHEMA_UNAVAILABLE','Progress persistence awaits approved schema.');
    }
    return r.data;
  }
}

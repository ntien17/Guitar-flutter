import type { SupabaseClient } from '@supabase/supabase-js';
import { ApiError } from '../lib/api-error.js';
import { databaseError } from '../lib/database-error.js';
import type { ProfilePatch } from '../modules/me/me.schemas.js';

// updated_at is intentionally excluded: it does not exist in the audited schema.
const columns = 'id,full_name,avatar_url,level,created_at';
export class ProfileService {
  async get(client: SupabaseClient, userId: string) {
    const { data, error } = await client.from('profiles').select(columns).eq('id', userId).maybeSingle();
    if (error) throw databaseError(error);
    return data;
  }

  async ensure(client: SupabaseClient, userId: string) {
    const existing = await this.get(client, userId);
    if (existing) return existing;
    // Preserve signup-trigger values and DB defaults; do not upsert defaults.
    const { error } = await client.from('profiles').insert({ id: userId });
    if (error && error.code !== '23505') throw databaseError(error);
    const profile = await this.get(client, userId);
    if (!profile) throw new ApiError(409, 'PROFILE_NOT_VISIBLE', 'Profile could not be prepared. Retry or check access permissions.');
    return profile;
  }

  async patch(client: SupabaseClient, userId: string, input: ProfilePatch) {
    const { data, error } = await client.from('profiles').update(input).eq('id', userId).select(columns).maybeSingle();
    if (error) throw databaseError(error);
    if (!data) throw new ApiError(404, 'PROFILE_NOT_FOUND', 'Profile not found. Prepare your profile first.');
    return data;
  }
}

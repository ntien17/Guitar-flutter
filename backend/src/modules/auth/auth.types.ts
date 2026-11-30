import type { SupabaseClient } from '@supabase/supabase-js';

export type AppRole = 'user' | 'admin';
export interface VerifiedUser { readonly id: string; readonly email: string | null }
export type UserAccess =
  | { readonly source: 'unconfigured'; readonly role: null; readonly status: 'unknown' }
  | { readonly source: 'trusted_server'; readonly role: AppRole; readonly status: 'active' | 'blocked' };
export interface AuthContext { readonly user: VerifiedUser; readonly access: UserAccess }
export interface VerifiedSession { readonly user: VerifiedUser; readonly client: SupabaseClient }

declare global {
  namespace Express {
    interface Request {
      auth?: AuthContext;
      userSupabase?: SupabaseClient;
    }
  }
}

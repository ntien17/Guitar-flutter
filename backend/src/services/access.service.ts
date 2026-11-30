import type { AppRole, AuthContext, UserAccess, VerifiedUser } from '../modules/auth/auth.types.js';
import { ApiError } from '../lib/api-error.js';
import type { SupabaseClient } from '@supabase/supabase-js';
import { z } from 'zod';

export interface AccessService {
  resolve(user: VerifiedUser): Promise<UserAccess>;
}
export type AccessSource = AccessService | ((client: SupabaseClient) => AccessService);

const accessRow = z.object({
  user_id: z.string().uuid(),
  role: z.enum(['user', 'admin']),
  status: z.enum(['active', 'blocked']),
});
export class SupabaseAccessService implements AccessService {
  constructor(private readonly client: SupabaseClient) {}
  async resolve(user: VerifiedUser): Promise<UserAccess> {
    try {
      const { data, error } = await this.client
        .from('user_access')
        .select('user_id,role,status')
        .eq('user_id', user.id)
        .maybeSingle();
      if (error)
        throw new ApiError(
          503,
          'ACCESS_SOURCE_UNAVAILABLE',
          'Account access service is unavailable.',
        );
      const row = accessRow.safeParse(data);
      if (!row.success || row.data.user_id !== user.id)
        throw new ApiError(403, 'ACCESS_NOT_READY', 'Account access has not been provisioned.');
      return { source: 'trusted_server', role: row.data.role, status: row.data.status };
    } catch (error) {
      if (error instanceof ApiError) throw error;
      throw new ApiError(
        503,
        'ACCESS_SOURCE_UNAVAILABLE',
        'Account access service is unavailable.',
      );
    }
  }
}

export class ClosedAccessService implements AccessService {
  async resolve(_user: VerifiedUser): Promise<UserAccess> {
    throw new ApiError(
      503,
      'ACCESS_SOURCE_UNAVAILABLE',
      'Account access service is not configured.',
    );
  }
}

// Legacy explicit DI value for unknown access. createApp never uses this as a
// fallback; requireActiveUser/requireAdmin reject it. Never infer roles from
// email, JWT/user metadata, frontend input or the presence of a service key.
export class UnconfiguredAccessService implements AccessService {
  async resolve(_user: VerifiedUser): Promise<UserAccess> {
    return { source: 'unconfigured', role: null, status: 'unknown' };
  }
}

export function assertRole(context: AuthContext | undefined, roles: readonly AppRole[]): void {
  if (!context) throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
  if (context.access.source !== 'trusted_server') {
    throw new ApiError(403, 'ROLE_SOURCE_UNAVAILABLE', 'Role-based access is not available.');
  }
  if (context.access.status !== 'active')
    throw new ApiError(403, 'ACCOUNT_BLOCKED', 'Account access is blocked.');
  if (!roles.includes(context.access.role))
    throw new ApiError(403, 'FORBIDDEN', 'Permission denied.');
}

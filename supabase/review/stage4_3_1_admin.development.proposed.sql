-- REVIEW ONLY. No approval to execute has been granted.
-- Development project: tegpwgotenoqisbwigqv (confirm in Dashboard SQL Editor).
-- Operator-designated existing Auth UUID; observed user/active on 2026-11-14.
-- Does not create an account, schema, bucket or application data.
-- Keep ROLLBACK until the operator separately approves the exact grant.
BEGIN;

UPDATE public.user_access
SET role = 'admin', status = 'active'
WHERE user_id = 'dfc4ab20-cdea-4763-b775-b8e0188453a0'::uuid
  AND role = 'user'
  AND status = 'active'
  AND EXISTS (
    SELECT 1 FROM auth.users
    WHERE id = 'dfc4ab20-cdea-4763-b775-b8e0188453a0'::uuid
  )
RETURNING user_id, role, status;

-- Expected after separate approval: exactly one returned row; zero requires
-- rechecking the account/state, not widening the WHERE clause.
ROLLBACK;

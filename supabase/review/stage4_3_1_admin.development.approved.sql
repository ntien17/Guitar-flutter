-- Operator explicitly approved this exact account promotion in Stage 4.3.1.
-- NOT EXECUTED BY THE AGENT.
-- Run the WHOLE FILE in Supabase SQL Editor only after confirming Dashboard
-- project ref: tegpwgotenoqisbwigqv (Development), operator postgres.
-- This changes one existing user_access row; it creates no Auth account.
BEGIN;

DO $grant_admin$
DECLARE
  changed_rows integer;
BEGIN
  IF current_database() <> 'postgres' OR current_user <> 'postgres' THEN
    RAISE EXCEPTION 'Expected postgres database and operator; stop.';
  END IF;

  UPDATE public.user_access
  SET role = 'admin', status = 'active'
  WHERE user_id = 'dfc4ab20-cdea-4763-b775-b8e0188453a0'::uuid
    AND role = 'user'
    AND status = 'active'
    AND EXISTS (
      SELECT 1 FROM auth.users
      WHERE id = 'dfc4ab20-cdea-4763-b775-b8e0188453a0'::uuid
    );

  GET DIAGNOSTICS changed_rows = ROW_COUNT;
  IF changed_rows <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one existing user/active row; recheck state. No change committed.';
  END IF;
END;
$grant_admin$;

SELECT user_id, role, status
FROM public.user_access
WHERE user_id = 'dfc4ab20-cdea-4763-b775-b8e0188453a0'::uuid;

COMMIT;

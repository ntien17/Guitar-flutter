-- REVIEW ONLY. Manual first-Admin bootstrap, after approved Stage 3 core.
-- No email/metadata lookup, no account creation, no automatic promotion.
-- Choose the UUID yourself from Development > Authentication > Users.
-- Keep this file closed; change the gate/ref/UUID and final ROLLBACK only
-- after explicit approval of this complete transaction on Development.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $review$
DECLARE
  review_approved boolean := false;
  confirmed_dev_project_ref text := '__CONFIRMED_DEV_PROJECT_REF__';
  first_admin_uuid text := '__EXACT_DEVELOPMENT_USER_UUID__';
  target_id uuid;
  changed integer;
BEGIN
  IF NOT review_approved OR confirmed_dev_project_ref <> 'tegpwgotenoqisbwigqv'
    OR first_admin_uuid !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    RAISE EXCEPTION 'Not approved. Confirm Development project and exact existing user UUID first.';
  END IF;
  IF current_database() <> 'postgres' OR current_user <> 'postgres'
    OR current_setting('session_replication_role') <> 'origin'
    OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system()) <> '7692130048193495360' THEN
    RAISE EXCEPTION 'Unexpected Development database/operator/cluster.';
  END IF;
  IF to_regclass('public.user_access') IS NULL THEN
    RAISE EXCEPTION 'Approved Stage 3 core must already be applied.';
  END IF;
  target_id := first_admin_uuid::uuid;
  LOCK TABLE public.user_access IN SHARE ROW EXCLUSIVE MODE;
  IF EXISTS (SELECT 1 FROM public.user_access WHERE role = 'admin') THEN
    RAISE EXCEPTION 'An Admin already exists. Do not rerun first-Admin bootstrap; review that account instead.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = target_id)
    OR NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = target_id)
    OR NOT EXISTS (SELECT 1 FROM public.reminders WHERE user_id = target_id) THEN
    RAISE EXCEPTION 'Selected user/profile/reminders missing; investigate signup, do not fabricate or repair rows here.';
  END IF;
  UPDATE public.user_access SET role = 'admin'
    WHERE user_id = target_id AND role = 'user' AND status = 'active';
  GET DIAGNOSTICS changed = ROW_COUNT;
  IF changed <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one provisioned active User. No account was promoted.';
  END IF;
END;
$review$;

-- No permissions or signup/defaults changed. One existing role changes only
-- when the transaction is explicitly approved AND committed by the operator.
ROLLBACK;

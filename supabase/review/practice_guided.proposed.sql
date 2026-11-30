-- REVIEW ONLY: after independently approved Stage 3 + MVP schema.
-- Keep previous review files unchanged. No data reset, repair or seed.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $review$
DECLARE review_approved boolean := false;
        confirmed_dev_project_ref text := '__CONFIRMED_DEV_PROJECT_REF__';
BEGIN
  IF NOT review_approved OR confirmed_dev_project_ref='__CONFIRMED_DEV_PROJECT_REF__' OR btrim(confirmed_dev_project_ref)='' THEN
    RAISE EXCEPTION 'Review Development project and this SQL before approval.';
  END IF;
  IF current_database()<>'postgres' OR current_user<>'postgres'
    OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system())<>'7692130048193495360' THEN
    RAISE EXCEPTION 'Unexpected Development identity.';
  END IF;
  IF to_regclass('public.exercise_attempts') IS NULL OR to_regclass('public.user_access') IS NULL THEN
    RAISE EXCEPTION 'Approved MVP schema must already exist.';
  END IF;
  IF EXISTS(SELECT FROM pg_catalog.pg_attribute WHERE attrelid='public.practice_sessions'::regclass AND attname='practice_config' AND NOT attisdropped) THEN
    RAISE EXCEPTION 'Column already exists; review instead of rerunning.';
  END IF;
END;
$review$;
ALTER TABLE public.practice_sessions ADD COLUMN practice_config jsonb
  CHECK (practice_config IS NULL OR jsonb_typeof(practice_config)='object');
-- Base MVP grants give authenticated owner-scoped SELECT and no INSERT/UPDATE.
-- Only server validates/choses existing chord IDs and writes this configuration.
REVOKE INSERT (practice_config), UPDATE (practice_config), REFERENCES (practice_config)
  ON public.practice_sessions FROM PUBLIC,anon,authenticated RESTRICT;
DO $checks$
BEGIN
  IF has_column_privilege('authenticated','public.practice_sessions','practice_config','INSERT,UPDATE') THEN
    RAISE EXCEPTION 'Client write grants still exist; apply approved base MVP first.';
  END IF;
END;
$checks$;
ROLLBACK;

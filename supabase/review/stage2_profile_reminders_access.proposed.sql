-- REVIEW ONLY. Not executed by the application or agent.
-- Confirm Development project on Dashboard and refresh the small Stage 2 audit.
-- No CREATE TABLE, data writes, defaults, policies, functions or trigger changes.
-- This file ends in ROLLBACK. Applying requires separate approval and changing
-- ONLY the final ROLLBACK to COMMIT after reviewing all statements.
-- Run the whole file on a fresh dedicated connection, without an outer transaction.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $review$
BEGIN
  IF current_database() <> 'postgres' OR current_user <> 'postgres'
     OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system()) <> '7692130048193495360' THEN
    RAISE EXCEPTION 'Unexpected database/operator/cluster. Confirm Development manually.';
  END IF;
  IF EXISTS (
    SELECT FROM pg_catalog.pg_auth_members m
    JOIN pg_catalog.pg_roles r ON r.oid = m.member
    WHERE r.rolname IN ('anon', 'authenticated')
  ) THEN
    RAISE EXCEPTION 'Client membership changed; review inherited privileges first.';
  END IF;
  IF (SELECT count(*) FROM pg_catalog.pg_class c
      JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname IN ('profiles', 'reminders')
      AND c.relkind = 'r' AND c.relowner = 'postgres'::regrole AND c.relrowsecurity) <> 2 THEN
    RAISE EXCEPTION 'Expected postgres-owned ordinary profiles/reminders with RLS enabled.';
  END IF;
END;
$review$;

-- Table-level REVOKE alone does not remove explicit column ACLs.
-- Enumerate all current non-dropped columns, including any drift; raw ACL drift
-- must be reviewed in the audit before deciding to apply this file.
DO $columns$
DECLARE relation_name text; column_list text;
BEGIN
  FOREACH relation_name IN ARRAY ARRAY['profiles', 'reminders'] LOOP
    SELECT string_agg(format('%I', a.attname), ', ' ORDER BY a.attnum)
      INTO column_list FROM pg_catalog.pg_attribute a
      WHERE a.attrelid = format('public.%I', relation_name)::regclass
        AND a.attnum > 0 AND NOT a.attisdropped;
    EXECUTE format('REVOKE ALL PRIVILEGES (%s) ON TABLE public.%I FROM PUBLIC, anon, authenticated RESTRICT',
      column_list, relation_name);
  END LOOP;
END;
$columns$;

REVOKE ALL PRIVILEGES ON TABLE public.profiles, public.reminders
  FROM PUBLIC, anon, authenticated RESTRICT;

GRANT SELECT (id, full_name, avatar_url, level, created_at)
  ON TABLE public.profiles TO authenticated;
GRANT INSERT (id) ON TABLE public.profiles TO authenticated;
GRANT UPDATE (full_name, avatar_url) ON TABLE public.profiles TO authenticated;

GRANT SELECT (user_id, is_enabled, reminder_time, days_of_week, updated_at)
  ON TABLE public.reminders TO authenticated;
GRANT INSERT (user_id, is_enabled, reminder_time, days_of_week)
  ON TABLE public.reminders TO authenticated;
GRANT UPDATE (is_enabled, reminder_time, days_of_week)
  ON TABLE public.reminders TO authenticated;

-- Owner/service_role access, PK/FK, signup trigger and owner policies remain.
-- timestamps are never accepted from clients. This proposal does NOT add an
-- updated_at trigger: reminders.updated_at retains its existing semantics.
-- This ACL change is not proof of JWT/RLS safety or indirect-path safety.
ROLLBACK;

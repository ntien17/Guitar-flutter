-- Development review copy. Run the readonly inventory first.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '15s';
DO $guard$
DECLARE
  review_approved CONSTANT boolean := false;
BEGIN
  IF NOT review_approved THEN RAISE EXCEPTION 'Separate ACL approval required'; END IF;
  IF current_database() <> 'postgres' OR current_user <> 'postgres'
     OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system()) <> '7692130048193495360'
  THEN RAISE EXCEPTION 'Unexpected Development cluster or operator'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_class WHERE oid = 'public.chords'::regclass
                 AND relkind = 'r' AND relrowsecurity)
     OR NOT has_table_privilege('service_role','public.chords','SELECT')
     OR NOT has_table_privilege('service_role','public.chords','INSERT')
     OR NOT has_table_privilege('service_role','public.chords','UPDATE')
  THEN RAISE EXCEPTION 'Unexpected chord baseline'; END IF;
END
$guard$;

REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
ON TABLE public.chords FROM anon, authenticated;

DO $verify$
BEGIN
  IF EXISTS (
    SELECT 1 FROM (VALUES ('anon'::name), ('authenticated'::name)) AS client(role_name)
    WHERE NOT has_table_privilege(role_name,'public.chords','SELECT')
       OR has_table_privilege(role_name,'public.chords','INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN')
       OR has_any_column_privilege(role_name,'public.chords','INSERT,UPDATE,REFERENCES')
       OR has_table_privilege(role_name,'public.chords','SELECT WITH GRANT OPTION')
       OR has_any_column_privilege(role_name,'public.chords','SELECT WITH GRANT OPTION')
  ) THEN RAISE EXCEPTION 'Unexpected effective chord privileges'; END IF;
END
$verify$;
ROLLBACK;

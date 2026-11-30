-- READ ONLY. Development only. ONE JSON result contains EVERY section.
-- SQL Editor CSV export of only the final result will no longer omit earlier sections.
-- Metadata/function bodies only; no user rows, passwords or JWTs.
begin read only;
with recursive role_paths(root_role, role_oid, path) as (
  select rolname::text, oid, array[oid] from pg_roles
  where rolname in ('anon', 'authenticated')
  union all
  select rp.root_role, m.roleid, rp.path || m.roleid
  from role_paths rp join pg_auth_members m on m.member = rp.role_oid
  where not m.roleid = any(rp.path)
), reports(section, rows) as (
  select 'environment', jsonb_build_object('database', current_database(),
    'user', current_user, 'version', version())
  union all
  select 'columns', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select table_name, column_name, data_type, udt_name, is_nullable, column_default
    from information_schema.columns where table_schema = 'public'
      and table_name in ('profiles', 'reminders') order by table_name, ordinal_position
  ) x
  union all
  select 'constraints', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select conname, contype, convalidated, conrelid::regclass::text as source_table,
      confrelid::regclass::text as referenced_table, pg_get_constraintdef(oid, true) as definition
    from pg_constraint where conrelid in ('public.profiles'::regclass, 'public.reminders'::regclass)
      or confrelid in ('public.profiles'::regclass, 'public.reminders'::regclass)
  ) x
  union all
  select 'tables', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select oid::regclass::text as table_name, relrowsecurity, relforcerowsecurity,
      relowner::regrole::text as owner, relacl
    from pg_class where oid in ('public.profiles'::regclass, 'public.reminders'::regclass)
  ) x
  union all
  select 'indexes', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select tablename, indexname, indexdef from pg_indexes where schemaname = 'public'
      and tablename in ('profiles', 'reminders')
  ) x
  union all
  select 'policies', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select tablename, policyname, permissive, roles, cmd, qual, with_check
    from pg_policies where schemaname = 'public' and tablename in ('profiles', 'reminders')
  ) x
  union all
  select 'triggers', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select t.tgrelid::regclass::text as table_name, t.tgname, t.tgenabled,
      pg_get_triggerdef(t.oid, true) as definition, p.oid::regprocedure::text as function_name,
      p.prosecdef, p.proowner::regrole::text as owner, p.proconfig, p.proacl,
      pg_get_functiondef(p.oid) as function_definition
    from pg_trigger t join pg_proc p on p.oid = t.tgfoid
    where not t.tgisinternal and t.tgrelid in
      ('public.profiles'::regclass, 'public.reminders'::regclass, 'auth.users'::regclass)
  ) x
  union all
  select 'event_triggers', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select e.evtname, e.evtevent, e.evtenabled, e.evttags,
      e.evtowner::regrole::text as owner, e.evtfoid::regprocedure::text as function_name
    from pg_event_trigger e
  ) x
  union all
  select 'table_grants', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select table_name, grantor, grantee, privilege_type, is_grantable
    from information_schema.table_privileges where table_schema = 'public'
      and table_name in ('profiles', 'reminders')
  ) x
  union all
  select 'column_grants', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select table_name, column_name, grantor, grantee, privilege_type, is_grantable
    from information_schema.column_privileges where table_schema = 'public'
      and table_name in ('profiles', 'reminders')
  ) x
  union all
  select 'column_acls', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select attrelid::regclass::text as table_name, attname, attacl from pg_attribute
    where attrelid in ('public.profiles'::regclass, 'public.reminders'::regclass)
      and attnum > 0 and not attisdropped
  ) x
  union all
  select 'reachable_roles', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select distinct rp.root_role, r.rolname, r.rolsuper, r.rolbypassrls, r.rolinherit,
      pg_has_role(rp.root_role, r.oid, 'USAGE') as effective_without_set_role
    from role_paths rp join pg_roles r on r.oid = rp.role_oid
  ) x
  union all
  select 'membership_edges', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select m.member::regrole::text as member, m.roleid::regrole::text as parent,
      to_jsonb(m) as membership_options
    from pg_auth_members m where m.member in (select role_oid from role_paths)
  ) x
  union all
  select 'effective_table_privileges', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select r.role_name, t.table_name, p.privilege,
      has_table_privilege(r.role_name, t.table_name, p.privilege) as allowed,
      has_table_privilege(r.role_name, t.table_name, p.privilege || ' WITH GRANT OPTION') as grantable
    from (values ('anon'), ('authenticated')) r(role_name)
    cross join (values ('public.profiles'), ('public.reminders')) t(table_name)
    cross join (values ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'),
      ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) p(privilege)
  ) x
  union all
  select 'effective_column_privileges', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select r.role_name, a.attrelid::regclass::text as table_name, a.attname, p.privilege,
      has_column_privilege(r.role_name, a.attrelid, a.attname, p.privilege) as allowed,
      has_column_privilege(r.role_name, a.attrelid, a.attname,
        p.privilege || ' WITH GRANT OPTION') as grantable
    from (values ('anon'), ('authenticated')) r(role_name)
    cross join pg_attribute a
    cross join (values ('SELECT'), ('INSERT'), ('UPDATE'), ('REFERENCES')) p(privilege)
    where a.attrelid in ('public.profiles'::regclass, 'public.reminders'::regclass)
      and a.attnum > 0 and not a.attisdropped
  ) x
  union all
  -- Include invoker functions too: they can call other privileged functions.
  select 'public_functions', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select p.oid::regprocedure::text as function_name, p.prorettype::regtype::text as return_type,
      p.prosecdef, p.proowner::regrole::text as owner, p.proconfig, p.proacl,
      md5(p.prosrc) as body_md5, pg_get_functiondef(p.oid) as definition,
      has_function_privilege('anon', p.oid, 'EXECUTE') as anon_execute,
      has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_execute
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prokind = 'f'
  ) x
  union all
  select 'public_schema_permissions', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select r.role_name, has_schema_privilege(r.role_name, 'public', 'USAGE') as usage,
      has_schema_privilege(r.role_name, 'public', 'CREATE') as create_objects
    from (values ('anon'), ('authenticated')) r(role_name)
  ) x
  union all
  select 'views_to_review', coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
    select n.nspname, c.relname, c.relkind, c.reloptions,
      c.relowner::regrole::text as owner, c.relacl, pg_get_viewdef(c.oid, true) as definition
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where c.relkind in ('v', 'm') and n.nspname not in ('pg_catalog', 'information_schema')
      and (pg_get_viewdef(c.oid, true) ilike '%profiles%'
        or pg_get_viewdef(c.oid, true) ilike '%reminders%')
  ) x
)
select jsonb_pretty(jsonb_object_agg(section, rows)) as audit_report from reports;
commit;

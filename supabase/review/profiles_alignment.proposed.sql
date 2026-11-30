-- GUITAR LEARNING - DATABASE ALIGNMENT v4 (REVIEW ONLY, 12/11/2026)
-- Only this file is changed. No Flutter changes; no Supabase SQL execution.
-- One-shot candidate outside migrations. Do NOT run the Part A CREATE TABLE.
--
-- OPERATOR CONFIGURATION (first DO block; deliberately blocked by default):
-- 1. Confirm the Development project ref on Dashboard, the database name and
--    physical cluster system_identifier. Do not copy identity from production.
--    Read-only preparation, run separately ONLY on the confirmed dev project:
--      SELECT current_database(), system_identifier::text
--      FROM pg_catalog.pg_control_system();
--      SELECT oid::regprocedure, md5(prosrc), pg_get_functiondef(oid)
--      FROM pg_catalog.pg_proc WHERE oid IN
--        ('public.handle_new_user()'::regprocedure,
--         'public.rls_auto_enable()'::regprocedure);
--    Fill the expected identity and independently reviewed body hashes below.
--    If pg_control_system() is unavailable/denied: STOP; agree an alternative
--    trusted server identity before adapting SQL. Never omit the identity gate.
-- 2. Review complete profiles/reminders audit, all API exposed schemas, roles,
--    RPCs/functions (including wrappers/dynamic SQL), views and event triggers.
--    Adjust reviewed_exposed_schemas to the actual API settings, and explicitly
--    allowlist only reviewed alternate routine/view catalog fingerprints.
--    Empty maps permit no unknown alternate routes. A hash is NOT an approval.
--    The two FOR route IN SELECT queries below can be copied as standalone
--    read-only SELECTs to obtain fingerprints (replace reviewed_exposed_schemas
--    with the confirmed literal schema array); do not execute the migration
--    or turn approval on just to discover the route inventory.
-- 3. Review the no-client-DELETE reminders decision (disable with is_enabled).
--    Then set review_approved=true. No session GUC can pre-approve this v4 gate.
--    A project-ref string alone cannot prove Development. The server identity
--    check binds this script to the cluster/database audited on Dashboard;
--    copied physical clusters can share system_identifier, so operator context
--    remains required. Do not claim SQL can independently label dev/prod.
--
-- TRANSACTION CONTRACT:
-- Execute the WHOLE file in one dedicated connection, outside any existing
-- transaction. BEGIN + DDL/ACL + assertions + COMMIT are one transaction.
-- SQL alone cannot reliably detect an already-open explicit transaction in all
-- clients; a fresh dedicated connection is a required execution precondition.
-- No swallowed errors, no per-statement auto-commit, no CONCURRENTLY commands.
-- Any error aborts the transaction: ROLLBACK (or disconnect) before retrying;
-- do not execute later fragments to bypass a failed assertion. After COMMIT,
-- rollback is no longer possible without a separately reviewed reverse change.
-- ACCESS EXCLUSIVE locks briefly block profiles/reminders traffic/signup; use
-- a quiet Development window with no concurrent administrative DDL/role grants.
-- lock/statement timeouts abort, not partially apply. statement_timeout is per
-- statement, not a total transaction limit; do not leave this transaction idle.
--
-- REVIEW REPORT / SOURCES:
-- - BEFORE UPDATE invoker helpers only edit the in-memory NEW tuple and RETURN
--   NEW. They execute no UPDATE SQL, so do not require caller UPDATE(updated_at).
--   Explicit client SET updated_at is rejected by column ACL before the trigger.
--   Do not make helpers SECURITY DEFINER or grant protected-column UPDATE.
-- - Invalid changed id/user_id/created_at raises 23514 instead of silently
--   restoring OLD. IS DISTINCT FROM handles NULL; same-value assignments and
--   ordinary name/avatar/settings updates remain valid (subject to their ACL).
--   A direct forbidden client column assignment normally fails earlier: 42501.
-- - PostgreSQL table REVOKE also revokes corresponding column grants. Column-
--   only REVOKE cannot override a remaining table grant. Explicit column REVOKE
--   below remains intentional, qualified, RESTRICT, and covers all four column
--   privilege kinds; no CASCADE or role-membership changes are performed.
-- - Trigger EXECUTE is checked when installing the trigger; helpers are installed
--   as postgres, and client EXECUTE is revoked. Runtime behavior must be checked
--   on the actual Development PostgreSQL version after approval.
-- - Local fixture/parser verification results are recorded at the end of file.
--   No real Supabase signup, RPC/view integration or two-user JWT RLS test has
--   been run. Metadata/fingerprints do not prove absence of dynamic bypasses.
-- Official PostgreSQL references:
-- https://www.postgresql.org/docs/17/sql-revoke.html
-- https://www.postgresql.org/docs/17/sql-createtrigger.html
-- https://www.postgresql.org/docs/17/trigger-definition.html
-- https://www.postgresql.org/docs/17/sql-createview.html
-- https://www.postgresql.org/docs/17/role-membership.html

begin;
set local lock_timeout = '5s';
set local statement_timeout = '30s';
set local idle_in_transaction_session_timeout = '60s';
set local search_path = pg_catalog;

do $$
declare
  -- Fill from a fresh audit of the project confirmed as Development on Dashboard.
  review_approved constant boolean := false;
  dashboard_project_ref constant text := '__CONFIRMED_DEV_PROJECT_REF__';
  expected_database constant text := 'postgres';
  expected_system_identifier constant text := '__DEV_SYSTEM_IDENTIFIER__';
  expected_signup_body_md5 constant text := '__AUDITED_SIGNUP_BODY_MD5__';
  expected_rls_body_md5 constant text := '__AUDITED_RLS_BODY_MD5__';
  -- Confirm the COMPLETE PostgREST exposed-schema list on Dashboard.
  reviewed_exposed_schemas constant text[] := array['public'];
  -- Explicitly reviewed alternate routes only: {"schema.signature(args)":"fingerprint"}.
  -- Empty maps FAIL CLOSED if any additional client-callable route is found.
  reviewed_routines constant jsonb := '{}'::jsonb;
  reviewed_views constant jsonb := '{}'::jsonb;
  route record;
begin
  if current_user <> 'postgres' then
    raise exception 'Run only as the reviewed Development owner (postgres)';
  end if;
  if not review_approved or dashboard_project_ref !~ '^[a-z0-9]{20}$'
    or expected_system_identifier !~ '^[0-9]+$'
    or expected_signup_body_md5 !~ '^[a-f0-9]{32}$'
    or expected_rls_body_md5 !~ '^[a-f0-9]{32}$' then
    raise exception 'V4 is review-only: fill Development identity/body fingerprints and explicitly approve the complete audit first';
  end if;
  -- A project ref string/GUC/current_database() alone is NOT a server identity.
  -- Permission failure on pg_control_system() is a blocker, not a skipped check.
  if current_database() is distinct from expected_database
    or (select system_identifier::text from pg_catalog.pg_control_system())
       is distinct from expected_system_identifier then
    raise exception 'Connected database/cluster does not match the reviewed Development identity';
  end if;
  if current_setting('server_version_num')::integer < 150000
    or current_setting('session_replication_role') <> 'origin' then
    raise exception 'Requires PostgreSQL 15+ with normal origin trigger execution';
  end if;
  if to_regclass('public.profiles') is null or to_regclass('public.reminders') is null
    or to_regclass('auth.users') is null then
    raise exception 'Expected audited tables are missing';
  end if;
  lock table public.profiles, public.reminders in access exclusive mode;
  if (select count(*) from pg_roles where rolname in ('anon','authenticated')) <> 2
    or exists (select 1 from pg_roles where rolname in ('anon','authenticated')
      and (rolsuper or rolbypassrls or rolcreaterole or rolcreatedb or rolreplication)) then
    raise exception 'Missing or privileged client role';
  end if;
  -- The supplied audit reports no outgoing memberships for these two roles.
  -- Reject ANY drift, including NOINHERIT + SET ROLE paths. Do not modify roles.
  if exists (select 1 from pg_auth_members m join pg_roles r on r.oid = m.member
    where r.rolname in ('anon','authenticated')) then
    raise exception 'Client role membership found: review INHERIT/SET/ADMIN paths before adapting v4';
  end if;
  if exists (select 1 from pg_class where oid in
    ('public.profiles'::regclass,'public.reminders'::regclass)
    and (relkind <> 'r' or relispartition or relowner <> 'postgres'::regrole))
    or exists (select 1 from pg_inherits where inhrelid in
      ('public.profiles'::regclass,'public.reminders'::regclass)
      or inhparent in ('public.profiles'::regclass,'public.reminders'::regclass))
    or exists (select 1 from pg_rewrite where ev_class in
      ('public.profiles'::regclass,'public.reminders'::regclass)) then
    raise exception 'Unexpected owner/table kind/inheritance/rewrite rule';
  end if;
  if not has_schema_privilege('authenticated','public','USAGE')
    or not has_schema_privilege('authenticated','auth','USAGE')
    or not has_function_privilege('authenticated','auth.uid()','EXECUTE') then
    raise exception 'Authenticated lacks expected schema/auth.uid access required by the owner-policy contract';
  end if;
  if exists (select 1 from pg_roles r where rolname in ('anon','authenticated')
    and has_schema_privilege(r.oid, 'public', 'CREATE')) then
    raise exception 'Client CREATE on public requires separate schema privilege review';
  end if;
  if exists (
    select 1 from (values ('public.profiles'::regclass, 'id'),
      ('public.reminders'::regclass, 'user_id')) e(relation_id, column_name)
    where not exists (select 1 from pg_constraint c
      where c.conrelid = e.relation_id and c.contype = 'p' and c.convalidated
        and c.conkey = array[(select attnum from pg_attribute
          where attrelid = e.relation_id and attname = e.column_name and not attisdropped)])) then
    raise exception 'Unexpected profiles/reminders primary key';
  end if;
  if exists (
    select 1 from (values
      ('public.profiles'::regclass, 'id', 'auth.users'::regclass, 'id'),
      ('public.reminders'::regclass, 'user_id', 'public.profiles'::regclass, 'id')
    ) e(source_id, source_column, target_id, target_column)
    where not exists (select 1 from pg_constraint c
      where c.conrelid = e.source_id and c.confrelid = e.target_id
        and c.contype = 'f' and c.convalidated and c.confdeltype = 'c'
        and c.conkey = array[(select attnum from pg_attribute
          where attrelid = e.source_id and attname = e.source_column and not attisdropped)]
        and c.confkey = array[(select attnum from pg_attribute
          where attrelid = e.target_id and attname = e.target_column and not attisdropped)])) then
    raise exception 'Unexpected validated CASCADE foreign keys; do not repair automatically';
  end if;
  if (select count(*) from pg_attribute where attrelid in
    ('public.profiles'::regclass, 'public.reminders'::regclass)
    and attnum > 0 and not attisdropped) <> 10 then
    raise exception 'Unexpected additional/missing columns: refresh full schema audit';
  end if;
  -- Require the audited column types. Do not guess a schedule/time conversion.
  if (select count(*) from pg_attribute a join (values
    ('public.profiles'::regclass, 'id', 'uuid'::regtype),
    ('public.profiles'::regclass, 'full_name', 'text'::regtype),
    ('public.profiles'::regclass, 'avatar_url', 'text'::regtype),
    ('public.profiles'::regclass, 'level', 'text'::regtype),
    ('public.profiles'::regclass, 'created_at', 'timestamptz'::regtype),
    ('public.reminders'::regclass, 'user_id', 'uuid'::regtype),
    ('public.reminders'::regclass, 'is_enabled', 'bool'::regtype),
    ('public.reminders'::regclass, 'reminder_time', 'text'::regtype),
    ('public.reminders'::regclass, 'days_of_week', 'int4[]'::regtype),
    ('public.reminders'::regclass, 'updated_at', 'timestamptz'::regtype)
  ) e(relation_id, column_name, type_id)
    on a.attrelid = e.relation_id and a.attname = e.column_name and a.atttypid = e.type_id
    where a.attnum > 0 and not a.attisdropped) <> 10 then
    raise exception 'Column types differ from the reviewed profiles/reminders schema';
  end if;
  -- These defaults are relied on by INSERT(id) and the preserved reminder flow.
  -- No backfill or corrective ALTER is attempted if the audit has drifted.
  if exists (
    select 1 from (values
      ('public.profiles'::regclass,'full_name',quote_literal('Người chơi Guitar') || '::text'),
      ('public.profiles'::regclass,'level',quote_literal('basic') || '::text'),
      ('public.profiles'::regclass,'created_at','now()'),
      ('public.reminders'::regclass,'is_enabled','true'),
      ('public.reminders'::regclass,'reminder_time',quote_literal('20:00') || '::text'),
      ('public.reminders'::regclass,'days_of_week',quote_literal('{1,2,3,4,5}') || '::integer[]'),
      ('public.reminders'::regclass,'updated_at','now()')
    ) e(relation_id,column_name,expected_default)
    where not exists (select 1 from pg_attribute a join pg_attrdef d
      on d.adrelid=a.attrelid and d.adnum=a.attnum
      where a.attrelid=e.relation_id and a.attname=e.column_name
        and not a.attisdropped and pg_get_expr(d.adbin,d.adrelid)=e.expected_default))
    or exists (select 1 from pg_attribute where attrelid='public.profiles'::regclass
      and attname='full_name' and not attnotnull) then
    raise exception 'Audited defaults/full_name nullability differ: stop, do not rewrite data/defaults';
  end if;
  if exists (select 1 from pg_class where oid in
    ('public.profiles'::regclass, 'public.reminders'::regclass) and (not relrowsecurity or relforcerowsecurity)) then
    raise exception 'Expected RLS enabled, FORCE RLS false on both audited tables';
  end if;
  if exists (select 1 from pg_trigger
    where tgrelid in ('public.profiles'::regclass, 'public.reminders'::regclass) and not tgisinternal) then
    raise exception 'Profile/reminders trigger exists: adapt touch triggers after review';
  end if;
  -- Fail on policy drift rather than assuming that an ACL-only check proves RLS.
  if (select count(*) from pg_policy where polrelid='public.profiles'::regclass) <> 3
    or (select count(*) from pg_policy where polrelid='public.reminders'::regclass) <> 1
    or exists (
      select 1 from (values
        ('public.profiles'::regclass,'r',true,false,'auth.uid=id'),
        ('public.profiles'::regclass,'a',false,true,'auth.uid=id'),
        ('public.profiles'::regclass,'w',true,true,'auth.uid=id'),
        ('public.reminders'::regclass,'*',true,true,'auth.uid=user_id')
      ) e(relation_id,command,needs_using,needs_check,expression)
      where not exists (select 1 from pg_policy x where x.polrelid=e.relation_id
        and x.polcmd::text=e.command and x.polpermissive
        and x.polroles=array['authenticated'::regrole::oid]
        and case when e.needs_using then
          regexp_replace(pg_get_expr(x.polqual,x.polrelid),'[[:space:]()]','','g')=e.expression
          else x.polqual is null end
        and case when e.needs_check then
          regexp_replace(pg_get_expr(x.polwithcheck,x.polrelid),'[[:space:]()]','','g')=e.expression
          else x.polwithcheck is null end)) then
    raise exception 'Owner policies differ from the supplied audit: review before adapting v4';
  end if;
  if to_regprocedure('public.guitar_learning_profile_alignment_touch_v1()') is not null
    or to_regprocedure('public.guitar_learning_reminders_alignment_touch_v1()') is not null
    or exists (select 1 from pg_policy where polrelid in
      ('public.profiles'::regclass,'public.reminders'::regclass)
      and polname in ('guitar_learning_profiles_owner_guard_v1','guitar_learning_reminders_owner_guard_v1')) then
    raise exception 'V4 objects already exist: this candidate is one-shot, not a rerun/repair';
  end if;
  if not exists (select 1 from pg_proc where oid = 'public.handle_new_user()'::regprocedure
    and prorettype = 'trigger'::regtype and prosecdef and proowner = 'postgres'::regrole)
    or not exists (select 1 from pg_proc where oid = 'public.rls_auto_enable()'::regprocedure
    and prorettype = 'event_trigger'::regtype and prosecdef and proowner = 'postgres'::regrole) then
    raise exception 'Function identity/owner/type differs from reviewed definitions';
  end if;
  if exists (select 1 from pg_proc p join pg_language l on l.oid=p.prolang
    where p.oid in ('public.handle_new_user()'::regprocedure,'public.rls_auto_enable()'::regprocedure)
      and l.lanname <> 'plpgsql')
    or not exists (select 1 from pg_proc p, lateral pg_options_to_table(p.proconfig) o
      where p.oid='public.rls_auto_enable()'::regprocedure
        and o.option_name='search_path' and o.option_value='pg_catalog') then
    raise exception 'Known function language/rls_auto_enable search_path differs from audit';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.handle_new_user()'::regprocedure)
      is distinct from expected_signup_body_md5
    or (select md5(prosrc) from pg_proc where oid = 'public.rls_auto_enable()'::regprocedure)
      is distinct from expected_rls_body_md5 then
    raise exception 'Function body differs from the independently reviewed audit';
  end if;
  if exists (select 1 from pg_trigger where tgrelid = 'auth.users'::regclass
    and not tgisinternal and tgname <> 'on_auth_user_created') then
    raise exception 'Additional auth.users trigger requires explicit review before adapting v4';
  end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'auth.users'::regclass
    and tgname = 'on_auth_user_created' and not tgisinternal
    and tgfoid = 'public.handle_new_user()'::regprocedure
    and tgtype = 5 and tgenabled in ('O', 'A') and tgqual is null) then
    -- tgtype = ROW(1) + INSERT(4), without BEFORE(2): AFTER INSERT FOR EACH ROW.
    raise exception 'Expected enabled AFTER INSERT signup trigger';
  end if;
  -- All caller-visible RPCs in the confirmed exposed schemas, plus caller-
  -- executable SECURITY DEFINER routines in any non-system schema. Invoker
  -- wrappers also require review: they may call privileged functions indirectly.
  for route in
    select p.oid::regprocedure::text as identity,
      md5(jsonb_build_object('definition', pg_get_functiondef(p.oid),
        'owner', p.proowner, 'acl', p.proacl,
        'anon_execute', has_function_privilege('anon',p.oid,'EXECUTE'),
        'authenticated_execute', has_function_privilege('authenticated',p.oid,'EXECUTE'))::text) as fingerprint
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where p.prokind in ('f','p') and n.nspname !~ '^pg_' and n.nspname <> 'information_schema'
      and (n.nspname = any(reviewed_exposed_schemas) or p.prosecdef)
      and p.oid not in ('public.handle_new_user()'::regprocedure,'public.rls_auto_enable()'::regprocedure)
      and exists (select 1 from pg_roles r where r.rolname in ('anon','authenticated')
        and has_schema_privilege(r.oid,n.oid,'USAGE') and has_function_privilege(r.oid,p.oid,'EXECUTE'))
  loop
    if reviewed_routines ->> route.identity is distinct from route.fingerprint then
      raise exception 'Unreviewed callable routine: %', route.identity
        using detail = 'Catalog fingerprint: ' || route.fingerprint,
          hint = 'Inspect owner, definition, ACL, search_path, and indirect/dynamic calls. Only then add its fingerprint to reviewed_routines; never approve from a hash alone.';
    end if;
  end loop;
  -- Review all client-accessible non-system views/materialized views, not just
  -- names/definitions containing profiles. Definer views can bypass base ACL/RLS.
  for route in
    select format('%I.%I',n.nspname,c.relname) as identity,
      md5(jsonb_build_object('definition',pg_get_viewdef(c.oid,true),
        'owner',c.relowner,'acl',c.relacl,'options',c.reloptions,
        'column_acls',(select jsonb_agg(jsonb_build_array(a.attname,a.attacl) order by a.attnum)
          from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped))::text) as fingerprint
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where c.relkind in ('v','m') and n.nspname !~ '^pg_' and n.nspname <> 'information_schema'
      and exists (select 1 from pg_roles r where r.rolname in ('anon','authenticated')
        and has_schema_privilege(r.oid,n.oid,'USAGE')
        and (has_any_column_privilege(r.oid,c.oid,'SELECT,INSERT,UPDATE,REFERENCES')
          or has_table_privilege(r.oid,c.oid,'DELETE')))
  loop
    if reviewed_views ->> route.identity is distinct from route.fingerprint then
      raise exception 'Unreviewed client-accessible view: %', route.identity
        using detail = 'Catalog fingerprint: ' || route.fingerprint,
          hint = 'Review view owner/security_invoker, underlying relations/functions, column grants, RLS and write rules before allowlisting. Materialized copies need their own access controls.';
    end if;
  end loop;

end;
$$;

-- Capture metadata only, never user rows. Assert invariants before COMMIT.
select set_config('guitar_learning.v4_preserved_metadata',
  (jsonb_build_object(
    'callable_routines', (select jsonb_agg(jsonb_build_array(p.oid,
      md5(pg_get_functiondef(p.oid)),p.proowner,p.proacl) order by p.oid)
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where p.prokind in ('f','p') and n.nspname !~ '^pg_' and n.nspname<>'information_schema'
        and p.oid not in ('public.handle_new_user()'::regprocedure,'public.rls_auto_enable()'::regprocedure)
        and exists (select 1 from pg_roles r where r.rolname in ('anon','authenticated')
          and has_schema_privilege(r.oid,n.oid,'USAGE') and has_function_privilege(r.oid,p.oid,'EXECUTE'))),
    'accessible_views', (select jsonb_agg(jsonb_build_array(c.oid,
      md5(pg_get_viewdef(c.oid,true)),c.relowner,c.relacl,c.reloptions,
      (select jsonb_agg(jsonb_build_array(a.attname,a.attacl) order by a.attnum)
        from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped)) order by c.oid)
      from pg_class c join pg_namespace n on n.oid=c.relnamespace
      where c.relkind in ('v','m') and n.nspname !~ '^pg_' and n.nspname<>'information_schema'
        and exists (select 1 from pg_roles r where r.rolname in ('anon','authenticated')
          and has_schema_privilege(r.oid,n.oid,'USAGE')
          and (has_any_column_privilege(r.oid,c.oid,'SELECT,INSERT,UPDATE,REFERENCES')
            or has_table_privilege(r.oid,c.oid,'DELETE')))),
    'constraints', (select jsonb_agg(to_jsonb(c) order by c.oid) from pg_constraint c
      where c.conrelid in ('public.profiles'::regclass,'public.reminders'::regclass)
         or c.confrelid in ('public.profiles'::regclass,'public.reminders'::regclass)),
    'existing_columns', (select jsonb_agg(jsonb_build_array(a.attrelid,a.attnum,a.attname,
      a.atttypid,a.atttypmod,a.attnotnull,a.attcollation,a.attidentity,a.attgenerated,
      pg_get_expr(d.adbin,d.adrelid)) order by a.attrelid,a.attnum)
      from pg_attribute a left join pg_attrdef d on d.adrelid=a.attrelid and d.adnum=a.attnum
      where a.attrelid in ('public.profiles'::regclass,'public.reminders'::regclass)
        and a.attnum>0 and not a.attisdropped
        and not (a.attrelid='public.profiles'::regclass and a.attname='updated_at')),
    'existing_policies', (select jsonb_agg(to_jsonb(x) order by x.oid) from pg_policy x
      where x.polrelid in ('public.profiles'::regclass,'public.reminders'::regclass)
        and x.polname not in ('guitar_learning_profiles_owner_guard_v1','guitar_learning_reminders_owner_guard_v1')),
    'auth_triggers', (select jsonb_agg(to_jsonb(t) order by t.oid) from pg_trigger t
      where t.tgrelid='auth.users'::regclass and not t.tgisinternal),
    'event_triggers', (select jsonb_agg(to_jsonb(e) order by e.oid) from pg_event_trigger e),
    'signup_function', (select to_jsonb(p)-'proacl'-'proconfig' from pg_proc p
      where p.oid='public.handle_new_user()'::regprocedure),
    'signup_other_settings', (select jsonb_agg(o order by o) from pg_proc p,
      lateral unnest(p.proconfig) o where p.oid='public.handle_new_user()'::regprocedure
        and o not like 'search_path=%'),
    'rls_function', (select to_jsonb(p)-'proacl' from pg_proc p
      where p.oid='public.rls_auto_enable()'::regprocedure)
  ))::text, true);

-- Record bodies for an invariant check. ALTER FUNCTION changes configuration,
-- not source, return type, owner, SECURITY DEFINER or trigger binding.
select set_config('guitar_learning.signup_body_before',
  (select md5(prosrc) from pg_proc where oid = 'public.handle_new_user()'::regprocedure), true);
select set_config('guitar_learning.rls_body_before',
  (select md5(prosrc) from pg_proc where oid = 'public.rls_auto_enable()'::regprocedure), true);

-- All table references in the reviewed signup body are schema-qualified.
-- Built-in coalesce/split_part remain available via implicit pg_catalog.
alter function public.handle_new_user() set search_path = '';
revoke all privileges on function public.handle_new_user() from public, anon, authenticated restrict;
-- Preserve existing pg_catalog search_path and the event trigger itself.
revoke all privileges on function public.rls_auto_enable() from public, anon, authenticated restrict;
-- Do NOT revoke postgres/service_role or change either function body.

-- No data backfill: old rows retain NULL, new inserts get database time.
-- Existing updated_at is deliberately a blocker rather than silently altered.
do $$
begin
  if exists (select 1 from pg_attribute where attrelid = 'public.profiles'::regclass
    and attname = 'updated_at' and attnum > 0 and not attisdropped) then
    raise exception 'updated_at already exists: review type/default/trigger before adapting this one-shot migration';
  end if;
end;
$$;
alter table public.profiles add column updated_at timestamptz;
alter table public.profiles alter column updated_at set default now();
create function public.guitar_learning_profile_alignment_touch_v1()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if new.id is distinct from old.id then
    raise exception using errcode = '23514', message = 'profiles.id cannot be changed';
  end if;
  if new.created_at is distinct from old.created_at then
    raise exception using errcode = '23514', message = 'profiles.created_at cannot be changed';
  end if;
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;
revoke all privileges on function public.guitar_learning_profile_alignment_touch_v1()
  from public, anon, authenticated restrict;
create trigger guitar_learning_profile_alignment_touch_v1
before update on public.profiles for each row
execute function public.guitar_learning_profile_alignment_touch_v1();

-- Audited reminders has updated_at timestamptz, but no update trigger.
-- Keep scheduling defaults/body unchanged; timestamp is now database-managed.
create function public.guitar_learning_reminders_alignment_touch_v1()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if new.user_id is distinct from old.user_id then
    raise exception using errcode = '23514', message = 'reminders.user_id cannot be changed';
  end if;
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;
revoke all privileges on function public.guitar_learning_reminders_alignment_touch_v1()
  from public, anon, authenticated restrict;
create trigger guitar_learning_reminders_alignment_touch_v1
before update on public.reminders for each row
execute function public.guitar_learning_reminders_alignment_touch_v1();

-- Retain the reviewed existing SELECT/INSERT/UPDATE permissive owner policies.
-- This restrictive guard grants nothing; it intersects permissive policies.
create policy guitar_learning_reminders_owner_guard_v1 on public.reminders
as restrictive for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy guitar_learning_profiles_owner_guard_v1 on public.profiles
as restrictive for all to authenticated
using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
-- Table REVOKE removes corresponding column grants too (PostgreSQL docs).
-- Repeat column REVOKE explicitly, then assert EFFECTIVE privileges including
-- grant options; warnings alone are not accepted as proof of revocation.
revoke all privileges on table public.profiles, public.reminders from public, anon, authenticated restrict;
do $$
declare col record;
begin
  for col in select a.attname, n.nspname, t.relname
    from pg_attribute a join pg_class t on t.oid = a.attrelid
    join pg_namespace n on n.oid = t.relnamespace
    where a.attrelid in ('public.profiles'::regclass, 'public.reminders'::regclass)
      and attnum > 0 and not attisdropped
  loop
    execute format(
      'revoke select (%1$I), insert (%1$I), update (%1$I), references (%1$I) '
      'on table %2$I.%3$I from public, anon, authenticated restrict',
      col.attname, col.nspname, col.relname);
  end loop;
end;
$$;
grant select (id, full_name, avatar_url, level, created_at, updated_at)
  on public.profiles to authenticated;
grant insert (id) on public.profiles to authenticated;
grant update (full_name, avatar_url) on public.profiles to authenticated;
grant select (user_id, is_enabled, reminder_time, days_of_week, updated_at)
  on public.reminders to authenticated;
grant insert (user_id, is_enabled, reminder_time, days_of_week)
  on public.reminders to authenticated;
grant update (is_enabled, reminder_time, days_of_week)
  on public.reminders to authenticated;
-- No client DELETE: disabling a reminder uses is_enabled = false.
-- user_id cannot be updated; updated_at cannot be inserted/updated by clients.
-- No UPDATE id/level/timestamps; no INSERT level/timestamps/name/avatar.

-- Fail atomically if inherited/remaining grants defeat the exact allowlist.
-- This tests metadata, not real-JWT row isolation. Never claims RLS integration.
do $$
declare r text; t text; c record; p text; expected boolean; f regprocedure;
begin
  foreach r in array array['anon', 'authenticated'] loop
    foreach t in array array['public.profiles', 'public.reminders'] loop
      foreach p in array case when current_setting('server_version_num')::integer >= 170000
        then array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER','MAINTAIN']
        else array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] end loop
        if has_table_privilege(r, t, p) then
          raise exception 'Unexpected effective table privilege: % % % (check inheritance/ownership)', r, t, p;
        end if;
      end loop;
    end loop;
    for c in select attname, attrelid from pg_attribute
      where attrelid in ('public.profiles'::regclass, 'public.reminders'::regclass)
        and attnum > 0 and not attisdropped
    loop
      foreach p in array array['SELECT','INSERT','UPDATE','REFERENCES'] loop
        expected := r = 'authenticated' and (
          (c.attrelid = 'public.profiles'::regclass and (
          (p = 'SELECT' and c.attname = any(array['id','full_name','avatar_url','level','created_at','updated_at']))
          or (p = 'INSERT' and c.attname = 'id')
          or (p = 'UPDATE' and c.attname = any(array['full_name','avatar_url']))))
          or (c.attrelid = 'public.reminders'::regclass and (
            (p = 'SELECT' and c.attname = any(array['user_id','is_enabled','reminder_time','days_of_week','updated_at']))
            or (p = 'INSERT' and c.attname = any(array['user_id','is_enabled','reminder_time','days_of_week']))
            or (p = 'UPDATE' and c.attname = any(array['is_enabled','reminder_time','days_of_week'])))));
        if has_column_privilege(r, c.attrelid, c.attname, p) is distinct from expected
          or has_column_privilege(r, c.attrelid, c.attname, p || ' WITH GRANT OPTION') then
          raise exception 'Unexpected effective column privilege/grant option: % %.%', r, c.attname, p;
        end if;
      end loop;
    end loop;
    foreach f in array array['public.handle_new_user()'::regprocedure,
      'public.rls_auto_enable()'::regprocedure,
      'public.guitar_learning_profile_alignment_touch_v1()'::regprocedure,
      'public.guitar_learning_reminders_alignment_touch_v1()'::regprocedure] loop
      if has_function_privilege(r, f, 'EXECUTE') then
        raise exception 'Client still has effective EXECUTE on % via grants/inheritance', f;
      end if;
    end loop;
  end loop;
  if (jsonb_build_object(
    'callable_routines', (select jsonb_agg(jsonb_build_array(p.oid,
      md5(pg_get_functiondef(p.oid)),p.proowner,p.proacl) order by p.oid)
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where p.prokind in ('f','p') and n.nspname !~ '^pg_' and n.nspname<>'information_schema'
        and p.oid not in ('public.handle_new_user()'::regprocedure,'public.rls_auto_enable()'::regprocedure)
        and exists (select 1 from pg_roles r where r.rolname in ('anon','authenticated')
          and has_schema_privilege(r.oid,n.oid,'USAGE') and has_function_privilege(r.oid,p.oid,'EXECUTE'))),
    'accessible_views', (select jsonb_agg(jsonb_build_array(c.oid,
      md5(pg_get_viewdef(c.oid,true)),c.relowner,c.relacl,c.reloptions,
      (select jsonb_agg(jsonb_build_array(a.attname,a.attacl) order by a.attnum)
        from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped)) order by c.oid)
      from pg_class c join pg_namespace n on n.oid=c.relnamespace
      where c.relkind in ('v','m') and n.nspname !~ '^pg_' and n.nspname<>'information_schema'
        and exists (select 1 from pg_roles r where r.rolname in ('anon','authenticated')
          and has_schema_privilege(r.oid,n.oid,'USAGE')
          and (has_any_column_privilege(r.oid,c.oid,'SELECT,INSERT,UPDATE,REFERENCES')
            or has_table_privilege(r.oid,c.oid,'DELETE')))),
    'constraints', (select jsonb_agg(to_jsonb(c) order by c.oid) from pg_constraint c
      where c.conrelid in ('public.profiles'::regclass,'public.reminders'::regclass)
         or c.confrelid in ('public.profiles'::regclass,'public.reminders'::regclass)),
    'existing_columns', (select jsonb_agg(jsonb_build_array(a.attrelid,a.attnum,a.attname,
      a.atttypid,a.atttypmod,a.attnotnull,a.attcollation,a.attidentity,a.attgenerated,
      pg_get_expr(d.adbin,d.adrelid)) order by a.attrelid,a.attnum)
      from pg_attribute a left join pg_attrdef d on d.adrelid=a.attrelid and d.adnum=a.attnum
      where a.attrelid in ('public.profiles'::regclass,'public.reminders'::regclass)
        and a.attnum>0 and not a.attisdropped
        and not (a.attrelid='public.profiles'::regclass and a.attname='updated_at')),
    'existing_policies', (select jsonb_agg(to_jsonb(x) order by x.oid) from pg_policy x
      where x.polrelid in ('public.profiles'::regclass,'public.reminders'::regclass)
        and x.polname not in ('guitar_learning_profiles_owner_guard_v1','guitar_learning_reminders_owner_guard_v1')),
    'auth_triggers', (select jsonb_agg(to_jsonb(t) order by t.oid) from pg_trigger t
      where t.tgrelid='auth.users'::regclass and not t.tgisinternal),
    'event_triggers', (select jsonb_agg(to_jsonb(e) order by e.oid) from pg_event_trigger e),
    'signup_function', (select to_jsonb(p)-'proacl'-'proconfig' from pg_proc p
      where p.oid='public.handle_new_user()'::regprocedure),
    'signup_other_settings', (select jsonb_agg(o order by o) from pg_proc p,
      lateral unnest(p.proconfig) o where p.oid='public.handle_new_user()'::regprocedure
        and o not like 'search_path=%'),
    'rls_function', (select to_jsonb(p)-'proacl' from pg_proc p
      where p.oid='public.rls_auto_enable()'::regprocedure)
  )) is distinct from
      current_setting('guitar_learning.v4_preserved_metadata')::jsonb then
    raise exception 'Preserved PK/FK/defaults/columns/policies/signup/event metadata changed: aborting all v4 changes';
  end if;
  if not exists (select 1 from pg_proc p, lateral pg_options_to_table(p.proconfig) o
    where p.oid='public.handle_new_user()'::regprocedure and o.option_name='search_path'
      and o.option_value in ('','""')) then
    raise exception 'Signup search_path was not hardened';
  end if;
  if exists (select 1 from pg_roles where rolname in ('anon','authenticated')
    and (rolsuper or rolbypassrls or rolcreaterole or rolcreatedb or rolreplication))
    or exists (select 1 from pg_auth_members m join pg_roles r on r.oid=m.member
      where r.rolname in ('anon','authenticated')) then
    raise exception 'Client role attributes/memberships changed during v4';
  end if;
  if (select count(*) from pg_trigger where not tgisinternal and tgrelid in
    ('public.profiles'::regclass,'public.reminders'::regclass)) <> 2
    or exists (select 1 from pg_proc where oid in
      ('public.guitar_learning_profile_alignment_touch_v1()'::regprocedure,
       'public.guitar_learning_reminders_alignment_touch_v1()'::regprocedure)
      and (prosecdef or proowner <> 'postgres'::regrole)) then
    raise exception 'Unexpected touch triggers/helper privilege mode';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.handle_new_user()'::regprocedure)
      is distinct from current_setting('guitar_learning.signup_body_before')
    or (select md5(prosrc) from pg_proc where oid = 'public.rls_auto_enable()'::regprocedure)
      is distinct from current_setting('guitar_learning.rls_body_before') then
    raise exception 'Reviewed function body changed';
  end if;
end;
$$;
commit;

-- ============================================================================
-- V4 VERIFICATION REPORT (review artifact; no Supabase/migration execution)
-- ============================================================================
-- VERIFIED LOCALLY:
-- * SQL + PL/pgSQL parsed with pglast 8.7 (syntax, not catalog resolution).
-- * PostgreSQL 18.6 / PGlite 0.5.16, isolated in-memory fake-data fixture:
--   27 checks passed using the ACTUAL two helper definitions, trigger bindings,
--   helper REVOKEs, column-REVOKE DO block and GRANT statements extracted from v4.
--   The full migration transaction WAS NOT executed, even on that local fixture.
-- * Both SECURITY INVOKER BEFORE UPDATE triggers work with owner RLS and without
--   authenticated UPDATE(updated_at) or EXECUTE(helper). Explicit timestamp
--   UPDATE fails 42501. No need for a SECURITY DEFINER helper or extra grants.
-- * Changed privileged id/user_id/created_at (including NULL) fails 23514;
--   legitimate permitted UPDATE and same-value immutable fields still work.
--   Legacy NULL created_at and nullable is_enabled UPDATEs are also preserved.
-- * Column REVOKE syntax/semantics works, including the qualified dynamic form.
--   Table REVOKE removes matching column grants; column-only REVOKE does NOT
--   subtract from table-wide grants. Effective ACL detects inherited grants.
-- * A local owner-view example can bypass base-table RLS, demonstrating why
--   base ACL checks alone are insufficient. V4 blocks unreviewed visible views.
--   Actual routine/view inventory and metadata snapshot SELECTs resolved in the
--   fixture; a fake privileged RPC/view was found. pg_control_system() resolved
--   locally; its hosted availability/permission is still unverified.
-- * A deliberate fixture exception aborts its transaction (later SQL: 25P02);
--   ROLLBACK restores BOTH the test DDL and test column-ACL changes.
--   This verifies the PostgreSQL mechanism, not this migration on hosted Supabase.
--
-- STILL REQUIRED BEFORE/AFTER ACTUAL DEVELOPMENT APPLICATION:
-- * Server identity, current audited source hashes, complete exposed schemas,
--   outgoing roles/SET paths, public CREATE, all alternate callable routines,
--   SECURITY DEFINER indirect/dynamic calls, view/materialized-view paths,
--   and enabled event-trigger function bodies must be independently reviewed.
--   A matching fingerprint only freezes metadata; it does not prove safe code.
-- * Confirm the new strict preflight matches the Development catalog/default
--   deparsing/PostgreSQL version and that pg_control_system() is permitted.
--   A failure is a review blocker, not a reason to skip a guard.
-- * Verify new timestamp triggers against real application UPDATE statements;
--   now() is transaction-start time, so repeated updates in one transaction can
--   have the same updated_at. No history is invented/backfilled for old profiles.
-- * Signup/auth trigger still creates profile + reminders with basic / TRUE /
--   20:00 / days 1..5; existing user data, PK/FK CASCADE and schedule values remain.
--   SQL contains no INSERT/UPDATE/DELETE of user rows, no DROP/TRUNCATE, and no
--   CREATE TABLE. Existing source/default/constraint/trigger metadata is compared
--   before COMMIT; no live user-row checksums or disruptive cascade tests are run.
-- * Run profiles_alignment.verify.readonly.sql, full audit comparison, and the
--   prepared A/B JWT manual runner on dedicated Development accounts only after
--   approval/application. Those existing tests complement, not replace, v4's
--   stronger preflight. Actual Auth/RLS/RPC/view integration remains UNTESTED.
-- * Failure before COMMIT rolls back; a successful COMMIT is final. Use a quiet
--   window without concurrent admin changes; fingerprints are not ongoing DDL
--   monitoring and cannot protect against later trusted-owner changes.
-- * No production, Flutter, commit or push operation was performed.

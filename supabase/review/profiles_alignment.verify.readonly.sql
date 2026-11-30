-- POST-MIGRATION METADATA CHECKS ONLY. Development; no user rows are read.
-- Expected result: every check passed=true. Does NOT prove actual JWT RLS.
-- Then rerun full audit and compare PK/FK/defaults/signup bodies with before.
begin read only;
with
roles(role_name) as (values ('anon'), ('authenticated')),
tables(table_name) as (values ('public.profiles'), ('public.reminders')),
functions(function_name, is_definer) as (values
 ('public.handle_new_user()', true), ('public.rls_auto_enable()', true),
 ('public.guitar_learning_profile_alignment_touch_v1()', false),
 ('public.guitar_learning_reminders_alignment_touch_v1()', false)),
columns as (
 select a.attrelid, a.attrelid::regclass::text as table_name, a.attname
 from pg_attribute a where a.attrelid in
 ('public.profiles'::regclass, 'public.reminders'::regclass)
 and a.attnum > 0 and not a.attisdropped
), expected_columns as (
 select r.role_name, c.*, p.privilege, r.role_name = 'authenticated' and (
  (c.attrelid = 'public.profiles'::regclass and (
   (p.privilege = 'SELECT' and c.attname = any(array['id','full_name','avatar_url','level','created_at','updated_at']))
   or (p.privilege = 'INSERT' and c.attname = 'id')
   or (p.privilege = 'UPDATE' and c.attname = any(array['full_name','avatar_url']))))
  or (c.attrelid = 'public.reminders'::regclass and (
   (p.privilege = 'SELECT' and c.attname = any(array['user_id','is_enabled','reminder_time','days_of_week','updated_at']))
   or (p.privilege = 'INSERT' and c.attname = any(array['user_id','is_enabled','reminder_time','days_of_week']))
   or (p.privilege = 'UPDATE' and c.attname = any(array['is_enabled','reminder_time','days_of_week']))))
 ) as expected
 from roles r cross join columns c
 cross join (values ('SELECT'), ('INSERT'), ('UPDATE'), ('REFERENCES')) p(privilege)
), checks as (
 select 'column ' || role_name || ' ' || table_name || '.' || attname || ' ' || privilege as check_name,
  (has_column_privilege(role_name, attrelid, attname, privilege) = expected
   and not has_column_privilege(role_name, attrelid, attname, privilege || ' WITH GRANT OPTION')) as passed
 from expected_columns
 union all
 select 'no table-wide grant ' || role_name || ' ' || table_name || ' ' || privilege,
  not has_table_privilege(role_name, table_name, privilege)
 from roles cross join tables
 cross join (values ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) p(privilege)
 union all
 select 'no client EXECUTE ' || role_name || ' ' || function_name,
  to_regprocedure(function_name) is not null and not coalesce(
   has_function_privilege(role_name, to_regprocedure(function_name), 'EXECUTE'), true)
 from roles cross join functions
 union all
 select 'function identity ' || f.function_name,
  p.proowner = 'postgres'::regrole and p.prosecdef = f.is_definer and p.prokind = 'f'
 from functions f left join pg_proc p on p.oid = to_regprocedure(f.function_name)
 union all
 select 'RLS enabled ' || table_name,
  coalesce((select relrowsecurity from pg_class where oid = table_name::regclass), false)
 from tables
 union all
 select 'client role not privileged ' || role_name,
  not r.rolsuper and not r.rolbypassrls
 from roles join pg_roles r on r.rolname = role_name
 union all
 select 'signup search_path hardened', exists (
  select 1 from pg_proc p cross join lateral pg_options_to_table(p.proconfig) o
  where p.oid = 'public.handle_new_user()'::regprocedure
    and o.option_name = 'search_path' and o.option_value in ('', '""'))
 union all
 select 'event function search_path unchanged', exists (
  select 1 from pg_proc p cross join lateral pg_options_to_table(p.proconfig) o
  where p.oid = 'public.rls_auto_enable()'::regprocedure
    and o.option_name = 'search_path' and o.option_value = 'pg_catalog')
 union all
 select 'signup trigger binding unchanged', exists (
  select 1 from pg_trigger where tgrelid = 'auth.users'::regclass
   and tgname = 'on_auth_user_created' and not tgisinternal and tgtype = 5
   and tgenabled in ('O', 'A') and tgqual is null
   and tgfoid = 'public.handle_new_user()'::regprocedure)
 union all
 select 'touch trigger ' || t.table_name, exists (
  select 1 from pg_trigger tr
  where tr.tgrelid = t.table_name::regclass and tr.tgtype = 19
   and tr.tgenabled in ('O', 'A') and not tr.tgisinternal
   and tr.tgfoid = to_regprocedure(case when t.table_name = 'public.profiles'
    then 'public.guitar_learning_profile_alignment_touch_v1()'
    else 'public.guitar_learning_reminders_alignment_touch_v1()' end))
 from tables t
 union all
 select 'restrictive owner guard ' || t.table_name, exists (
  select 1 from pg_policy p where p.polrelid = t.table_name::regclass
   and p.polname = case when t.table_name = 'public.profiles'
     then 'guitar_learning_profiles_owner_guard_v1' else 'guitar_learning_reminders_owner_guard_v1' end
   and not p.polpermissive and p.polcmd = '*'
   and p.polroles = array['authenticated'::regrole::oid])
 from tables t
 union all
 select 'profiles primary key unchanged', exists (
  select 1 from pg_constraint where conrelid = 'public.profiles'::regclass
   and contype = 'p' and pg_get_constraintdef(oid) = 'PRIMARY KEY (id)')
 union all
 select 'reminders primary key unchanged', exists (
  select 1 from pg_constraint where conrelid = 'public.reminders'::regclass
   and contype = 'p' and pg_get_constraintdef(oid) = 'PRIMARY KEY (user_id)')
 union all
 select 'profiles FK CASCADE unchanged', exists (
  select 1 from pg_constraint where conrelid = 'public.profiles'::regclass
   and contype = 'f' and convalidated and confrelid = 'auth.users'::regclass and confdeltype = 'c'
   and pg_get_constraintdef(oid) like 'FOREIGN KEY (id) REFERENCES auth.users(id)%')
 union all
 select 'reminders FK CASCADE unchanged', exists (
  select 1 from pg_constraint where conrelid = 'public.reminders'::regclass
   and contype = 'f' and convalidated and confrelid = 'public.profiles'::regclass and confdeltype = 'c'
   and (pg_get_constraintdef(oid) like 'FOREIGN KEY (user_id) REFERENCES profiles(id)%'
     or pg_get_constraintdef(oid) like 'FOREIGN KEY (user_id) REFERENCES public.profiles(id)%'))
 union all
 select 'reminders updated_at default unchanged', exists (
  select 1 from pg_attribute a join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
  where a.attrelid = 'public.reminders'::regclass and a.attname = 'updated_at'
   and not a.attisdropped and a.atttypid = 'timestamptz'::regtype
   and pg_get_expr(d.adbin, d.adrelid) = 'now()')
 union all
 select 'profile updated_at type/default', exists (
  select 1 from pg_attribute a join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
  where a.attrelid = 'public.profiles'::regclass and a.attname = 'updated_at'
   and not a.attisdropped and a.atttypid = 'timestamptz'::regtype
   and pg_get_expr(d.adbin, d.adrelid) = 'now()')
)
select jsonb_pretty(jsonb_build_object(
 'all_metadata_checks_passed', bool_and(coalesce(passed, false)),
 'check_count', count(*),
 'checks', jsonb_agg(jsonb_build_object('check', check_name, 'passed', coalesce(passed, false)) order by check_name),
 'actual_two_user_jwt_rls', 'NOT TESTED by this SQL'
)) as verification_report from checks;
commit;

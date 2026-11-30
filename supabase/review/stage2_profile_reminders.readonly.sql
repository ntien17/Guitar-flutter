-- Optional fresh metadata check for Stage 2. No application data/functions called.
BEGIN READ ONLY;
SELECT jsonb_build_object(
  'identity', jsonb_build_object('database', current_database(), 'operator', current_user,
    'version', current_setting('server_version'), 'encoding', current_setting('server_encoding')),
  'columns', (SELECT jsonb_agg(jsonb_build_object('table', a.attrelid::regclass::text,
    'column', a.attname, 'type', format_type(a.atttypid, a.atttypmod), 'not_null', a.attnotnull,
    'default', pg_get_expr(d.adbin, d.adrelid), 'raw_column_acl', a.attacl) ORDER BY a.attrelid, a.attnum)
    FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
    WHERE a.attrelid IN ('public.profiles'::regclass, 'public.reminders'::regclass) AND a.attnum > 0 AND NOT a.attisdropped),
  'tables', (SELECT jsonb_agg(jsonb_build_object('table', c.oid::regclass::text,
    'owner', pg_get_userbyid(c.relowner), 'rls', c.relrowsecurity, 'force_rls', c.relforcerowsecurity, 'raw_table_acl', c.relacl))
    FROM pg_class c WHERE c.oid IN ('public.profiles'::regclass, 'public.reminders'::regclass)),
  'policies', (SELECT jsonb_agg(to_jsonb(p)) FROM pg_policies p WHERE schemaname = 'public' AND tablename IN ('profiles', 'reminders')),
  'constraints', (SELECT jsonb_agg(jsonb_build_object('table', c.conrelid::regclass::text,
    'name', c.conname, 'validated', c.convalidated, 'definition', pg_get_constraintdef(c.oid)))
    FROM pg_constraint c WHERE c.conrelid IN ('public.profiles'::regclass, 'public.reminders'::regclass)),
  'triggers', (SELECT jsonb_agg(jsonb_build_object('table', t.tgrelid::regclass::text,
    'name', t.tgname, 'enabled', t.tgenabled, 'definition', pg_get_triggerdef(t.oid)))
    FROM pg_trigger t WHERE NOT t.tgisinternal AND (t.tgrelid IN ('public.profiles'::regclass, 'public.reminders'::regclass)
      OR (t.tgrelid = 'auth.users'::regclass AND t.tgname = 'on_auth_user_created'))),
  'client_roles', (SELECT jsonb_agg(jsonb_build_object('name', r.rolname, 'superuser', r.rolsuper,
    'bypass_rls', r.rolbypassrls, 'create_role', r.rolcreaterole, 'inherit', r.rolinherit)) FROM pg_roles r WHERE r.rolname IN ('anon', 'authenticated')),
  'outgoing_memberships', (SELECT jsonb_agg(to_jsonb(m)) FROM pg_auth_members m
    WHERE m.member IN (SELECT oid FROM pg_roles WHERE rolname IN ('anon', 'authenticated')))
) AS stage2_audit;
ROLLBACK;

-- Metadata-only verification before/after approved Stage 3 changes.
-- Does NOT prove real JWT/RLS safety and does NOT approve a migration.
-- No application rows, user identities or Storage object paths are selected.
BEGIN READ ONLY;
SET LOCAL statement_timeout = '30s';
WITH expected(name) AS (VALUES ('public.user_access'), ('public.media_assets'), ('public.lessons')),
relations AS (
  SELECT c.* FROM expected e JOIN pg_catalog.pg_class c ON c.oid = to_regclass(e.name)
),
clients AS (SELECT oid, rolname FROM pg_catalog.pg_roles WHERE rolname IN ('anon', 'authenticated', 'service_role')),
acl_runtime(name, ok) AS (
  SELECT 'roles_and_client_memberships',
    (SELECT count(*) FROM pg_catalog.pg_roles WHERE rolname IN ('anon','authenticated','service_role'))=3
    AND NOT EXISTS(SELECT FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.member WHERE r.rolname IN ('anon','authenticated'))
    AND NOT EXISTS(SELECT FROM pg_catalog.pg_roles WHERE rolname IN ('anon','authenticated')
      AND (rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication))
  UNION ALL SELECT 'authenticated_schema_and_uid',
    has_schema_privilege('authenticated','public','USAGE') AND has_schema_privilege('authenticated','auth','USAGE')
    AND has_function_privilege('authenticated',to_regprocedure('auth.uid()'),'EXECUTE')
  UNION ALL SELECT 'service_schema_and_defaults',
    has_schema_privilege('service_role','public','USAGE')
    AND has_function_privilege('service_role','pg_catalog.gen_random_uuid()','EXECUTE')
    AND has_function_privilege('service_role','pg_catalog.now()','EXECUTE')
    AND EXISTS(SELECT FROM pg_catalog.pg_roles WHERE rolname='service_role' AND rolbypassrls)
),
acl_objects(object_name, all_columns, client_read, server_insert, server_update) AS (
  VALUES
    ('public.lessons',
      ARRAY['id','title','topic','level','duration_minutes','order_index','thumbnail_url','video_url','content_markdown','is_locked_by_default','created_at','description','status','cover_media_id'],
      ARRAY['id','title','topic','level','duration_minutes','order_index','thumbnail_url','video_url','content_markdown','is_locked_by_default','created_at','description','status','cover_media_id'],
      ARRAY['title','topic','level','duration_minutes','order_index','content_markdown','description','status','cover_media_id'],
      ARRAY['title','topic','level','duration_minutes','order_index','content_markdown','description','status','cover_media_id']),
    ('public.user_access', ARRAY['user_id','role','status'], ARRAY['user_id','role','status'], ARRAY[]::text[], ARRAY['status']),
    ('public.media_assets',
      ARRAY['id','bucket_id','object_path','file_name','mime_type','size_bytes','created_by','created_at'],
      ARRAY['id','bucket_id','object_path','file_name','mime_type','size_bytes','created_at'],
      ARRAY['id','bucket_id','object_path','file_name','mime_type','size_bytes','created_by'], ARRAY[]::text[])
),
acl_roles AS (
  SELECT wanted.role_name, r.oid AS role_oid FROM (VALUES ('anon'),('authenticated'),('service_role')) wanted(role_name)
  LEFT JOIN pg_catalog.pg_roles r ON r.rolname=wanted.role_name
),
acl_checks AS (
  SELECT '(schema)'::text AS role_name, o.object_name, NULL::text AS column_name, 'COLUMNS'::text AS privilege,
    true AS expected,
    ARRAY(SELECT a.attname::text FROM pg_catalog.pg_attribute a WHERE a.attrelid=to_regclass(o.object_name)
      AND a.attnum>0 AND NOT a.attisdropped ORDER BY a.attnum)=o.all_columns AS actual,
    false AS grantable
  FROM acl_objects o
  UNION ALL
  SELECT r.role_name, o.object_name, NULL::text, p.privilege,
    (r.role_name='service_role' AND o.object_name='public.media_assets' AND p.privilege='DELETE'),
    has_table_privilege(r.role_oid,to_regclass(o.object_name),p.privilege),
    has_table_privilege(r.role_oid,to_regclass(o.object_name),p.privilege||' WITH GRANT OPTION')
  FROM acl_objects o CROSS JOIN acl_roles r
  CROSS JOIN (VALUES ('SELECT'),('INSERT'),('UPDATE'),('DELETE'),('TRUNCATE'),('REFERENCES'),('TRIGGER'),('MAINTAIN')) p(privilege)
  UNION ALL
  SELECT r.role_name, o.object_name, wanted.column_name, p.privilege,
    CASE p.privilege
      WHEN 'SELECT' THEN (r.role_name='authenticated' AND wanted.column_name=ANY(o.client_read))
        OR (r.role_name='service_role' AND wanted.column_name=ANY(o.client_read))
      WHEN 'INSERT' THEN r.role_name='service_role' AND wanted.column_name=ANY(o.server_insert)
      WHEN 'UPDATE' THEN r.role_name='service_role' AND wanted.column_name=ANY(o.server_update)
      ELSE false END,
    CASE WHEN a.attnum IS NOT NULL THEN has_column_privilege(r.role_oid,to_regclass(o.object_name),a.attnum,p.privilege) END,
    CASE WHEN a.attnum IS NOT NULL THEN has_column_privilege(r.role_oid,to_regclass(o.object_name),a.attnum,p.privilege||' WITH GRANT OPTION') END
  FROM acl_objects o CROSS JOIN acl_roles r CROSS JOIN LATERAL unnest(o.all_columns) wanted(column_name)
  CROSS JOIN (VALUES ('SELECT'),('INSERT'),('UPDATE'),('REFERENCES')) p(privilege)
  LEFT JOIN pg_catalog.pg_attribute a ON a.attrelid=to_regclass(o.object_name) AND a.attname=wanted.column_name
    AND a.attnum>0 AND NOT a.attisdropped
),
checks(name,ok,reason) AS (
  SELECT 'runtime_roles_schemas_functions',COALESCE((SELECT bool_and(COALESCE(ok,false)) FROM acl_runtime),false),
    'Roles/membership, authenticated schema/auth.uid and service schema/default-function capabilities must remain available.'
  UNION ALL SELECT 'exact_effective_acl',NOT EXISTS(SELECT FROM acl_checks WHERE expected IS DISTINCT FROM actual OR grantable IS DISTINCT FROM false),
    'Exact table/column matrix, including missing rights, inherited grants and grant options. See acl_contract_violations.'
  UNION ALL SELECT 'tables_rls',count(*)=3 AND bool_and(c.relrowsecurity AND NOT c.relforcerowsecurity AND c.relkind='r' AND c.relowner='postgres'::regrole),
    'All three Core tables must exist, be postgres-owned and have RLS enabled, non-FORCE.' FROM relations c
  UNION ALL SELECT 'no_client_writes',
    NOT EXISTS(SELECT FROM relations c CROSS JOIN clients r WHERE r.rolname IN ('anon','authenticated')
      AND (has_table_privilege(r.oid,c.oid,'INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN')
      OR has_any_column_privilege(r.oid,c.oid,'INSERT,UPDATE,REFERENCES')))
      AND (SELECT count(*) FROM relations)=3,
    'Even Admin JWT is authenticated: no direct Core table/column mutations.'
  UNION ALL SELECT 'service_status_only',
    has_column_privilege('service_role',to_regclass('public.user_access'),'status','UPDATE')
    AND NOT has_table_privilege('service_role',to_regclass('public.user_access'),'INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN')
    AND NOT has_column_privilege('service_role',to_regclass('public.user_access'),'role','INSERT,UPDATE,REFERENCES')
    AND NOT has_column_privilege('service_role',to_regclass('public.user_access'),'user_id','INSERT,UPDATE,REFERENCES')
    AND NOT has_column_privilege('service_role',to_regclass('public.user_access'),'status','INSERT,REFERENCES'),
    'Service role needs UPDATE(status), never UPDATE(role/user_id) or table UPDATE. Backend separately authorizes the acting Admin.'
  UNION ALL SELECT 'service_archive_only',
    CASE WHEN EXISTS(SELECT FROM pg_catalog.pg_attribute WHERE attrelid=to_regclass('public.lessons') AND attname='status' AND NOT attisdropped)
    THEN NOT has_table_privilege('service_role',to_regclass('public.lessons'),'DELETE,TRUNCATE')
      AND has_column_privilege('service_role',to_regclass('public.lessons'),'status','UPDATE') ELSE false END,
    'Lesson removal archives via status; preserve progress FK ON DELETE CASCADE by withholding DELETE.'
  UNION ALL SELECT 'single_read_policy_per_table',
    (SELECT count(*) FROM pg_catalog.pg_policy WHERE polrelid IN (SELECT oid FROM relations))=3
    AND NOT EXISTS(SELECT FROM relations c WHERE
      (SELECT count(*) FROM pg_catalog.pg_policy p WHERE p.polrelid=c.oid AND p.polcmd='r'
        AND p.polpermissive AND p.polroles=ARRAY['authenticated'::regrole::oid])<>1)
    AND (SELECT count(*) FROM relations)=3,
    'Shape only: one authenticated SELECT policy per Core table. Review USING expressions below and test real JWT; shape alone is not semantic proof.'
  UNION ALL SELECT 'new_foreign_keys',
    EXISTS(SELECT FROM pg_catalog.pg_constraint WHERE conrelid=to_regclass('public.user_access')
      AND confrelid=to_regclass('auth.users') AND contype='f' AND convalidated AND confdeltype='c')
    AND EXISTS(SELECT FROM pg_catalog.pg_constraint WHERE conrelid=to_regclass('public.media_assets')
      AND confrelid=to_regclass('auth.users') AND contype='f' AND convalidated AND confdeltype='n')
    AND EXISTS(SELECT FROM pg_catalog.pg_constraint WHERE conrelid=to_regclass('public.lessons')
      AND confrelid=to_regclass('public.media_assets') AND contype='f' AND convalidated AND confdeltype='r'),
    'New FKs: access owner CASCADE, media creator SET NULL, lesson image RESTRICT. Existing constraints listed for before/after comparison.'
  UNION ALL SELECT 'signup_helper',
    EXISTS(SELECT FROM pg_catalog.pg_proc WHERE oid=to_regprocedure('public.stage3_create_user_access()')
      AND proowner='postgres'::regrole AND prosecdef AND prorettype='trigger'::regtype
      AND proconfig=ARRAY['search_path=pg_catalog'])
    AND NOT EXISTS(SELECT FROM clients r WHERE has_function_privilege(r.oid,to_regprocedure('public.stage3_create_user_access()'),'EXECUTE'))
    AND EXISTS(SELECT FROM pg_catalog.pg_trigger WHERE tgrelid=to_regclass('auth.users')
      AND tgname='stage3_on_auth_user_created_access' AND tgfoid=to_regprocedure('public.stage3_create_user_access()')
      AND tgtype=5 AND tgenabled='O' AND tgqual IS NULL),
    'Definer helper owned by postgres with pg_catalog path, no client/service EXECUTE; inspect source and perform real signup.'
)
SELECT jsonb_build_object(
  'identity', jsonb_build_object('database', current_database(), 'operator', current_user,
    'version', current_setting('server_version'), 'read_only', current_setting('transaction_read_only')),
  'core_contract_checks',(SELECT jsonb_agg(jsonb_build_object('check',name,
    'status',CASE WHEN COALESCE(ok,false) THEN 'PASS' ELSE 'FAIL' END,'reason',reason) ORDER BY name) FROM checks),
  'acl_contract_violations',(SELECT COALESCE(jsonb_agg(to_jsonb(c) ORDER BY role_name,object_name,column_name,privilege),'[]'::jsonb)
    FROM acl_checks c WHERE expected IS DISTINCT FROM actual OR grantable IS DISTINCT FROM false),
  'presence', (SELECT jsonb_agg(jsonb_build_object('name', name, 'present', to_regclass(name) IS NOT NULL)) FROM expected),
  'tables', (SELECT jsonb_agg(jsonb_build_object('name', c.oid::regclass::text,
    'owner', pg_get_userbyid(c.relowner), 'rls', c.relrowsecurity, 'force_rls', c.relforcerowsecurity,
    'raw_acl', c.relacl)) FROM relations c),
  'columns', (SELECT jsonb_agg(jsonb_build_object('table', a.attrelid::regclass::text, 'column', a.attname,
    'type', format_type(a.atttypid, a.atttypmod), 'not_null', a.attnotnull,
    'default', pg_get_expr(d.adbin, d.adrelid), 'raw_acl', a.attacl) ORDER BY a.attrelid, a.attnum)
    FROM pg_catalog.pg_attribute a JOIN relations c ON c.oid = a.attrelid
    LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
    WHERE a.attnum > 0 AND NOT a.attisdropped),
  'policies', (SELECT jsonb_agg(jsonb_build_object('table', p.polrelid::regclass::text, 'name', p.polname,
    'roles', p.polroles, 'command', p.polcmd, 'using', pg_get_expr(p.polqual, p.polrelid),
    'with_check', pg_get_expr(p.polwithcheck, p.polrelid))) FROM pg_catalog.pg_policy p
    WHERE p.polrelid IN (SELECT oid FROM relations) OR p.polrelid = to_regclass('storage.objects')),
  'constraints', (SELECT jsonb_agg(jsonb_build_object('table', k.conrelid::regclass::text,
    'name', k.conname, 'validated', k.convalidated, 'definition', pg_get_constraintdef(k.oid)))
    FROM pg_catalog.pg_constraint k WHERE k.conrelid IN (SELECT oid FROM relations)
      OR k.confrelid = to_regclass('public.lessons') OR k.confrelid = to_regclass('public.media_assets')),
  'effective_table_privileges', (SELECT jsonb_agg(jsonb_build_object('table', c.oid::regclass::text,
    'role', r.rolname, 'select', has_table_privilege(r.oid, c.oid, 'SELECT'),
    'insert', has_table_privilege(r.oid, c.oid, 'INSERT'), 'update', has_table_privilege(r.oid, c.oid, 'UPDATE'),
    'delete', has_table_privilege(r.oid, c.oid, 'DELETE'), 'truncate', has_table_privilege(r.oid, c.oid, 'TRUNCATE')))
    FROM relations c CROSS JOIN clients r),
  -- Column grants can make INSERT/UPDATE work even when table-level checks are false.
  'effective_column_privileges', (SELECT jsonb_agg(jsonb_build_object('table', c.oid::regclass::text,
    'column', a.attname, 'role', r.rolname, 'select', has_column_privilege(r.oid, c.oid, a.attnum, 'SELECT'),
    'insert', has_column_privilege(r.oid, c.oid, a.attnum, 'INSERT'),
    'update', has_column_privilege(r.oid, c.oid, a.attnum, 'UPDATE'),
    'references', has_column_privilege(r.oid, c.oid, a.attnum, 'REFERENCES')))
    FROM relations c JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
    CROSS JOIN clients r),
  'signup_bindings', (SELECT jsonb_agg(jsonb_build_object('name', t.tgname, 'enabled', t.tgenabled,
    'definition', pg_get_triggerdef(t.oid))) FROM pg_catalog.pg_trigger t
    WHERE t.tgrelid = to_regclass('auth.users') AND t.tgname IN ('on_auth_user_created', 'stage3_on_auth_user_created_access')),
  'new_access_function', (SELECT jsonb_build_object('owner', pg_get_userbyid(p.proowner),
    'security_definer', p.prosecdef, 'settings', p.proconfig, 'acl', p.proacl,
    'definition', pg_get_functiondef(p.oid)) FROM pg_catalog.pg_proc p
    WHERE p.oid = to_regprocedure('public.stage3_create_user_access()')),
  'lesson_bucket', COALESCE((SELECT jsonb_agg(jsonb_build_object('id', b.id, 'public', b.public,
    'type', b.type, 'file_size_limit', b.file_size_limit, 'allowed_mime_types', b.allowed_mime_types,
    'versioning_status', b.versioning_status)) FROM storage.buckets b WHERE b.id = 'lesson-images'), '[]'::jsonb),
  'result', 'Metadata only. Review column grants with table grants. Actual Admin/User/blocked/anon JWT tests are still required.'
) AS stage3_verification_metadata;
ROLLBACK;

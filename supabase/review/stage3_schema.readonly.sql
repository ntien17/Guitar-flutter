-- Stage 3 discovery only. Run manually on Development; never a migration.
-- Reads catalog metadata, not application rows, auth.users rows or storage.objects rows.
-- Names below are discovery candidates, NOT assertions that tables exist.
-- No platform event-trigger audit, DDL, DML, temporary objects or application RPC calls.
BEGIN READ ONLY;
SET LOCAL statement_timeout = '30s';

WITH RECURSIVE
app_relations AS (
  SELECT c.oid, n.nspname, c.relname, c.relkind, c.relowner,
         c.relrowsecurity, c.relforcerowsecurity, c.relacl, c.reloptions
  FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname IN ('public', 'private', 'app')
    AND c.relkind IN ('r', 'p', 'v', 'm', 'f')
),
candidate_relations AS (
  SELECT c.oid FROM app_relations c
  WHERE c.relname ~* '(lesson|exercise|media|access|role|permission)'
     OR EXISTS (SELECT FROM pg_catalog.pg_attribute a
       WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
         AND a.attname IN ('role', 'roles', 'is_admin', 'status', 'lesson_id', 'exercise_id'))
  UNION
  SELECT c.oid FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'storage' AND c.relname IN ('buckets', 'objects')
),
-- Include dependent application views so a direct draft-reading view is visible.
-- This is a discovery inventory, not a proof that every indirect/RPC path is safe.
routes(oid) AS (
  SELECT oid FROM candidate_relations
  UNION
  SELECT v.oid FROM routes parent
  JOIN pg_catalog.pg_depend d ON d.refclassid = 'pg_catalog.pg_class'::regclass AND d.refobjid = parent.oid
  JOIN pg_catalog.pg_rewrite w ON d.classid = 'pg_catalog.pg_rewrite'::regclass AND w.oid = d.objid
  JOIN app_relations v ON v.oid = w.ev_class AND v.relkind IN ('v', 'm')
),
relations AS (
  SELECT c.*, n.nspname FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  JOIN routes r ON r.oid = c.oid
),
linked_functions AS (
  SELECT t.tgfoid AS oid FROM pg_catalog.pg_trigger t JOIN routes r ON r.oid = t.tgrelid WHERE NOT t.tgisinternal
  UNION
  SELECT d.refobjid FROM pg_catalog.pg_policy p JOIN routes r ON r.oid = p.polrelid
  JOIN pg_catalog.pg_depend d ON d.classid = 'pg_catalog.pg_policy'::regclass AND d.objid = p.oid
    AND d.refclassid = 'pg_catalog.pg_proc'::regclass
),
client_roles AS (SELECT * FROM pg_catalog.pg_roles WHERE rolname IN ('anon', 'authenticated', 'service_role'))
SELECT jsonb_build_object(
  'scope', 'Stage 3 metadata only; no schema or role authorization is granted by this report.',
  'identity', jsonb_build_object('database', current_database(), 'current_user', current_user,
    'session_user', session_user, 'server_version', current_setting('server_version'),
    'server_version_num', current_setting('server_version_num'),
    'server_encoding', current_setting('server_encoding'), 'client_encoding', current_setting('client_encoding'),
    'read_only', current_setting('transaction_read_only')),
  'exact_name_candidates', (SELECT jsonb_agg(jsonb_build_object('name', name,
    'oid', to_regclass(name), 'found', to_regclass(name) IS NOT NULL))
    FROM (VALUES ('public.lessons'), ('public.exercises'), ('public.user_access'),
      ('public.media_assets'), ('public.lesson_media'), ('public.user_lesson_progress'),
      ('storage.buckets'), ('storage.objects')) candidates(name)),
  'app_relation_names', COALESCE((SELECT jsonb_agg(jsonb_build_object('schema', nspname, 'name', relname,
    'kind', relkind) ORDER BY nspname, relname) FROM app_relations), '[]'::jsonb),
  'inspected_relations', COALESCE((SELECT jsonb_agg(jsonb_build_object('identity', c.oid::regclass::text,
    'kind', c.relkind, 'owner', pg_get_userbyid(c.relowner), 'rls_enabled', c.relrowsecurity,
    'rls_forced', c.relforcerowsecurity, 'raw_table_acl', c.relacl, 'options', c.reloptions)
    ORDER BY c.nspname, c.relname) FROM relations c), '[]'::jsonb),
  'columns', COALESCE((SELECT jsonb_agg(jsonb_build_object('relation', c.oid::regclass::text,
    'name', a.attname, 'type', format_type(a.atttypid, a.atttypmod), 'not_null', a.attnotnull,
    'default', pg_get_expr(d.adbin, d.adrelid), 'identity', a.attidentity,
    'generated', a.attgenerated, 'raw_column_acl', a.attacl) ORDER BY c.oid, a.attnum)
    FROM relations c JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
    LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid = c.oid AND d.adnum = a.attnum), '[]'::jsonb),
  'enum_values', COALESCE((SELECT jsonb_agg(jsonb_build_object('type', e.enumtypid::regtype::text,
    'value', e.enumlabel, 'order', e.enumsortorder) ORDER BY e.enumtypid, e.enumsortorder)
    FROM pg_catalog.pg_enum e WHERE e.enumtypid IN (SELECT a.atttypid FROM pg_catalog.pg_attribute a
      JOIN routes r ON r.oid = a.attrelid WHERE a.attnum > 0 AND NOT a.attisdropped)), '[]'::jsonb),
  'schema_privileges', COALESCE((SELECT jsonb_agg(jsonb_build_object('schema', n.nspname,
    'owner', pg_get_userbyid(n.nspowner), 'raw_acl', n.nspacl, 'role', r.rolname,
    'usage', has_schema_privilege(r.oid, n.oid, 'USAGE'), 'create', has_schema_privilege(r.oid, n.oid, 'CREATE')))
    FROM pg_catalog.pg_namespace n CROSS JOIN client_roles r
    WHERE n.nspname IN ('public', 'private', 'app', 'storage')), '[]'::jsonb),
  'constraints_including_inbound', COALESCE((SELECT jsonb_agg(jsonb_build_object('name', k.conname,
    'source', k.conrelid::regclass::text, 'target', CASE WHEN k.confrelid <> 0 THEN k.confrelid::regclass::text END,
    'type', k.contype, 'validated', k.convalidated, 'definition', pg_get_constraintdef(k.oid))
    ORDER BY k.conrelid, k.conname) FROM pg_catalog.pg_constraint k
    WHERE k.conrelid IN (SELECT oid FROM routes) OR k.confrelid IN (SELECT oid FROM routes)), '[]'::jsonb),
  'indexes', COALESCE((SELECT jsonb_agg(jsonb_build_object('relation', i.indrelid::regclass::text,
    'valid', i.indisvalid, 'definition', pg_get_indexdef(i.indexrelid)))
    FROM pg_catalog.pg_index i WHERE i.indrelid IN (SELECT oid FROM routes)), '[]'::jsonb),
  'policies', COALESCE((SELECT jsonb_agg(jsonb_build_object('relation', p.polrelid::regclass::text,
    'name', p.polname, 'command', p.polcmd, 'permissive', p.polpermissive,
    'roles', (SELECT jsonb_agg(CASE WHEN role_oid = 0 THEN 'PUBLIC' ELSE pg_get_userbyid(role_oid) END)
      FROM unnest(p.polroles) AS x(role_oid)),
    'using', pg_get_expr(p.polqual, p.polrelid), 'with_check', pg_get_expr(p.polwithcheck, p.polrelid)))
    FROM pg_catalog.pg_policy p WHERE p.polrelid IN (SELECT oid FROM routes)), '[]'::jsonb),
  'raw_table_grants', COALESCE((SELECT jsonb_agg(jsonb_build_object('relation', c.oid::regclass::text,
    'grantee', CASE WHEN acl.grantee = 0 THEN 'PUBLIC' ELSE pg_get_userbyid(acl.grantee) END,
    'grantor', pg_get_userbyid(acl.grantor), 'privilege', acl.privilege_type, 'grantable', acl.is_grantable))
    FROM relations c CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl, acldefault('r', c.relowner))) acl), '[]'::jsonb),
  'effective_table_access', COALESCE((SELECT jsonb_agg(jsonb_build_object('relation', c.oid::regclass::text,
    'role', r.rolname, 'schema_usage', has_schema_privilege(r.oid, c.relnamespace, 'USAGE'),
    'select', has_table_privilege(r.oid, c.oid, 'SELECT'), 'insert', has_table_privilege(r.oid, c.oid, 'INSERT'),
    'update', has_table_privilege(r.oid, c.oid, 'UPDATE'), 'delete', has_table_privilege(r.oid, c.oid, 'DELETE'),
    'truncate', has_table_privilege(r.oid, c.oid, 'TRUNCATE')))
    FROM relations c CROSS JOIN client_roles r), '[]'::jsonb),
  'client_role_attributes', COALESCE((SELECT jsonb_agg(jsonb_build_object('name', rolname,
    'superuser', rolsuper, 'bypass_rls', rolbypassrls, 'inherit', rolinherit, 'create_role', rolcreaterole))
    FROM client_roles), '[]'::jsonb),
  'client_outgoing_memberships', COALESCE((SELECT jsonb_agg(jsonb_build_object('member', pg_get_userbyid(m.member),
    'role', pg_get_userbyid(m.roleid), 'inherit', m.inherit_option, 'set', m.set_option))
    FROM pg_catalog.pg_auth_members m WHERE m.member IN (SELECT oid FROM client_roles)), '[]'::jsonb),
  'application_triggers', COALESCE((SELECT jsonb_agg(jsonb_build_object('relation', t.tgrelid::regclass::text,
    'name', t.tgname, 'enabled', t.tgenabled, 'function', t.tgfoid::regprocedure::text,
    'definition', pg_get_triggerdef(t.oid))) FROM pg_catalog.pg_trigger t
    WHERE NOT t.tgisinternal AND t.tgrelid IN (SELECT oid FROM routes)), '[]'::jsonb),
  'policy_and_trigger_functions', COALESCE((SELECT jsonb_agg(jsonb_build_object('identity', p.oid::regprocedure::text,
    'owner', pg_get_userbyid(p.proowner), 'security_definer', p.prosecdef, 'settings', p.proconfig,
    'acl', p.proacl, 'definition', pg_get_functiondef(p.oid)))
    FROM pg_catalog.pg_proc p JOIN linked_functions f ON f.oid = p.oid WHERE p.prokind = 'f'), '[]'::jsonb),
  'dependent_app_views', COALESCE((SELECT jsonb_agg(jsonb_build_object('identity', c.oid::regclass::text,
    'owner', pg_get_userbyid(c.relowner), 'options', c.reloptions, 'definition', pg_get_viewdef(c.oid, true)))
    FROM relations c WHERE c.relkind IN ('v', 'm')), '[]'::jsonb),
  'next_step', 'Send metadata for review. Missing exact names do not prove that equivalent tables are absent. If storage.buckets exists, run stage3_storage_buckets.readonly.sql separately. No migration approved.'
) AS stage3_schema_metadata;
ROLLBACK;

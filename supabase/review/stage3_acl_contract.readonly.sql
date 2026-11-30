-- READ ONLY: exact Stage 3 Core effective ACL contract (not JWT/RLS proof).
-- Missing/extra rights, table-wide grants, grant options and inherited rights
-- are compared with the same explicit matrix embedded in Core assertions.
-- No grant is performed, no approval is inferred. Run after approved Core;
-- before Core, missing objects/columns intentionally report FAIL.
BEGIN READ ONLY;
SET LOCAL statement_timeout='30s';
WITH acl_runtime(name, ok) AS (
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
)
SELECT jsonb_build_object(
  'scope','Effective Core ACL only; all grant options must be false. This does not test JWT or row visibility.',
  'status',CASE WHEN bool_and(expected IS NOT DISTINCT FROM actual AND grantable IS NOT DISTINCT FROM false)
    AND COALESCE((SELECT bool_and(COALESCE(ok,false)) FROM acl_runtime),false) THEN 'PASS' ELSE 'FAIL' END,
  'checks',count(*),
  'runtime_checks',(SELECT jsonb_agg(jsonb_build_object('check',name,'status',CASE WHEN COALESCE(ok,false) THEN 'PASS' ELSE 'FAIL' END) ORDER BY name) FROM acl_runtime),
  'violations',COALESCE(jsonb_agg(to_jsonb(c) ORDER BY role_name,object_name,column_name,privilege)
    FILTER (WHERE expected IS DISTINCT FROM actual OR grantable IS DISTINCT FROM false),'[]'::jsonb),
  'client_memberships',COALESCE((SELECT jsonb_agg(jsonb_build_object('member',pg_get_userbyid(m.member),
    'role',pg_get_userbyid(m.roleid),'inherit',m.inherit_option,'set',m.set_option))
    FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.member
    WHERE r.rolname IN ('anon','authenticated')),'[]'::jsonb)
) AS stage3_acl_contract FROM acl_checks c;
ROLLBACK;

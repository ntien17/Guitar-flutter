-- Development: tegpwgotenoqisbwigqv. Metadata only; no writes/application functions.
BEGIN READ ONLY;

SELECT jsonb_build_object(
  'database', current_database(),
  'operator', current_user,
  'read_only', current_setting('transaction_read_only'),
  'storage_objects_rls', (
    SELECT relrowsecurity FROM pg_catalog.pg_class
    WHERE oid = 'storage.objects'::regclass
  ),
  'authenticated_privileges', jsonb_build_object(
    'storage_schema_usage', has_schema_privilege('authenticated', 'storage', 'USAGE'),
    'storage_objects_select', has_table_privilege('authenticated', 'storage.objects', 'SELECT'),
    'media_assets_select', has_table_privilege('authenticated', 'public.media_assets', 'SELECT')
  ),
  'policies', (
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'schema', schemaname, 'table', tablename, 'name', policyname,
      'roles', roles, 'command', cmd, 'permissive', permissive,
      'using', qual, 'with_check', with_check
    ) ORDER BY schemaname, tablename, policyname), '[]'::jsonb)
    FROM pg_catalog.pg_policies
    WHERE (schemaname = 'storage' AND tablename = 'objects')
       OR (schemaname = 'public' AND tablename = 'media_assets')
  )
) AS media_preview_diagnostic;

ROLLBACK;

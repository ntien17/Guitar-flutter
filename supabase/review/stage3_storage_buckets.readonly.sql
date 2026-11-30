-- Run only if stage3_schema.readonly.sql reports storage.buckets exists.
-- Bucket configuration only: no files, object paths, user rows, keys or JWTs.
-- Inspect JSON field presence so a schema-version difference is not silently
-- treated as proof that limits/visibility are configured correctly.
BEGIN READ ONLY;
SET LOCAL statement_timeout = '15s';
SELECT jsonb_build_object(
  'database', current_database(), 'operator', current_user,
  'read_only', current_setting('transaction_read_only'),
  'buckets', COALESCE(jsonb_agg(jsonb_build_object(
    'id', row_data->'id', 'name', row_data->'name', 'public', row_data->'public',
    'file_size_limit', row_data->'file_size_limit', 'allowed_mime_types', row_data->'allowed_mime_types',
    'present_fields', jsonb_build_object('public', row_data ? 'public',
      'file_size_limit', row_data ? 'file_size_limit', 'allowed_mime_types', row_data ? 'allowed_mime_types')
  ) ORDER BY row_data->>'id'), '[]'::jsonb)
) AS stage3_bucket_metadata
FROM (SELECT to_jsonb(b) AS row_data FROM storage.buckets b) bucket_config;
ROLLBACK;

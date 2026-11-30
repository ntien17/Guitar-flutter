-- REVIEW ONLY. Not approved for Supabase execution.
-- Fix: one missing SELECT policy for private lesson-images; no GRANT/REVOKE,
-- data changes, bucket changes, write policies, or existing policy edits.
-- media_assets RLS remains responsible for active Admin OR published cover access.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $review$
DECLARE
  review_approved boolean := false;
BEGIN
  IF review_approved IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Private media read policy is awaiting explicit approval.';
  END IF;
  -- Confirm Dashboard project ref tegpwgotenoqisbwigqv manually as well.
  IF current_database() <> 'postgres' OR current_user <> 'postgres'
     OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system()) <> '7692130048193495360'
     OR current_setting('server_encoding') <> 'UTF8'
     OR current_setting('client_encoding') <> 'UTF8'
     OR current_setting('session_replication_role') <> 'origin' THEN
    RAISE EXCEPTION 'Unexpected Development identity or session.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM storage.buckets
      WHERE id = 'lesson-images' AND public IS FALSE AND file_size_limit = 10485760
        AND cardinality(allowed_mime_types) = 3
        AND allowed_mime_types @> ARRAY['image/jpeg','image/png','image/webp']::text[]) THEN
    RAISE EXCEPTION 'Expected private lesson-images bucket, 10 MiB and JPEG/PNG/WebP.';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_policy WHERE polrelid = 'storage.objects'::regclass) THEN
    RAISE EXCEPTION 'Storage policies differ from the supplied empty inventory; stop.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_class WHERE oid = 'storage.objects'::regclass AND relrowsecurity)
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_class WHERE oid = 'public.media_assets'::regclass AND relrowsecurity)
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname = 'public'
        AND tablename = 'media_assets' AND policyname = 'stage3_media_read_authorized'
        AND cmd = 'SELECT' AND roles = ARRAY['authenticated']::name[])
     OR NOT has_schema_privilege('authenticated', 'storage', 'USAGE')
     OR NOT has_table_privilege('authenticated', 'storage.objects', 'SELECT')
     OR NOT has_column_privilege('authenticated', 'public.media_assets', 'id', 'SELECT')
     OR NOT has_column_privilege('authenticated', 'public.media_assets', 'bucket_id', 'SELECT')
     OR NOT has_column_privilege('authenticated', 'public.media_assets', 'object_path', 'SELECT') THEN
    RAISE EXCEPTION 'Required RLS, metadata policy or existing column privileges unavailable. No grants added.';
  END IF;
END;
$review$;

-- Same SELECT predicate as the existing Stage 3 Storage proposal, adapted only
-- in the preconditions for the already-approved 10 MiB Development bucket.
-- The subquery executes as the caller and is filtered by media_assets RLS.
CREATE POLICY stage3_lesson_image_read ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id = 'lesson-images' AND auth.uid() IS NOT NULL
  AND EXISTS (SELECT 1 FROM public.media_assets m
    WHERE m.bucket_id = storage.objects.bucket_id AND m.object_path = storage.objects.name)
);

ROLLBACK;

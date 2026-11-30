-- REVIEW ONLY. No bucket/object INSERT/UPDATE/DELETE. No platform ACL/trigger edits.
-- Requires separately approved stage3_core and a MANUALLY created PRIVATE bucket.
-- Current supplied bucket metadata is empty; this file does NOT create a bucket.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $review$
DECLARE
  review_approved boolean := false;
  target_environment text := '__development_or_production__';
  confirmed_project_ref text := '__CONFIRMED_TARGET_PROJECT_REF__';
  expected_database text := 'postgres';
  expected_server_version_num integer := 0;
  expected_system_identifier text := '__TARGET_SYSTEM_IDENTIFIER__';
BEGIN
  IF review_approved IS DISTINCT FROM true OR COALESCE(target_environment,'') NOT IN ('development','production')
     OR COALESCE(confirmed_project_ref,'') !~ '^[a-z0-9]{20}$' OR COALESCE(expected_system_identifier,'') !~ '^[0-9]+$'
     OR COALESCE(expected_server_version_num,0) / 10000 <> 17 OR COALESCE(btrim(expected_database),'')='' THEN
    RAISE EXCEPTION 'Storage policy review is not approved. Do not auto-enable this gate.';
  END IF;
  IF current_user <> 'postgres' OR current_database() <> expected_database
     OR current_setting('server_version_num')::integer <> expected_server_version_num
     OR current_setting('server_encoding') <> 'UTF8' OR current_setting('client_encoding') <> 'UTF8'
     OR current_setting('session_replication_role') <> 'origin'
     OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system()) <> expected_system_identifier THEN
    RAISE EXCEPTION 'Unexpected target operator/database/version/encoding/cluster.';
  END IF;
  IF to_regclass('public.media_assets') IS NULL OR to_regclass('public.user_access') IS NULL THEN
    RAISE EXCEPTION 'Reviewed core schema must be applied first.';
  END IF;
  IF NOT EXISTS (SELECT FROM storage.buckets b WHERE b.id = 'lesson-images'
      AND b.public IS FALSE AND b.type = 'STANDARD' AND b.versioning_status = 'DISABLED'
      AND b.file_size_limit BETWEEN 1 AND 5242880
      AND b.allowed_mime_types @> ARRAY['image/jpeg', 'image/png', 'image/webp']::text[]
      AND b.allowed_mime_types <@ ARRAY['image/jpeg', 'image/png', 'image/webp']::text[]
      AND cardinality(b.allowed_mime_types) = 3) THEN
    RAISE EXCEPTION 'Create/review the private lesson-images bucket and its <=5 MiB/MIME restrictions through Dashboard first.';
  END IF;
  IF EXISTS (SELECT FROM pg_catalog.pg_policy WHERE polrelid = 'storage.objects'::regclass) THEN
    RAISE EXCEPTION 'Storage policies changed from the supplied empty inventory. Review overlap; do not drop unrelated policies.';
  END IF;
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_class WHERE oid = 'storage.objects'::regclass AND relrowsecurity) THEN
    RAISE EXCEPTION 'Storage object RLS must already be enabled.';
  END IF;
END;
$review$;

-- metadata SELECT RLS already requires active access + Admin OR a published lesson.
-- No permissive client upload/delete policy: upload must go through backend
-- verification and actor-guarded server client; Storage objects remain private.
CREATE POLICY stage3_lesson_image_read ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id = 'lesson-images' AND auth.uid() IS NOT NULL
  AND EXISTS (SELECT 1 FROM public.media_assets m
    WHERE m.bucket_id = storage.objects.bucket_id AND m.object_path = storage.objects.name)
);

ROLLBACK;

-- REVIEW ONLY. Development project tegpwgotenoqisbwigqv. NOT EXECUTED.
-- Existing lessons/Markdown/keys remain unchanged; no backfill or publishing.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
DO $review$
DECLARE review_approved boolean := false;
BEGIN
  IF NOT review_approved THEN RAISE EXCEPTION 'Stage 5.1 awaits explicit migration approval.'; END IF;
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
     OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system()) <> '7692130048193495360'
     OR current_setting('server_encoding') <> 'UTF8'
     OR current_setting('client_encoding') <> 'UTF8'
     OR current_setting('server_version_num')::integer / 10000 <> 17
     OR current_setting('session_replication_role') <> 'origin' THEN
    RAISE EXCEPTION 'Unexpected Development target/session. Confirm Dashboard project ref manually.';
  END IF;
  IF to_regclass('public.lesson_content_media') IS NOT NULL OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_attribute WHERE attrelid='public.lessons'::regclass AND attname='content' AND NOT attisdropped
  ) OR to_regprocedure('public.sync_lesson_content_media()') IS NOT NULL THEN
    RAISE EXCEPTION 'One-shot migration: content objects already exist; stop.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='media_assets' AND policyname='stage3_media_read_authorized' AND cmd='SELECT')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='stage3_lesson_image_read' AND cmd='SELECT') THEN
    RAISE EXCEPTION 'Reviewed Core and private Storage read policy must be applied first.';
  END IF;
  IF has_table_privilege('authenticated','public.lessons','SELECT')
     OR has_table_privilege('anon','public.lessons','SELECT')
     OR has_table_privilege('authenticated','public.lessons','UPDATE')
     OR has_table_privilege('authenticated','public.lessons','INSERT') THEN
    RAISE EXCEPTION 'Expected existing column-scoped client grants, not broad table access.';
  END IF;
END;
$review$;

-- Private authoring document: quiz keys must not be exposed through Data API.
ALTER TABLE public.lessons ADD COLUMN content jsonb;
ALTER TABLE public.lessons ADD CONSTRAINT lessons_content_shape CHECK (
  content IS NULL OR (jsonb_typeof(content)='object' AND (content->'version'='1'::jsonb) IS TRUE
    AND CASE WHEN jsonb_typeof(content->'blocks')='array'
      THEN jsonb_array_length(content->'blocks') BETWEEN 1 AND 50 ELSE false END)
);
GRANT SELECT (content), INSERT (content), UPDATE (content) ON public.lessons TO service_role;

-- Relational image references are required for FK protection and private-image
-- RLS, without granting authenticated access to the document's quiz answer keys.
CREATE TABLE public.lesson_content_media (
  lesson_id uuid NOT NULL REFERENCES public.lessons(id) ON DELETE CASCADE,
  media_id uuid NOT NULL REFERENCES public.media_assets(id) ON DELETE RESTRICT,
  PRIMARY KEY (lesson_id, media_id)
);
CREATE INDEX lesson_content_media_media_idx ON public.lesson_content_media(media_id);
ALTER TABLE public.lesson_content_media ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.lesson_content_media FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT (lesson_id, media_id) ON public.lesson_content_media TO authenticated, service_role;
CREATE POLICY lesson_content_media_read ON public.lesson_content_media FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.lessons l, public.user_access a
  WHERE l.id=lesson_content_media.lesson_id AND a.user_id=auth.uid()
    AND a.status='active' AND (a.role='admin' OR l.status='published')
));

CREATE FUNCTION public.sync_lesson_content_media() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $sync$
BEGIN
  DELETE FROM public.lesson_content_media WHERE lesson_id=NEW.id;
  INSERT INTO public.lesson_content_media(lesson_id,media_id)
  SELECT DISTINCT NEW.id, (b->'data'->>'media_id')::uuid
  FROM jsonb_array_elements(COALESCE(NEW.content->'blocks','[]'::jsonb)) b
  WHERE b->>'type'='image';
  RETURN NEW;
END;
$sync$;
REVOKE ALL ON FUNCTION public.sync_lesson_content_media() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER sync_lesson_content_media AFTER INSERT OR UPDATE OF content ON public.lessons
FOR EACH ROW EXECUTE FUNCTION public.sync_lesson_content_media();

ALTER POLICY stage3_media_read_authorized ON public.media_assets
USING (EXISTS (
  SELECT 1 FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status='active'
    AND (a.role='admin' OR EXISTS (
      SELECT 1 FROM public.lessons l WHERE l.cover_media_id=media_assets.id AND l.status='published'
    ) OR EXISTS (
      SELECT 1 FROM public.lesson_content_media r WHERE r.media_id=media_assets.id
    ))
));

DO $postcondition$
BEGIN
  IF has_column_privilege('authenticated','public.lessons','content','SELECT')
     OR has_column_privilege('anon','public.lessons','content','SELECT')
     OR has_column_privilege('authenticated','public.lessons','content','UPDATE')
     OR has_column_privilege('authenticated','public.lessons','content','INSERT')
     OR has_column_privilege('anon','public.lessons','content','UPDATE')
     OR has_column_privilege('anon','public.lessons','content','INSERT')
     OR has_table_privilege('authenticated','public.lesson_content_media','INSERT')
     OR has_table_privilege('authenticated','public.lesson_content_media','DELETE')
     OR NOT has_column_privilege('service_role','public.lessons','content','SELECT')
     OR NOT has_column_privilege('service_role','public.lessons','content','UPDATE')
     OR NOT has_column_privilege('service_role','public.lessons','content','INSERT') THEN
    RAISE EXCEPTION 'Unexpected content permissions; rolling back.';
  END IF;
END;
$postcondition$;
ROLLBACK;

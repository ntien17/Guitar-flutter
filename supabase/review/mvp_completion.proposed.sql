-- MVP COMPLETION: PROPOSAL ONLY. No execution by the application.
-- Requires separately approved Stage 3 core schema. Keep old review files intact.
-- Keep all existing rows/PK/FK/signup/reminder defaults. No automatic publication.
-- Review the complete transaction on Development; default guard is CLOSED.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
DO $review$
DECLARE review_approved boolean := false;
        confirmed_dev_project_ref text := '__CONFIRMED_DEV_PROJECT_REF__';
BEGIN
  IF NOT review_approved OR confirmed_dev_project_ref = '__CONFIRMED_DEV_PROJECT_REF__' THEN
    RAISE EXCEPTION 'Not approved: verify Development Dashboard project and approve this SQL separately.';
  END IF;
  IF current_database() <> 'postgres' OR current_user <> 'postgres'
     OR current_setting('server_version_num')::int <> 170011
     OR current_setting('server_encoding') <> 'UTF8' OR current_setting('client_encoding') <> 'UTF8'
     OR current_setting('session_replication_role') <> 'origin'
     OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system()) <> '7692130048193495360' THEN
    RAISE EXCEPTION 'Development identity/version/encoding mismatch.';
  END IF;
  IF to_regclass('public.user_access') IS NULL OR to_regclass('public.media_assets') IS NULL
     OR NOT EXISTS (SELECT FROM pg_catalog.pg_attribute WHERE attrelid='public.lessons'::regclass AND attname='status' AND NOT attisdropped) THEN
    RAISE EXCEPTION 'Stage 3 core must be independently approved/applied first.';
  END IF;
  IF to_regclass('public.exercise_attempts') IS NOT NULL OR to_regprocedure('public.mvp_admin_users(text,integer,integer)') IS NOT NULL
     OR EXISTS (SELECT FROM pg_catalog.pg_attribute WHERE attrelid='public.exercises'::regclass AND attname IN ('lesson_id','is_published') AND NOT attisdropped)
     OR EXISTS (SELECT FROM pg_catalog.pg_attribute WHERE attrelid='public.user_lesson_progress'::regclass AND attname='current_step' AND NOT attisdropped) THEN
    RAISE EXCEPTION 'MVP objects already present; not a rerun/automatic repair.';
  END IF;
  IF EXISTS (SELECT FROM pg_catalog.pg_auth_members WHERE member IN ('anon'::regrole,'authenticated'::regrole)) THEN
    RAISE EXCEPTION 'Client role memberships changed; targeted review required.';
  END IF;
END;
$review$;
LOCK TABLE public.exercises, public.user_lesson_progress, public.practice_sessions, public.favorites IN ACCESS EXCLUSIVE MODE;
DO $compatibility$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['exercises','user_lesson_progress','practice_sessions','favorites'] LOOP
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_class WHERE oid=format('public.%I',t)::regclass
      AND relkind='r' AND relowner='postgres'::regrole AND relrowsecurity AND NOT relispartition) THEN
      RAISE EXCEPTION 'Unexpected owner/kind/RLS on %',t;
    END IF;
    IF EXISTS (SELECT FROM pg_catalog.pg_attribute WHERE attrelid=format('public.%I',t)::regclass AND attacl IS NOT NULL)
      OR EXISTS (SELECT FROM pg_catalog.pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a
         WHERE c.oid=format('public.%I',t)::regclass AND a.grantor<>'postgres'::regrole) THEN
      RAISE EXCEPTION 'Column ACL/grantor drift on %; do not add CASCADE',t;
    END IF;
  END LOOP;
  IF (SELECT count(*) FROM pg_catalog.pg_policy WHERE polrelid='public.exercises'::regclass) <> 1
    OR NOT EXISTS (SELECT FROM pg_catalog.pg_policy WHERE polrelid='public.exercises'::regclass
      AND polname='Cho phép đọc câu hỏi bài tập' AND polcmd='r' AND pg_get_expr(polqual,polrelid)='true') THEN
    RAISE EXCEPTION 'Exercise policy differs from supplied metadata.';
  END IF;
  IF EXISTS (SELECT FROM public.practice_sessions WHERE duration_seconds=0 AND user_id IS NOT NULL GROUP BY user_id HAVING count(*)>1) THEN
    RAISE EXCEPTION 'Multiple existing zero-duration sessions need manual classification; no data repair is performed.';
  END IF;
END;
$compatibility$;
ALTER TABLE public.exercises
  ADD COLUMN lesson_id uuid REFERENCES public.lessons(id) ON DELETE RESTRICT,
  ADD COLUMN is_published boolean NOT NULL DEFAULT false;
ALTER TABLE public.user_lesson_progress ADD COLUMN current_step integer NOT NULL DEFAULT 0 CHECK (current_step>=0);
CREATE INDEX mvp_exercises_lesson_idx ON public.exercises(lesson_id);
CREATE UNIQUE INDEX mvp_one_active_practice ON public.practice_sessions(user_id) WHERE duration_seconds=0 AND user_id IS NOT NULL;
CREATE TABLE public.exercise_attempts (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  exercise_id uuid NOT NULL REFERENCES public.exercises(id) ON DELETE RESTRICT,
  answer text NOT NULL,
  is_correct boolean NOT NULL,
  score integer NOT NULL CHECK (score IN (0,100)),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (is_correct = (score=100))
);
CREATE INDEX mvp_attempts_user_created ON public.exercise_attempts(user_id,created_at DESC);
ALTER TABLE public.exercise_attempts ENABLE ROW LEVEL SECURITY;
CREATE POLICY mvp_attempts_read_own ON public.exercise_attempts FOR SELECT TO authenticated
USING (user_id=auth.uid() AND EXISTS (SELECT FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status='active'));
ALTER POLICY "Cho phép đọc câu hỏi bài tập" ON public.exercises TO authenticated
USING (is_published AND EXISTS (SELECT FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status='active')
  AND (lesson_id IS NULL OR EXISTS (SELECT FROM public.lessons l WHERE l.id=exercises.lesson_id AND l.status='published')));
-- Remove TABLE and COLUMN grants. Column REVOKE does not remove table grants.
DO $acl$
DECLARE t text; cols text;
BEGIN
  FOREACH t IN ARRAY ARRAY['exercises','exercise_attempts','practice_sessions','user_lesson_progress','favorites'] LOOP
    EXECUTE format('REVOKE ALL PRIVILEGES ON TABLE public.%I FROM PUBLIC, anon, authenticated RESTRICT',t);
    SELECT string_agg(format('%I',attname),',') INTO cols FROM pg_catalog.pg_attribute
      WHERE attrelid=format('public.%I',t)::regclass AND attnum>0 AND NOT attisdropped;
    EXECUTE format('REVOKE ALL PRIVILEGES (%s) ON TABLE public.%I FROM PUBLIC, anon, authenticated RESTRICT',cols,t);
  END LOOP;
END;
$acl$;
GRANT SELECT (id,type,question_text,from_chord,to_chord,audio_url,options,duration_seconds,lesson_id,is_published) ON public.exercises TO authenticated;
-- The answer key and explanation remain available ONLY to the server client.
GRANT SELECT ON public.exercise_attempts, public.practice_sessions, public.user_lesson_progress, public.favorites TO authenticated;
GRANT INSERT (user_id,item_type,item_id), DELETE ON public.favorites TO authenticated;
GRANT SELECT, INSERT ON public.exercise_attempts TO service_role;
GRANT SELECT, INSERT, UPDATE ON public.practice_sessions, public.user_lesson_progress TO service_role;
GRANT SELECT, INSERT, UPDATE ON public.exercises TO service_role;
-- Idempotent compatibility grant: current Stage 3 Core already grants this.
-- Also supports older approved Core releases; never grant table UPDATE/role/user_id.
GRANT UPDATE (status) ON public.user_access TO service_role;
-- No role promotion, account removal or auth.users update via this RPC.
CREATE FUNCTION public.mvp_admin_users(p_query text DEFAULT '', p_limit integer DEFAULT 20, p_offset integer DEFAULT 0)
RETURNS TABLE(user_id uuid,email text,role text,status text,created_at timestamptz,total_count bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
  SELECT u.id,u.email::text,a.role,a.status,u.created_at,count(*) OVER()
  FROM auth.users u LEFT JOIN public.user_access a ON a.user_id=u.id
  WHERE position(lower(coalesce(p_query,'')) IN lower(coalesce(u.email,'') || ' ' || u.id::text))>0
  ORDER BY u.created_at DESC,u.id
  LIMIT least(greatest(p_limit,1),50) OFFSET greatest(p_offset,0)
$function$;
REVOKE ALL PRIVILEGES ON FUNCTION public.mvp_admin_users(text,integer,integer) FROM PUBLIC,anon,authenticated RESTRICT;
GRANT EXECUTE ON FUNCTION public.mvp_admin_users(text,integer,integer) TO service_role;
DO $checks$
BEGIN
  IF has_column_privilege('authenticated','public.exercises','correct_answer','SELECT')
    OR has_column_privilege('authenticated','public.exercises','explanation','SELECT')
    OR has_table_privilege('authenticated','public.exercise_attempts','INSERT,UPDATE,DELETE,TRUNCATE')
    OR has_table_privilege('authenticated','public.practice_sessions','INSERT,UPDATE,DELETE,TRUNCATE')
    OR has_table_privilege('authenticated','public.user_lesson_progress','INSERT,UPDATE,DELETE,TRUNCATE') THEN
    RAISE EXCEPTION 'Unexpected client answer-key access or server-owned result write privilege.';
  END IF;
END;
$checks$;
-- Deliberately rollback. A reviewer must approve the complete SQL before COMMIT.
ROLLBACK;

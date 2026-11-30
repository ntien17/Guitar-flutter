-- LOCAL IN-MEMORY FIXTURE ONLY. Fake identities/data; never a Supabase script.
-- Loaded by the companion harness into a brand-new PGlite PostgreSQL 17 instance.
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role BYPASSRLS;
CREATE ROLE supabase_auth_admin;
CREATE ROLE local_fixture_admin SUPERUSER;
GRANT local_fixture_admin TO postgres WITH INHERIT FALSE, SET TRUE;
CREATE SCHEMA auth AUTHORIZATION supabase_auth_admin;
CREATE SCHEMA storage;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public, auth TO anon, authenticated, service_role;
GRANT USAGE ON SCHEMA auth TO postgres;

CREATE TABLE auth.users (
  id uuid PRIMARY KEY, email text, raw_user_meta_data jsonb NOT NULL DEFAULT '{}'
);
ALTER TABLE auth.users OWNER TO supabase_auth_admin;
GRANT SELECT(id), REFERENCES(id), TRIGGER ON auth.users TO postgres;
GRANT INSERT ON auth.users TO supabase_auth_admin;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE
AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
ALTER FUNCTION auth.uid() OWNER TO supabase_auth_admin;

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text NOT NULL DEFAULT 'Người chơi Guitar', avatar_url text,
  level text DEFAULT 'basic', created_at timestamptz DEFAULT now()
);
CREATE TABLE public.reminders (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  is_enabled boolean DEFAULT true, reminder_time text NOT NULL DEFAULT '20:00',
  days_of_week integer[] NOT NULL DEFAULT '{1,2,3,4,5}', updated_at timestamptz DEFAULT now()
);
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reminders ENABLE ROW LEVEL SECURITY;
CREATE POLICY fixture_profile_read ON public.profiles FOR SELECT TO authenticated USING(auth.uid()=id);
CREATE POLICY fixture_profile_insert ON public.profiles FOR INSERT TO authenticated WITH CHECK(auth.uid()=id);
CREATE POLICY fixture_profile_update ON public.profiles FOR UPDATE TO authenticated USING(auth.uid()=id) WITH CHECK(auth.uid()=id);
CREATE POLICY fixture_reminder_owner ON public.reminders FOR ALL TO authenticated USING(auth.uid()=user_id) WITH CHECK(auth.uid()=user_id);
GRANT SELECT, INSERT, UPDATE ON public.profiles, public.reminders TO authenticated;

CREATE FUNCTION public.handle_new_user() RETURNS trigger LANGUAGE plpgsql
SECURITY DEFINER SET search_path=public AS $function$
BEGIN
  INSERT INTO public.profiles(id, full_name, avatar_url, level)
  VALUES(NEW.id, COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email,'@',1), 'Người chơi Guitar'),
    NEW.raw_user_meta_data->>'avatar_url', 'basic') ON CONFLICT(id) DO NOTHING;
  INSERT INTO public.reminders(user_id,is_enabled,reminder_time,days_of_week)
  VALUES(NEW.id,true,'20:00','{1,2,3,4,5}') ON CONFLICT(user_id) DO NOTHING;
  RETURN NEW;
END;
$function$;
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

CREATE TABLE public.lessons (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), title text NOT NULL, topic text NOT NULL,
  level text NOT NULL, duration_minutes integer NOT NULL DEFAULT 15, order_index integer NOT NULL,
  thumbnail_url text, video_url text, content_markdown text NOT NULL,
  is_locked_by_default boolean DEFAULT false, created_at timestamptz DEFAULT now()
);
ALTER TABLE public.lessons ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Cho phép đọc danh sách bài học" ON public.lessons FOR SELECT
TO anon, authenticated USING(true);
GRANT ALL ON public.lessons TO anon, authenticated, service_role;
CREATE TABLE public.user_lesson_progress (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid REFERENCES public.profiles(id) ON DELETE CASCADE,
  lesson_id uuid REFERENCES public.lessons(id) ON DELETE CASCADE,
  is_completed boolean DEFAULT false, last_position_seconds integer DEFAULT 0, completed_at timestamptz
);
ALTER TABLE public.user_lesson_progress ENABLE ROW LEVEL SECURITY;
CREATE POLICY fixture_progress_owner ON public.user_lesson_progress FOR ALL TO authenticated
USING(auth.uid()=user_id) WITH CHECK(auth.uid()=user_id);
GRANT ALL ON public.user_lesson_progress TO anon, authenticated, service_role;
CREATE TABLE storage.buckets (
  id text PRIMARY KEY, public boolean, type text, versioning_status text,
  file_size_limit bigint, allowed_mime_types text[]
);
CREATE TABLE storage.objects(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),bucket_id text,name text);
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;

SET ROLE local_fixture_admin;
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('00000000-0000-0000-0000-000000000001','fixture-a@example.invalid','{"full_name":"Fixture A"}'),
 ('00000000-0000-0000-0000-000000000002','fixture-b@example.invalid','{"full_name":"Fixture B"}'),
 ('00000000-0000-0000-0000-000000000003','fixture-c@example.invalid','{}');
UPDATE public.profiles SET level='intermediate' WHERE id='00000000-0000-0000-0000-000000000002';
UPDATE public.reminders SET is_enabled=false,reminder_time='07:30',days_of_week='{6,7}'
WHERE user_id='00000000-0000-0000-0000-000000000001';
INSERT INTO public.lessons(id,title,topic,level,order_index,content_markdown) VALUES
 ('10000000-0000-0000-0000-000000000001','Existing fixture one','basics','basic',1,'## Existing step one'),
 ('10000000-0000-0000-0000-000000000002','Existing fixture two','rhythm','intermediate',2,'## Existing step two');
INSERT INTO public.user_lesson_progress(user_id,lesson_id,is_completed,last_position_seconds)
VALUES('00000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001',true,42);
RESET ROLE;

-- Reproduce the known auto-RLS event, not Supabase platform services.
CREATE FUNCTION public.rls_auto_enable() RETURNS event_trigger LANGUAGE plpgsql
SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE cmd record;
BEGIN
  FOR cmd IN SELECT * FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE','CREATE TABLE AS','SELECT INTO')
      AND object_type IN ('table','partitioned table') AND schema_name='public'
  LOOP
    EXECUTE format('ALTER TABLE %s ENABLE ROW LEVEL SECURITY',cmd.object_identity);
  END LOOP;
END;
$function$;
CREATE EVENT TRIGGER ensure_rls ON ddl_command_end
WHEN TAG IN ('CREATE TABLE','CREATE TABLE AS','SELECT INTO') EXECUTE FUNCTION public.rls_auto_enable();

-- PGlite 0.4.5 protects the built-in postgres role against ALTER ROLE
-- NOSUPERUSER (SQLSTATE 0A000). Core therefore runs as its built-in postgres
-- operator. Client/service roles still have their explicit non-superuser ACLs.
-- Minimum Auth privileges must be tested separately with a fake non-superuser;
-- do not claim this reproduces hosted Supabase operator permissions exactly.

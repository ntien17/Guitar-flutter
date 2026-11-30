-- STAGE 3 CORE / REVIEW ONLY. NEVER EXECUTED BY THE APPLICATION.
-- Environment-neutral candidate based on the original reviewed Supabase schema.
-- public.lessons already exists; user_access/media_assets do not exist.
-- No replacement of lessons, no DELETE/TRUNCATE of application data.
-- No changes to exercises/progress/profiles/reminders or existing signup logic.
-- New lesson columns default ALL existing lessons to draft: manual approval required.
-- Creates only regular User access rows; NEVER seeds/promotes an Admin.
-- Read docs/stage3_database_review.md first. Use a fresh dedicated connection,
-- no outer transaction, quiet Development window and whole-file execution.
-- Both the approval gate AND final ROLLBACK must be reviewed explicitly.
-- Target identity values are inputs, NOT Development constants. See
-- stage3_development.identity.readonly.sql and docs/stage3_database_review.md.
-- Production requires its own independently audited target/release copy.
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
SET LOCAL idle_in_transaction_session_timeout = '60s';
SET LOCAL search_path = pg_catalog;

DO $review$
DECLARE
  review_approved boolean := false;
  target_environment text := '__development_or_production__';
  confirmed_project_ref text := '__CONFIRMED_TARGET_PROJECT_REF__';
  expected_database text := 'postgres';
  expected_operator text := 'postgres';
  expected_server_version_num integer := 0;
  expected_system_identifier text := '__TARGET_SYSTEM_IDENTIFIER__';
BEGIN
  IF review_approved IS DISTINCT FROM true OR COALESCE(target_environment,'') NOT IN ('development', 'production')
     OR COALESCE(confirmed_project_ref,'') !~ '^[a-z0-9]{20}$'
     OR COALESCE(expected_system_identifier,'') !~ '^[0-9]+$'
     OR COALESCE(expected_server_version_num,0) / 10000 <> 17
     OR expected_operator IS DISTINCT FROM 'postgres' OR COALESCE(btrim(expected_database),'')='' THEN
    RAISE EXCEPTION 'Review not approved. Independently confirm target environment/ref/identity and complete SQL.';
  END IF;
  -- A typed project ref is a MANUAL attestation, not an SQL-verified project ref.
  IF expected_operator <> 'postgres' OR current_user <> expected_operator
     OR current_database() <> expected_database
     OR current_setting('server_encoding') <> 'UTF8'
     OR current_setting('client_encoding') <> 'UTF8'
     OR current_setting('session_replication_role') <> 'origin'
     OR current_setting('server_version_num')::integer <> expected_server_version_num
     OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system()) <> expected_system_identifier THEN
    RAISE EXCEPTION 'Unexpected target operator/database/version/encoding/cluster. Stop deployment.';
  END IF;
  IF to_regclass('public.lessons') IS NULL OR to_regclass('public.user_lesson_progress') IS NULL
     OR to_regclass('auth.users') IS NULL OR to_regclass('public.profiles') IS NULL
     OR to_regclass('public.reminders') IS NULL THEN
    RAISE EXCEPTION 'Required audited base tables are missing.';
  END IF;
  IF to_regclass('public.user_access') IS NOT NULL OR to_regclass('public.media_assets') IS NOT NULL
     OR to_regprocedure('public.stage3_create_user_access()') IS NOT NULL THEN
    RAISE EXCEPTION 'New Stage 3 object already exists. Not a rerun/repair migration.';
  END IF;
  IF EXISTS (SELECT FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid = m.member
     WHERE r.rolname IN ('anon', 'authenticated'))
     OR (SELECT count(*) FROM pg_catalog.pg_roles WHERE rolname IN ('anon', 'authenticated', 'service_role')) <> 3
     OR EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname IN ('anon', 'authenticated')
        AND (rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication)) THEN
    RAISE EXCEPTION 'Client-role inheritance or elevated attributes changed; review first.';
  END IF;
  IF NOT has_table_privilege(current_user, 'auth.users', 'TRIGGER')
     OR NOT has_column_privilege(current_user, 'auth.users', 'id', 'SELECT')
     OR NOT has_column_privilege(current_user, 'auth.users', 'id', 'REFERENCES') THEN
    RAISE EXCEPTION 'Operator needs TRIGGER plus SELECT(id)/REFERENCES(id) on auth.users; no Auth write/admin grant is required.';
  END IF;
  IF NOT has_schema_privilege(current_user, 'public', 'USAGE')
     OR NOT has_schema_privilege(current_user, 'public', 'CREATE')
     OR NOT has_schema_privilege(current_user, 'auth', 'USAGE')
     OR NOT has_language_privilege(current_user, 'plpgsql', 'USAGE')
     OR NOT has_table_privilege(current_user, 'public.lessons', 'MAINTAIN,UPDATE,DELETE,TRUNCATE') THEN
    RAISE EXCEPTION 'Operator lacks schema/language or explicit Lessons lock capability; no automatic GRANT. Lock accepts any ONE listed table privilege.';
  END IF;
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'service_role' AND rolbypassrls)
     OR NOT has_schema_privilege('authenticated', 'public', 'USAGE')
     OR NOT has_schema_privilege('authenticated', 'auth', 'USAGE')
     OR NOT has_function_privilege('authenticated', 'auth.uid()', 'EXECUTE')
     OR NOT has_schema_privilege('service_role', 'public', 'USAGE')
     OR EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname IN ('anon', 'authenticated')
       AND has_schema_privilege(oid, 'public', 'CREATE')) THEN
    RAISE EXCEPTION 'Required schema/auth/service-role privileges differ; do not auto-repair platform roles.';
  END IF;
  IF EXISTS (SELECT FROM pg_catalog.pg_trigger WHERE tgrelid = 'auth.users'::regclass
     AND tgname = 'stage3_on_auth_user_created_access') THEN
    RAISE EXCEPTION 'New access trigger name already exists.';
  END IF;
  IF (SELECT count(*) FROM pg_catalog.pg_trigger WHERE tgrelid = 'auth.users'::regclass AND NOT tgisinternal) <> 1
     OR NOT EXISTS (SELECT FROM pg_catalog.pg_trigger WHERE tgrelid = 'auth.users'::regclass
       AND NOT tgisinternal AND tgname = 'on_auth_user_created'
       AND tgfoid = to_regprocedure('public.handle_new_user()')
       AND tgtype = 5 AND tgenabled IN ('O', 'A') AND tgqual IS NULL)
     OR NOT EXISTS (SELECT FROM pg_catalog.pg_proc WHERE oid = to_regprocedure('public.handle_new_user()')
       AND proowner = 'postgres'::regrole AND prosecdef AND prorettype = 'trigger'::regtype) THEN
    RAISE EXCEPTION 'Expected original signup binding/owner differs; review before adapting.';
  END IF;
END;
$review$;

LOCK TABLE public.lessons IN ACCESS EXCLUSIVE MODE;

DO $preserve$
BEGIN
  PERFORM set_config('guitar.stage3_original_contract', jsonb_build_object(
    'signup_function', pg_get_functiondef('public.handle_new_user()'::regprocedure),
    'auth_triggers', (SELECT jsonb_agg(jsonb_build_array(t.tgname,t.tgenabled,pg_get_triggerdef(t.oid)) ORDER BY t.tgname)
      FROM pg_catalog.pg_trigger t WHERE t.tgrelid='auth.users'::regclass AND NOT t.tgisinternal),
    'columns', (SELECT jsonb_agg(jsonb_build_array(a.attrelid,a.attnum,a.attname,a.atttypid,a.atttypmod,a.attnotnull,
      a.attidentity,a.attgenerated,pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attrelid,a.attnum)
      FROM pg_catalog.pg_attribute a LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
      WHERE a.attrelid IN ('public.lessons'::regclass,'public.profiles'::regclass,'public.reminders'::regclass)
        AND a.attnum>0 AND NOT a.attisdropped),
    'keys', (SELECT jsonb_agg(to_jsonb(k) ORDER BY k.oid) FROM pg_catalog.pg_constraint k
      WHERE k.contype IN ('p','f') AND (k.conrelid='public.lessons'::regclass OR k.confrelid='public.lessons'::regclass))
  )::text, true);
END;
$preserve$;

-- Creating this FK implicitly locks auth.users SHARE ROW EXCLUSIVE until the
-- transaction ends. REFERENCES(id) suffices: unlike an explicit LOCK on Auth,
-- this does NOT require operator MAINTAIN/UPDATE/DELETE/TRUNCATE on auth.users.
-- READ COMMITTED backfill later includes signups committed before FK lock entry.
CREATE TABLE public.user_access (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'admin')),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'blocked'))
);

DO $schema$
DECLARE actual_columns text[];
BEGIN
  -- Recheck after locks: do not accept auth-trigger drift between initial probe
  -- and lock acquisition. Other administrative DDL must remain paused.
  IF (SELECT count(*) FROM pg_catalog.pg_trigger WHERE tgrelid='auth.users'::regclass AND NOT tgisinternal)<>1
     OR NOT EXISTS (SELECT FROM pg_catalog.pg_trigger WHERE tgrelid='auth.users'::regclass AND NOT tgisinternal
       AND tgname='on_auth_user_created' AND tgfoid='public.handle_new_user()'::regprocedure
       AND tgtype=5 AND tgenabled IN ('O','A') AND tgqual IS NULL) THEN
    RAISE EXCEPTION 'Signup trigger drift while acquiring locks; abort and refresh preflight.';
  END IF;
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_class WHERE oid = 'public.lessons'::regclass
      AND relkind = 'r' AND NOT relispartition AND relowner = 'postgres'::regrole
      AND relrowsecurity AND NOT relforcerowsecurity) THEN
    RAISE EXCEPTION 'lessons table owner/kind/RLS drift.';
  END IF;
  SELECT array_agg(a.attname::text || ':' || format_type(a.atttypid, a.atttypmod) ORDER BY a.attnum)
    INTO actual_columns FROM pg_catalog.pg_attribute a
    WHERE a.attrelid = 'public.lessons'::regclass AND a.attnum > 0 AND NOT a.attisdropped;
  IF actual_columns IS DISTINCT FROM ARRAY[
    'id:uuid', 'title:text', 'topic:text', 'level:text', 'duration_minutes:integer',
    'order_index:integer', 'thumbnail_url:text', 'video_url:text', 'content_markdown:text',
    'is_locked_by_default:boolean', 'created_at:timestamp with time zone'] THEN
    RAISE EXCEPTION 'lessons columns changed. Refresh the small Stage 3 metadata inventory.';
  END IF;
  IF EXISTS (SELECT FROM pg_catalog.pg_trigger WHERE tgrelid = 'public.lessons'::regclass AND NOT tgisinternal)
     OR EXISTS (SELECT FROM pg_catalog.pg_rewrite WHERE ev_class = 'public.lessons'::regclass)
     OR EXISTS (SELECT FROM pg_catalog.pg_inherits WHERE inhrelid = 'public.lessons'::regclass OR inhparent = 'public.lessons'::regclass) THEN
    RAISE EXCEPTION 'lessons trigger/rule/inheritance drift needs targeted review.';
  END IF;
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_constraint WHERE conrelid = 'public.lessons'::regclass
      AND contype = 'p' AND convalidated AND pg_get_constraintdef(oid) = 'PRIMARY KEY (id)')
     OR NOT EXISTS (SELECT FROM pg_catalog.pg_constraint k WHERE k.conrelid = 'public.user_lesson_progress'::regclass
      AND k.confrelid = 'public.lessons'::regclass AND k.contype = 'f' AND k.convalidated AND k.confdeltype = 'c'
      AND k.conkey = ARRAY[(SELECT attnum FROM pg_catalog.pg_attribute
        WHERE attrelid = k.conrelid AND attname = 'lesson_id' AND NOT attisdropped)]::smallint[]
      AND k.confkey = ARRAY[(SELECT attnum FROM pg_catalog.pg_attribute
        WHERE attrelid = k.confrelid AND attname = 'id' AND NOT attisdropped)]::smallint[]) THEN
    RAISE EXCEPTION 'Audited lesson PK/progress FK changed; preserve and review relationships.';
  END IF;
  IF (SELECT count(*) FROM pg_catalog.pg_policy WHERE polrelid = 'public.lessons'::regclass) <> 1
     OR NOT EXISTS (SELECT FROM pg_catalog.pg_policy p WHERE p.polrelid = 'public.lessons'::regclass
       AND p.polname = 'Cho phép đọc danh sách bài học' AND p.polcmd = 'r' AND p.polpermissive
       AND pg_get_expr(p.polqual, p.polrelid) = 'true' AND p.polwithcheck IS NULL
       AND p.polroles @> ARRAY['anon'::regrole::oid, 'authenticated'::regrole::oid]
       AND cardinality(p.polroles) = 2) THEN
    RAISE EXCEPTION 'lessons policies no longer match the reviewed single public-read policy.';
  END IF;
  IF EXISTS (SELECT FROM pg_catalog.pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a
      WHERE c.oid = 'public.lessons'::regclass AND a.grantor <> 'postgres'::regrole)
     OR EXISTS (SELECT FROM pg_catalog.pg_attribute a WHERE a.attrelid = 'public.lessons'::regclass
       AND a.attnum > 0 AND NOT a.attisdropped AND a.attacl IS NOT NULL) THEN
    RAISE EXCEPTION 'Unexpected grantor/explicit column ACL drift; do not add CASCADE to bypass review.';
  END IF;
END;
$schema$;

ALTER TABLE public.user_access ENABLE ROW LEVEL SECURITY;
CREATE POLICY stage3_access_read_own ON public.user_access FOR SELECT TO authenticated
  USING (user_id = auth.uid());
-- Blocked users can read their own access state; they cannot edit it.
REVOKE ALL PRIVILEGES ON TABLE public.user_access FROM PUBLIC, anon, authenticated, service_role RESTRICT;
REVOKE ALL PRIVILEGES (user_id, role, status) ON TABLE public.user_access
  FROM PUBLIC, anon, authenticated, service_role RESTRICT;
GRANT SELECT (user_id, role, status) ON TABLE public.user_access TO authenticated, service_role;
-- Backend must authorize Admin and reject self/Admin targets BEFORE using this
-- server-only grant. BYPASSRLS does not bypass ACL; no role/user_id write allowed.
GRANT UPDATE (status) ON TABLE public.user_access TO service_role;

CREATE TABLE public.media_assets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_id text NOT NULL DEFAULT 'lesson-images' CHECK (bucket_id = 'lesson-images'),
  object_path text NOT NULL CHECK (length(object_path) BETWEEN 1 AND 512),
  file_name text NOT NULL CHECK (length(file_name) BETWEEN 1 AND 255),
  mime_type text NOT NULL CHECK (mime_type IN ('image/jpeg', 'image/png', 'image/webp')),
  size_bytes integer NOT NULL CHECK (size_bytes BETWEEN 1 AND 5242880),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (bucket_id, object_path)
);
ALTER TABLE public.media_assets ENABLE ROW LEVEL SECURITY;

-- Keep every original lesson column/value, PK and inbound FK.
-- Defaults make existing rows draft and description empty; NO automatic publish.
-- MVP: one managed illustration per lesson, selected from reusable Media Library.
ALTER TABLE public.lessons
  ADD COLUMN description text NOT NULL DEFAULT '',
  ADD COLUMN status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  ADD COLUMN cover_media_id uuid CONSTRAINT stage3_lessons_cover_media_fkey
    REFERENCES public.media_assets(id) ON DELETE RESTRICT;
CREATE INDEX stage3_lessons_status_order_idx ON public.lessons (status, order_index, id);
CREATE INDEX stage3_lessons_cover_media_idx ON public.lessons (cover_media_id) WHERE cover_media_id IS NOT NULL;

ALTER POLICY "Cho phép đọc danh sách bài học" ON public.lessons TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.user_access a
  WHERE a.user_id = auth.uid() AND a.status = 'active'
    AND (a.role = 'admin' OR lessons.status = 'published')
));

CREATE POLICY stage3_media_read_authorized ON public.media_assets FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.user_access a WHERE a.user_id = auth.uid() AND a.status = 'active'
    AND (a.role = 'admin' OR EXISTS (
      SELECT 1 FROM public.lessons l WHERE l.cover_media_id = media_assets.id AND l.status = 'published'
    ))
));

-- Only backend privileged operations may write. Even an Admin JWT has no direct
-- Data API write grant; backend must authorize actor before using service key.
REVOKE ALL PRIVILEGES ON TABLE public.lessons, public.media_assets
  FROM PUBLIC, anon, authenticated, service_role RESTRICT;
REVOKE ALL PRIVILEGES (id, title, topic, level, duration_minutes, order_index, thumbnail_url,
  video_url, content_markdown, is_locked_by_default, created_at, description, status, cover_media_id)
  ON TABLE public.lessons FROM PUBLIC, anon, authenticated, service_role RESTRICT;
REVOKE ALL PRIVILEGES (id, bucket_id, object_path, file_name, mime_type, size_bytes, created_by, created_at)
  ON TABLE public.media_assets FROM PUBLIC, anon, authenticated, service_role RESTRICT;

GRANT SELECT (id, title, topic, level, duration_minutes, order_index, thumbnail_url, video_url,
  content_markdown, is_locked_by_default, created_at, description, status, cover_media_id)
  ON TABLE public.lessons TO authenticated, service_role;
GRANT INSERT (title, topic, level, duration_minutes, order_index, content_markdown, description, status, cover_media_id),
      UPDATE (title, topic, level, duration_minutes, order_index, content_markdown, description, status, cover_media_id)
  ON TABLE public.lessons TO service_role;
-- No DELETE/TRUNCATE privilege on lessons: DELETE HTTP endpoint must UPDATE status=archived.
GRANT SELECT (id, bucket_id, object_path, file_name, mime_type, size_bytes, created_at)
  ON TABLE public.media_assets TO authenticated;
-- Backend reads mediaColumns only; created_by is INSERT-only, never returned.
GRANT SELECT (id, bucket_id, object_path, file_name, mime_type, size_bytes, created_at)
  ON TABLE public.media_assets TO service_role;
GRANT INSERT (id, bucket_id, object_path, file_name, mime_type, size_bytes, created_by)
  ON TABLE public.media_assets TO service_role;
GRANT DELETE ON TABLE public.media_assets TO service_role;
-- Media delete must remove metadata FIRST; FK RESTRICT blocks an in-use image.
-- Only after a successful metadata delete may backend remove that Storage object.

-- Separate narrow trigger: original on_auth_user_created/handle_new_user remains unchanged.
-- Same-kind triggers fire alphabetically: on_auth... then stage3... . Access only
-- depends on auth.users, not profiles/reminders. Any error aborts the whole signup.
CREATE FUNCTION public.stage3_create_user_access() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $function$
BEGIN
  IF TG_TABLE_SCHEMA <> 'auth' OR TG_TABLE_NAME <> 'users' OR TG_OP <> 'INSERT'
     OR TG_WHEN <> 'AFTER' OR TG_LEVEL <> 'ROW' THEN
    RAISE EXCEPTION 'Access provisioning helper is bound to AFTER INSERT ROW on auth.users only.';
  END IF;
  INSERT INTO public.user_access (user_id, role, status)
  VALUES (NEW.id, 'user', 'active')
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$function$;
REVOKE ALL PRIVILEGES ON FUNCTION public.stage3_create_user_access()
  FROM PUBLIC, anon, authenticated, service_role RESTRICT;
CREATE TRIGGER stage3_on_auth_user_created_access AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.stage3_create_user_access();

-- Explicitly reviewed provisioning of existing users. Never creates an Admin.
-- CREATE TRIGGER takes a table lock held until transaction ends; signup/backfill
-- interaction still needs a real Development signup test before deployment.
INSERT INTO public.user_access (user_id, role, status)
  SELECT id, 'user', 'active' FROM auth.users
  ON CONFLICT (user_id) DO NOTHING;

-- Exact privileges, including positive requirements and grant-option denial.
-- has_*_privilege includes PUBLIC and currently inherited role privileges.
DO $acl_contract$
DECLARE violation record;
BEGIN
  IF (SELECT count(*) FROM pg_catalog.pg_roles WHERE rolname IN ('anon','authenticated','service_role'))<>3
     OR EXISTS (SELECT FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.member
       WHERE r.rolname IN ('anon','authenticated'))
     OR EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname IN ('anon','authenticated')
       AND (rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication)) THEN
    RAISE EXCEPTION 'Core ACL role/INHERIT/SET contract changed; no automatic role repair.';
  END IF;
  IF NOT has_schema_privilege('authenticated','public','USAGE')
     OR NOT has_schema_privilege('authenticated','auth','USAGE')
     OR NOT has_function_privilege('authenticated','auth.uid()','EXECUTE')
     OR NOT has_schema_privilege('service_role','public','USAGE')
     OR NOT has_function_privilege('service_role','pg_catalog.gen_random_uuid()','EXECUTE')
     OR NOT has_function_privilege('service_role','pg_catalog.now()','EXECUTE')
     OR NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname='service_role' AND rolbypassrls) THEN
    RAISE EXCEPTION 'Core runtime schema/auth/default-function/service-role capability missing; no automatic GRANT.';
  END IF;
  FOR violation IN
    WITH acl_objects(object_name, all_columns, client_read, server_insert, server_update) AS (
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
    SELECT * FROM acl_checks WHERE expected IS DISTINCT FROM actual OR grantable IS DISTINCT FROM false
    ORDER BY role_name,object_name,column_name,privilege
  LOOP
    RAISE EXCEPTION 'Core ACL mismatch: role=%, object=%, column=%, privilege=%, expected=%, actual=%, grant_option=%',
      violation.role_name,violation.object_name,COALESCE(violation.column_name,'(table)'),
      violation.privilege,violation.expected,violation.actual,violation.grantable;
  END LOOP;
END;
$acl_contract$;

DO $postconditions$
BEGIN
  IF EXISTS (SELECT FROM public.user_access WHERE role <> 'user' OR status <> 'active') THEN
    RAISE EXCEPTION 'Unexpected access seed. This proposal must not create Admin/blocked rows.';
  END IF;
  IF EXISTS (SELECT FROM pg_catalog.pg_proc WHERE oid='public.stage3_create_user_access()'::regprocedure
       AND (NOT prosecdef OR proowner<>'postgres'::regrole OR proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']))
     OR EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname IN ('anon','authenticated','service_role')
       AND has_function_privilege(oid,'public.stage3_create_user_access()','EXECUTE'))
     OR NOT EXISTS (SELECT FROM pg_catalog.pg_trigger WHERE tgrelid='auth.users'::regclass
       AND tgname='stage3_on_auth_user_created_access' AND tgfoid='public.stage3_create_user_access()'::regprocedure
       AND tgtype=5 AND tgenabled='O' AND tgqual IS NULL) THEN
    RAISE EXCEPTION 'New signup provisioning helper/binding privileges differ from contract.';
  END IF;
  IF EXISTS (SELECT FROM auth.users u WHERE NOT EXISTS (SELECT FROM public.user_access a WHERE a.user_id=u.id)) THEN
    RAISE EXCEPTION 'Access backfill incomplete; rollback instead of skipping users.';
  END IF;
  IF current_setting('guitar.stage3_original_contract')::jsonb IS DISTINCT FROM jsonb_build_object(
    'signup_function', pg_get_functiondef('public.handle_new_user()'::regprocedure),
    'auth_triggers', (SELECT jsonb_agg(jsonb_build_array(t.tgname,t.tgenabled,pg_get_triggerdef(t.oid)) ORDER BY t.tgname)
      FROM pg_catalog.pg_trigger t WHERE t.tgrelid='auth.users'::regclass AND NOT t.tgisinternal
        AND t.tgname<>'stage3_on_auth_user_created_access'),
    'columns', (SELECT jsonb_agg(jsonb_build_array(a.attrelid,a.attnum,a.attname,a.atttypid,a.atttypmod,a.attnotnull,
      a.attidentity,a.attgenerated,pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attrelid,a.attnum)
      FROM pg_catalog.pg_attribute a LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
      WHERE a.attrelid IN ('public.lessons'::regclass,'public.profiles'::regclass,'public.reminders'::regclass)
        AND a.attnum>0 AND NOT a.attisdropped
        AND NOT (a.attrelid='public.lessons'::regclass AND a.attname IN ('description','status','cover_media_id'))),
    'keys', (SELECT jsonb_agg(to_jsonb(k) ORDER BY k.oid) FROM pg_catalog.pg_constraint k
      WHERE k.contype IN ('p','f') AND k.conname<>'stage3_lessons_cover_media_fkey'
        AND (k.conrelid='public.lessons'::regclass OR k.confrelid='public.lessons'::regclass))
  ) THEN
    RAISE EXCEPTION 'Original signup/columns/defaults/PK/FK changed unexpectedly; aborting transaction.';
  END IF;
END;
$postconditions$;

-- Do not enable a real role provider or upload endpoint until reviewed core,
-- private bucket and Stage 3 Storage policy are all applied AND integration tested.
-- ROLLBACK is intentional. Replacing it with COMMIT requires explicit approval.
ROLLBACK;

-- Portable, targeted Stage 3 preflight. Catalog only; no approval or writes.
-- Run identity probe separately; no Production/Development identity is inferred here.
BEGIN READ ONLY;
SET LOCAL statement_timeout = '30s';
SET LOCAL search_path = pg_catalog;
WITH
required(name) AS (VALUES ('auth.users'),('public.lessons'),('public.user_lesson_progress'),
  ('public.profiles'),('public.reminders'),('storage.objects'),('storage.buckets')),
lesson_columns AS (
  SELECT array_agg(a.attname::text||':'||format_type(a.atttypid,a.atttypmod) ORDER BY a.attnum) AS names
  FROM pg_attribute a WHERE a.attrelid=to_regclass('public.lessons') AND a.attnum>0 AND NOT a.attisdropped
),
checks(name,ok,reason) AS (
  SELECT 'base_tables',NOT EXISTS(SELECT FROM required WHERE to_regclass(name) IS NULL),
    'Require existing auth, lessons/progress, profiles/reminders and Storage base relations.'
  UNION ALL SELECT 'one_shot_absence',
    to_regclass('public.user_access') IS NULL AND to_regclass('public.media_assets') IS NULL
    AND to_regprocedure('public.stage3_create_user_access()') IS NULL
    AND NOT EXISTS(SELECT FROM pg_trigger WHERE tgrelid=to_regclass('auth.users') AND tgname='stage3_on_auth_user_created_access'),
    'New Stage 3 objects must be absent. Already-applied or partial state requires a separate delta, never a CREATE rerun.'
  UNION ALL SELECT 'original_lesson_columns',names=ARRAY[
    'id:uuid','title:text','topic:text','level:text','duration_minutes:integer','order_index:integer',
    'thumbnail_url:text','video_url:text','content_markdown:text','is_locked_by_default:boolean','created_at:timestamp with time zone'],
    'Exactly the original 11 columns and types. Updated Core adds only description/status/cover_media_id.' FROM lesson_columns
  UNION ALL SELECT 'lesson_owner_kind_rls',EXISTS(SELECT FROM pg_class WHERE oid=to_regclass('public.lessons')
    AND relkind='r' AND NOT relispartition AND relowner='postgres'::regrole AND relrowsecurity AND NOT relforcerowsecurity),
    'Require ordinary postgres-owned lesson table with enabled, non-FORCE RLS.'
  UNION ALL SELECT 'lesson_pk_progress_fk',
    EXISTS(SELECT FROM pg_constraint WHERE conrelid=to_regclass('public.lessons') AND contype='p' AND convalidated
      AND pg_get_constraintdef(oid)='PRIMARY KEY (id)')
    AND EXISTS(SELECT FROM pg_constraint k WHERE k.conrelid=to_regclass('public.user_lesson_progress')
      AND k.confrelid=to_regclass('public.lessons') AND k.contype='f' AND k.convalidated AND k.confdeltype='c'
      AND k.conkey=ARRAY[(SELECT attnum FROM pg_attribute WHERE attrelid=k.conrelid AND attname='lesson_id' AND NOT attisdropped)]::smallint[]
      AND k.confkey=ARRAY[(SELECT attnum FROM pg_attribute WHERE attrelid=k.confrelid AND attname='id' AND NOT attisdropped)]::smallint[]),
    'Preserve lessons(id) PK and progress.lesson_id FK ON DELETE CASCADE; archive lessons instead of deleting.'
  UNION ALL SELECT 'original_read_policy',
    (SELECT count(*) FROM pg_policy WHERE polrelid=to_regclass('public.lessons'))=1
    AND EXISTS(SELECT FROM pg_policy WHERE polrelid=to_regclass('public.lessons') AND polcmd='r' AND polpermissive
      AND polname='Cho phép đọc danh sách bài học' AND pg_get_expr(polqual,polrelid)='true' AND polwithcheck IS NULL
      AND polroles @> ARRAY['anon'::regrole::oid,'authenticated'::regrole::oid] AND cardinality(polroles)=2),
    'Expected single historical anon/authenticated read-true policy; Core replaces it, does not add a permissive bypass.'
  UNION ALL SELECT 'lesson_no_rewrites_triggers_inheritance',
    NOT EXISTS(SELECT FROM pg_trigger WHERE tgrelid=to_regclass('public.lessons') AND NOT tgisinternal)
    AND NOT EXISTS(SELECT FROM pg_rewrite WHERE ev_class=to_regclass('public.lessons'))
    AND NOT EXISTS(SELECT FROM pg_inherits WHERE inhrelid=to_regclass('public.lessons') OR inhparent=to_regclass('public.lessons')),
    'Unexpected lesson triggers/rules/partition routes require targeted review.'
  UNION ALL SELECT 'client_roles',
    (SELECT count(*) FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role'))=3
    AND NOT EXISTS(SELECT FROM pg_roles WHERE rolname IN ('anon','authenticated')
      AND (rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication))
    AND NOT EXISTS(SELECT FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.member WHERE r.rolname IN ('anon','authenticated'))
    AND EXISTS(SELECT FROM pg_roles WHERE rolname='service_role' AND rolbypassrls),
    'No outgoing client memberships/elevated client role. Service role bypasses RLS but still needs explicit column ACL.'
  UNION ALL SELECT 'lesson_acl_compatibility',
    NOT EXISTS(SELECT FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a
      WHERE c.oid=to_regclass('public.lessons') AND a.grantor<>'postgres'::regrole)
    AND NOT EXISTS(SELECT FROM pg_attribute WHERE attrelid=to_regclass('public.lessons') AND attnum>0 AND NOT attisdropped AND attacl IS NOT NULL),
    'Unexpected grantor or explicit old column ACL stops migration; never add CASCADE to bypass.'
  UNION ALL SELECT 'operator_schema_capabilities',
    current_user='postgres' AND has_schema_privilege(current_user,'public','CREATE')
    AND has_schema_privilege(current_user,'public','USAGE')
    AND has_schema_privilege(current_user,'auth','USAGE')
    AND has_table_privilege(current_user,to_regclass('auth.users'),'TRIGGER')
    AND has_column_privilege(current_user,to_regclass('auth.users'),'id','SELECT')
    AND has_column_privilege(current_user,to_regclass('auth.users'),'id','REFERENCES')
    AND has_table_privilege(current_user,to_regclass('public.lessons'),'MAINTAIN,UPDATE,DELETE,TRUNCATE')
    AND has_function_privilege(current_user,'pg_catalog.pg_control_system()','EXECUTE')
    AND has_language_privilege(current_user,'plpgsql','USAGE')
    AND has_schema_privilege('authenticated','public','USAGE')
    AND has_schema_privilege('authenticated','auth','USAGE')
    AND has_function_privilege('authenticated',to_regprocedure('auth.uid()'),'EXECUTE')
    AND has_schema_privilege('service_role','public','USAGE')
    AND NOT EXISTS(SELECT FROM pg_roles WHERE rolname IN ('anon','authenticated') AND has_schema_privilege(oid,'public','CREATE')),
    'Operator: public USAGE/CREATE, auth USAGE, plpgsql USAGE, Auth TRIGGER + SELECT(id)/REFERENCES(id), identity probe EXECUTE; explicit lesson LOCK accepts ANY ONE of MAINTAIN/UPDATE/DELETE/TRUNCATE. No Auth write/MAINTAIN grant needed: FK takes its lock implicitly. Runtime schema/auth.uid access must remain available.'
  UNION ALL SELECT 'signup_binding',
    (SELECT count(*) FROM pg_trigger WHERE tgrelid=to_regclass('auth.users') AND NOT tgisinternal)=1
    AND EXISTS(SELECT FROM pg_trigger WHERE tgrelid=to_regclass('auth.users') AND NOT tgisinternal
      AND tgname='on_auth_user_created' AND tgfoid=to_regprocedure('public.handle_new_user()')
      AND tgtype=5 AND tgenabled IN ('O','A') AND tgqual IS NULL)
    AND EXISTS(SELECT FROM pg_proc WHERE oid=to_regprocedure('public.handle_new_user()')
      AND prosecdef AND proowner='postgres'::regrole AND prorettype='trigger'::regtype),
    'Expected existing AFTER INSERT ROW signup trigger; inspect its reported source for profile/reminder defaults.'
)
SELECT jsonb_build_object(
  'scope','Targeted Core technical prerequisites only; no migration authorization, source approval or real-JWT safety proof.',
  'identity',jsonb_build_object('database',current_database(),'operator',current_user,
    'version_num',current_setting('server_version_num'),'read_only',current_setting('transaction_read_only')),
  'technical_status',CASE WHEN bool_and(COALESCE(ok,false)) THEN 'PASS' ELSE 'FAIL' END,
  'checks',jsonb_agg(jsonb_build_object('check',name,'status',CASE WHEN COALESCE(ok,false) THEN 'PASS' ELSE 'FAIL' END,'reason',reason) ORDER BY name),
  'signup_function',(SELECT jsonb_build_object('definition',pg_get_functiondef(oid),'owner',pg_get_userbyid(proowner),
    'settings',proconfig,'acl',proacl) FROM pg_proc WHERE oid=to_regprocedure('public.handle_new_user()')),
  'signup_triggers',(SELECT jsonb_agg(jsonb_build_object('definition',pg_get_triggerdef(oid),'enabled',tgenabled))
    FROM pg_trigger WHERE tgrelid=to_regclass('auth.users') AND NOT tgisinternal),
  'constraints',(SELECT jsonb_agg(jsonb_build_object('table',conrelid::regclass::text,'definition',pg_get_constraintdef(oid),'validated',convalidated))
    FROM pg_constraint WHERE conrelid IN (SELECT to_regclass(name) FROM required) OR confrelid=to_regclass('public.lessons')),
  'manual_required',jsonb_build_array('Confirm target ref/environment and exact identity/version',
    'Operator CREATE public / TRIGGER auth.users / language and schema privileges',
    'Review signup source/defaults and any known dependent application view',
    'Approve existing lessons becoming draft and access backfill user/active',
    'Private bucket + Storage overlap review separately; real JWT Admin/A/B/blocked tests after application')
) AS stage3_preflight FROM checks;
ROLLBACK;

-- SELECT ONLY. Confirm Development tegpwgotenoqisbwigqv in Dashboard.
-- Metadata and aggregate counts only; no application RPC or approval.
WITH targets AS (
 SELECT c.*,n.nspname FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='public' AND c.relname IN ('user_lesson_progress','practice_sessions','learning_sync_operations')
), roles AS (
 SELECT * FROM pg_catalog.pg_roles WHERE rolname IN ('anon','authenticated','service_role')
), duplicates AS (
 SELECT count(*)::bigint sessions FROM public.practice_sessions p WHERE duration_seconds=0 AND user_id IS NOT NULL
 AND (to_jsonb(p)->>'completed_at') IS NULL
 GROUP BY user_id HAVING count(*)>1
)
SELECT jsonb_build_object(
 'scope','Metadata + aggregate duplicate counts only. PASS does not authorize deployment.',
 'database',current_database(),'operator',current_user,'version',current_setting('server_version_num'),
 'system_identifier',(SELECT system_identifier::text FROM pg_catalog.pg_control_system()),
 'encoding',current_setting('server_encoding'),'client_encoding',current_setting('client_encoding'),
 'replication_role',current_setting('session_replication_role'),
 'columns',(SELECT jsonb_agg(jsonb_build_object('table',t.relname,'column',a.attname,'type',format_type(a.atttypid,a.atttypmod),
   'nullable',NOT a.attnotnull,'default',pg_get_expr(d.adbin,d.adrelid),'identity',a.attidentity,'generated',a.attgenerated,'raw_acl',a.attacl)
   ORDER BY t.relname,a.attnum) FROM targets t JOIN pg_catalog.pg_attribute a ON a.attrelid=t.oid AND a.attnum>0 AND NOT a.attisdropped
   LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid=t.oid AND d.adnum=a.attnum),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('table',t.relname,'name',k.conname,'type',k.contype,'validated',k.convalidated,
   'definition',pg_get_constraintdef(k.oid))) FROM targets t JOIN pg_catalog.pg_constraint k ON k.conrelid=t.oid OR k.confrelid=t.oid),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('table',t.relname,'name',c.relname,'unique',i.indisunique,'valid',i.indisvalid,
   'ready',i.indisready,'predicate',pg_get_expr(i.indpred,i.indrelid),'definition',pg_get_indexdef(i.indexrelid)))
   FROM targets t JOIN pg_catalog.pg_index i ON i.indrelid=t.oid JOIN pg_catalog.pg_class c ON c.oid=i.indexrelid),
 'tables_rls',(SELECT jsonb_agg(jsonb_build_object('table',relname,'owner',pg_get_userbyid(relowner),'kind',relkind,
   'rls_enabled',relrowsecurity,'rls_forced',relforcerowsecurity,'partition',relispartition,'raw_acl',relacl)) FROM targets),
 'policies',(SELECT jsonb_agg(to_jsonb(p)) FROM pg_catalog.pg_policies p WHERE schemaname='public'
   AND tablename IN ('user_lesson_progress','practice_sessions','learning_sync_operations')),
 'effective_table_privileges',(SELECT jsonb_agg(jsonb_build_object('role',r.rolname,'table',t.relname,'privilege',v,
   'effective',has_table_privilege(r.oid,t.oid,v),'schema_usage',has_schema_privilege(r.oid,t.relnamespace,'USAGE')))
   FROM targets t CROSS JOIN roles r CROSS JOIN unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER','MAINTAIN']) v),
 'effective_column_privileges',(SELECT jsonb_agg(jsonb_build_object('role',r.rolname,'table',t.relname,'column',a.attname,'privilege',v,
   'effective',has_column_privilege(r.oid,t.oid,a.attnum,v))) FROM targets t CROSS JOIN roles r
   JOIN pg_catalog.pg_attribute a ON a.attrelid=t.oid AND a.attnum>0 AND NOT a.attisdropped
   CROSS JOIN unnest(ARRAY['SELECT','INSERT','UPDATE','REFERENCES']) v),
 'role_attributes',(SELECT jsonb_agg(jsonb_build_object('role',rolname,'inherit',rolinherit,'superuser',rolsuper,'bypass_rls',rolbypassrls)) FROM roles),
 'outgoing_memberships',(SELECT jsonb_agg(jsonb_build_object('member',pg_get_userbyid(m.member),'role',pg_get_userbyid(m.roleid),
   'inherit_option',m.inherit_option,'set_option',m.set_option)) FROM pg_catalog.pg_auth_members m WHERE m.member IN (SELECT oid FROM roles)),
 'active_practice_duplicates',jsonb_build_object('status',CASE WHEN EXISTS(SELECT 1 FROM duplicates) THEN 'FAIL' ELSE 'PASS' END,
   'reason','Zero-duration rows become unfinished after adding completed_at NULL; no automatic repair.',
   'conflicting_users',(SELECT count(*) FROM duplicates),'conflicting_sessions',(SELECT COALESCE(sum(sessions),0) FROM duplicates)),
 'compatibility_targets',jsonb_build_object(
   'current_step_present',EXISTS(SELECT 1 FROM pg_catalog.pg_attribute WHERE attrelid='public.user_lesson_progress'::regclass AND attname='current_step' AND NOT attisdropped),
   'practice_config_present',EXISTS(SELECT 1 FROM pg_catalog.pg_attribute WHERE attrelid='public.practice_sessions'::regclass AND attname='practice_config' AND NOT attisdropped),
   'active_practice_index_present',to_regclass('public.mvp_one_active_practice') IS NOT NULL,
   'expected_current_step','integer NOT NULL DEFAULT 0 CHECK(current_step>=0)',
   'expected_practice_config','jsonb NULL, no default; NULL or object',
   'expected_new_index','UNIQUE(user_id) WHERE duration_seconds=0 AND completed_at IS NULL AND user_id IS NOT NULL'),
 'stage51_content_present',EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='lessons' AND column_name='content' AND udt_name='jsonb'),
 'stage54_rpc_present',to_regprocedure('public.stage54_progress(uuid,text,jsonb)') IS NOT NULL
) AS stage54_progress_metadata;

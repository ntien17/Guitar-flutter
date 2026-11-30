-- READ ONLY. Development tegpwgotenoqisbwigqv. Does NOT invoke the RPC.
BEGIN TRANSACTION READ ONLY;
WITH tables AS (
  SELECT c.* FROM pg_catalog.pg_class c WHERE c.oid IN (
    to_regclass('public.user_lesson_progress'),to_regclass('public.practice_sessions'))
), rpc AS (
  SELECT p.*,pg_get_userbyid(p.proowner) owner_name,
    md5(btrim(regexp_replace(p.prosrc,'[[:space:]]+',' ','g'))) body_hash
  FROM pg_catalog.pg_proc p WHERE p.oid=to_regprocedure('public.stage54_progress(uuid,text,jsonb)')
), idx AS (
  SELECT i.*,pg_get_indexdef(i.indexrelid) definition,
    regexp_replace(pg_get_expr(i.indpred,i.indrelid),'[[:space:]()]','','g') predicate
  FROM pg_catalog.pg_index i WHERE i.indexrelid=to_regclass('public.mvp_one_active_practice')
), policies AS (
  SELECT p.*,c.relname,
    regexp_replace(replace(pg_get_expr(p.polqual,p.polrelid),'public.',''),'[[:space:]()]','','g') norm,
    regexp_replace(pg_get_expr(p.polwithcheck,p.polrelid),'[[:space:]()]','','g') check_norm
  FROM pg_catalog.pg_policy p JOIN tables c ON c.oid=p.polrelid
), checks AS (
 SELECT 'identity' name,
   current_database()='postgres' AND current_user='postgres'
   AND (SELECT system_identifier::text FROM pg_catalog.pg_control_system())='7692130048193495360'
   AND current_setting('server_version_num')='170011'
   AND current_setting('server_encoding')='UTF8' AND current_setting('client_encoding')='UTF8'
   AND current_setting('session_replication_role')='origin' ok,
   jsonb_build_object('project_ref_manual','tegpwgotenoqisbwigqv','database',current_database(),'operator',current_user) details
 UNION ALL SELECT 'index_definition',EXISTS(SELECT 1 FROM idx WHERE indisunique AND indisvalid AND indisready
   AND indrelid=to_regclass('public.practice_sessions') AND indnkeyatts=1 AND indnatts=1 AND indexprs IS NULL
   AND indkey[0]=(SELECT attnum FROM pg_catalog.pg_attribute WHERE attrelid=indrelid AND attname='user_id')
   AND predicate='duration_seconds=0ANDcompleted_atISNULLANDuser_idISNOTNULL'),
   (SELECT jsonb_agg(jsonb_build_object('definition',definition,'valid',indisvalid,'predicate',predicate)) FROM idx)
 UNION ALL SELECT 'rpc_definition',EXISTS(SELECT 1 FROM rpc WHERE prosecdef AND owner_name='postgres'
   AND proconfig=ARRAY['search_path=pg_catalog'] AND prorettype='jsonb'::regtype AND prolang=(SELECT oid FROM pg_catalog.pg_language WHERE lanname='plpgsql')
   AND proargnames=ARRAY['p_user_id','p_action','p_payload']
   AND body_hash='2f5ea228f34a0b6fbe9ed9e1aae67cee'),
   (SELECT jsonb_agg(jsonb_build_object('owner',owner_name,'security_definer',prosecdef,'settings',proconfig,'normalized_body_md5',body_hash)) FROM rpc)
 UNION ALL SELECT 'rpc_execute',EXISTS(SELECT 1 FROM rpc WHERE
   has_function_privilege('service_role',oid,'EXECUTE') AND NOT has_function_privilege('anon',oid,'EXECUTE')
   AND NOT has_function_privilege('authenticated',oid,'EXECUTE')
   AND NOT EXISTS(SELECT 1 FROM aclexplode(COALESCE(proacl,acldefault('f',proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE')),
   (SELECT jsonb_agg(jsonb_build_object('acl',proacl)) FROM rpc)
 UNION ALL SELECT 'effective_acl', (SELECT count(*)=2 AND bool_and(
   has_table_privilege('authenticated',oid,'SELECT') AND has_table_privilege('service_role',oid,'SELECT')
   AND has_table_privilege('service_role',oid,'INSERT') AND has_table_privilege('service_role',oid,'UPDATE')
   AND NOT has_table_privilege('authenticated',oid,'INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN')
   AND NOT has_any_column_privilege('authenticated',oid,'INSERT,UPDATE,REFERENCES')
   AND NOT has_table_privilege('anon',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN')
   AND NOT has_any_column_privilege('anon',oid,'SELECT,INSERT,UPDATE,REFERENCES')) FROM tables),
   (SELECT jsonb_agg(jsonb_build_object('table',relname,'table_acl',relacl,'column_acl',
     (SELECT jsonb_agg(jsonb_build_object('column',attname,'acl',attacl)) FROM pg_catalog.pg_attribute WHERE attrelid=t.oid AND attnum>0 AND NOT attisdropped AND attacl IS NOT NULL))) FROM tables t)
 UNION ALL SELECT 'rls_and_policies',(SELECT count(*)=2 AND bool_and(relrowsecurity AND NOT relforcerowsecurity AND relowner='postgres'::regrole) FROM tables)
   AND (SELECT count(*)=4 FROM policies)
   AND (SELECT count(*)=2 FROM policies WHERE polcmd='*' AND polpermissive AND polroles=ARRAY['authenticated'::regrole::oid]
     AND norm='auth.uid=user_id' AND check_norm='auth.uid=user_id')
   AND (SELECT count(*)=2 FROM policies WHERE polcmd='r' AND NOT polpermissive AND polroles=ARRAY['authenticated'::regrole::oid]
     AND norm=$predicate$user_id=auth.uidANDEXISTSSELECT1FROMuser_accessaWHEREa.user_id=auth.uidANDa.status='active'::text$predicate$),
   (SELECT jsonb_agg(jsonb_build_object('table',relname,'name',polname,'permissive',polpermissive,'command',polcmd,'using',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid))) FROM policies)
 UNION ALL SELECT 'journal',EXISTS(SELECT 1 FROM pg_catalog.pg_class c WHERE c.oid=to_regclass('public.learning_sync_operations')
   AND c.relrowsecurity AND c.relowner='postgres'::regrole
   AND NOT has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
   AND NOT has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
   AND NOT has_table_privilege('service_role',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
   AND NOT has_any_column_privilege('anon',c.oid,'SELECT,INSERT,UPDATE')
   AND NOT has_any_column_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE')
   AND NOT has_any_column_privilege('service_role',c.oid,'SELECT,INSERT,UPDATE')),NULL::jsonb
)
SELECT jsonb_build_object('all_pass',bool_and(COALESCE(ok,false)),
 'checks',jsonb_agg(jsonb_build_object('check',name,'status',CASE WHEN ok THEN 'PASS' ELSE 'FAIL' END,'details',details) ORDER BY name)) AS stage55_postconditions FROM checks;
ROLLBACK;

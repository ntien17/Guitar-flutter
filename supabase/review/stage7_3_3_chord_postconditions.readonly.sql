-- After a separately approved schema migration only; never invokes the RPC.
-- Missing relation/function => STOP and inspect outcome; do not auto-rerun DDL.
-- Run before any import/application writes. All statements are read-only.
BEGIN READ ONLY;
WITH expected(table_name,column_name,type_name,default_expr) AS (VALUES
 ('chord_voicings','id','uuid','gen_random_uuid()'),
 ('chord_voicings','chord_id','uuid',NULL),
 ('chord_voicings','frets','integer[]',NULL),
 ('chord_voicings','fingers','integer[]',NULL),
 ('chord_voicings','barres','jsonb','''[]''::jsonb'),
 ('chord_voicings','base_fret','integer',NULL),
 ('chord_voicings','difficulty','text',NULL),
 ('chord_voicings','position','integer','0'),
 ('chord_voicings','is_default','boolean','false'),
 ('chord_voicings','notes','text','''''::text'),
 ('chord_aliases','alias','text',NULL),
 ('chord_aliases','chord_id','uuid',NULL)
), tables AS (
 SELECT oid,relname,relowner,relrowsecurity,relforcerowsecurity,relacl FROM pg_class WHERE oid IN ('public.chord_voicings'::regclass,'public.chord_aliases'::regclass)
), func AS (
 SELECT * FROM pg_proc WHERE oid='public.stage70_save_voicing(uuid,uuid,jsonb)'::regprocedure
), acl AS (
 SELECT r.rolname,t.relname,
 has_table_privilege(r.oid,t.oid,'SELECT') can_select,
 has_table_privilege(r.oid,t.oid,'INSERT') can_insert,
 has_table_privilege(r.oid,t.oid,'UPDATE') can_update,
 has_table_privilege(r.oid,t.oid,'DELETE') can_delete,
 has_table_privilege(r.oid,t.oid,'TRUNCATE,REFERENCES,TRIGGER') other_table_privileges,
 has_any_column_privilege(r.oid,t.oid,'SELECT') any_column_select,
 has_any_column_privilege(r.oid,t.oid,'INSERT,UPDATE,REFERENCES') column_write,
 has_table_privilege(r.oid,t.oid,'SELECT WITH GRANT OPTION') can_grant_select
 FROM pg_roles r CROSS JOIN tables t WHERE r.rolname IN ('anon','authenticated','service_role')
), checks(name,ok) AS (VALUES
 ('development_session',current_database()='postgres' AND current_user='postgres' AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND current_setting('server_encoding')='UTF8' AND current_setting('client_encoding')='UTF8' AND current_setting('session_replication_role')='origin'),
 ('seven_chords_snapshot',(SELECT count(*)=7 AND md5(jsonb_agg(to_jsonb(c) ORDER BY id)::text)='b61e3c116c86478c2c89e4ee7510e2bc' FROM public.chords c)),
 ('legacy_pk_unique_rls',EXISTS(SELECT 1 FROM pg_class WHERE oid='public.chords'::regclass AND relrowsecurity) AND EXISTS(SELECT 1 FROM pg_constraint c JOIN pg_attribute a ON a.attrelid=c.conrelid AND a.attname='id' WHERE c.conrelid='public.chords'::regclass AND c.contype='p' AND c.conkey=ARRAY[a.attnum]) AND EXISTS(SELECT 1 FROM pg_constraint c JOIN pg_attribute a ON a.attrelid=c.conrelid AND a.attname='name' WHERE c.conrelid='public.chords'::regclass AND c.contype='u' AND c.conkey=ARRAY[a.attnum])),
 ('column_contract',(SELECT count(*)=12 FROM pg_attribute a JOIN tables t ON t.oid=a.attrelid WHERE a.attnum>0 AND NOT a.attisdropped) AND NOT EXISTS(SELECT 1 FROM expected e WHERE NOT EXISTS(SELECT 1 FROM pg_attribute a JOIN tables t ON t.oid=a.attrelid LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE t.relname=e.table_name AND a.attname=e.column_name AND a.attnum>0 AND NOT a.attisdropped AND a.attnotnull AND format_type(a.atttypid,a.atttypmod)=e.type_name AND replace(replace(pg_get_expr(d.adbin,d.adrelid),'pg_catalog.',''),'public.','') IS NOT DISTINCT FROM e.default_expr))),
 ('constraints_exact',(SELECT md5(jsonb_agg(jsonb_build_object('table',t.relname,'name',c.conname,'validated',c.convalidated,'definition',replace(pg_get_constraintdef(c.oid),'public.','')) ORDER BY t.relname,c.conname)::text)='565df348440a716f9be16ceff6483828' FROM pg_constraint c JOIN tables t ON t.oid=c.conrelid)),
 ('one_default_index',EXISTS(SELECT 1 FROM pg_index WHERE indexrelid=to_regclass('public.stage70_one_default_voicing') AND indrelid='public.chord_voicings'::regclass AND indisvalid AND indisready AND indisunique AND indnkeyatts=1 AND pg_get_indexdef(indexrelid,1,true)='chord_id' AND pg_get_expr(indpred,indrelid)='is_default')),
 ('lookup_index',EXISTS(SELECT 1 FROM pg_index WHERE indexrelid=to_regclass('public.stage70_voicing_chord') AND indrelid='public.chord_voicings'::regclass AND indisvalid AND indisready AND NOT indisunique AND indnkeyatts=2 AND indnatts=2 AND indkey[0]=(SELECT attnum FROM pg_attribute WHERE attrelid='public.chord_voicings'::regclass AND attname='chord_id') AND indkey[1]=(SELECT attnum FROM pg_attribute WHERE attrelid='public.chord_voicings'::regclass AND attname='position') AND indpred IS NULL)),
 ('new_table_owner_rls',(SELECT count(*)=2 AND bool_and(pg_get_userbyid(relowner)='postgres' AND relrowsecurity AND NOT relforcerowsecurity) FROM tables)),
 ('active_policy_exact',(SELECT count(*)=2 AND bool_and(p.polname='stage70_active_read' AND p.polcmd='r' AND p.polpermissive AND p.polroles=ARRAY[(SELECT oid FROM pg_roles WHERE rolname='authenticated')] AND p.polwithcheck IS NULL AND md5(replace(regexp_replace(pg_get_expr(p.polqual,p.polrelid),'[[:space:]]','','g'),'public.',''))='d6afe5cf7e1288f42e9e3a0f9b70ab61') FROM pg_policy p JOIN tables t ON t.oid=p.polrelid)),
 ('client_roles',((SELECT count(*)=2 FROM pg_roles WHERE rolname IN ('anon','authenticated') AND NOT rolsuper AND NOT rolbypassrls) AND NOT EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.member WHERE r.rolname IN ('anon','authenticated')))),
 ('client_effective_acl',(SELECT count(*)=4 AND bool_and(NOT can_insert AND NOT can_update AND NOT can_delete AND NOT other_table_privileges AND NOT column_write AND NOT can_grant_select AND CASE WHEN rolname='authenticated' THEN can_select AND any_column_select ELSE NOT can_select AND NOT any_column_select END) FROM acl WHERE rolname IN ('anon','authenticated'))),
 ('service_required_dml',(SELECT count(*)=2 AND bool_and(can_select AND can_insert AND can_update AND can_delete) FROM acl WHERE rolname='service_role') AND EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role' AND rolbypassrls)),
 ('table_grantees_known',NOT EXISTS(SELECT 1 FROM tables t CROSS JOIN LATERAL aclexplode(COALESCE(t.relacl,acldefault('r',t.relowner))) a WHERE a.grantee NOT IN (SELECT oid FROM pg_roles WHERE rolname IN ('postgres','authenticated','service_role')))),
 ('rpc_definition',(SELECT count(*)=1 AND bool_and(pg_get_userbyid(proowner)='postgres' AND NOT prosecdef AND prokind='f' AND provolatile='v' AND prorettype='jsonb'::regtype AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(prosrc)='8a4a71a31052131b846975a5adfa9601') FROM func) AND (SELECT count(*)=1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='stage70_save_voicing')),
 ('rpc_execute',NOT has_function_privilege('anon','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE') AND NOT has_function_privilege('authenticated','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE') AND has_function_privilege('service_role','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE') AND NOT EXISTS(SELECT 1 FROM func f CROSS JOIN LATERAL aclexplode(COALESCE(f.proacl,acldefault('f',f.proowner))) a WHERE a.grantee NOT IN (SELECT oid FROM pg_roles WHERE rolname IN ('postgres','service_role')))),
 ('policy_read_dependencies',has_schema_privilege('authenticated','public','USAGE') AND has_function_privilege('authenticated','auth.uid()','EXECUTE') AND has_column_privilege('authenticated','public.user_access','user_id','SELECT') AND has_column_privilege('authenticated','public.user_access','status','SELECT')),
 ('no_import_or_intervening_writes',(SELECT count(*)=0 FROM public.chord_voicings) AND (SELECT count(*)=0 FROM public.chord_aliases))
)
SELECT jsonb_build_object(
 'project_ref_operator_asserted','tegpwgotenoqisbwigqv',
 'read_only',current_setting('transaction_read_only'),
 'checks',(SELECT jsonb_agg(jsonb_build_object('check',name,'status',CASE WHEN ok IS TRUE THEN 'PASS' ELSE 'FAIL' END)) FROM checks),
 'all_pass',(SELECT bool_and(ok IS TRUE) FROM checks),
 'chord_snapshot_md5',(SELECT md5(jsonb_agg(to_jsonb(c) ORDER BY id)::text) FROM public.chords c),
 'effective_acl',(SELECT jsonb_agg(to_jsonb(a)) FROM acl a),
 'new_table_acl',(SELECT jsonb_agg(jsonb_build_object('table',relname,'owner',pg_get_userbyid(relowner),'acl',relacl,'rls',relrowsecurity)) FROM tables),
 'rpc',(SELECT jsonb_build_object('definition',pg_get_functiondef(oid),'acl',proacl,'body_md5',md5(prosrc)) FROM func),
 'legacy_acl_policies_to_compare',jsonb_build_object('acl',(SELECT relacl FROM pg_class WHERE oid='public.chords'::regclass),'policies',(SELECT jsonb_agg(to_jsonb(p)) FROM pg_policies p WHERE schemaname='public' AND tablename='chords')),
 'default_acl_to_compare',(SELECT jsonb_agg(to_jsonb(d)) FROM pg_default_acl d WHERE defaclrole=(SELECT oid FROM pg_roles WHERE rolname=current_user)),
 'scope','Compare legacy ACL/policies with preflight. FAIL/ERROR means STOP; no automatic repair/retry/deletion. Existing application writes may invalidate the empty-table or seven-row snapshot checks.'
) AS stage733_chord_postconditions;
ROLLBACK;

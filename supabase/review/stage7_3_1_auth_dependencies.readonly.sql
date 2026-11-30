-- READONLY ONLY. Select/run a numbered SELECT individually to isolate a flag.
-- The final summary repeats all flags so one JSON result can be returned.
-- No role switches, JWT settings, grants, policy changes or user-row reads.
BEGIN READ ONLY;
-- 1. Required for querying the public chord API relations.
SELECT 'authenticated_public_usage' AS subcondition,
 has_schema_privilege('authenticated','public','USAGE') AS allowed;
-- 2. Informational for a stored policy; direct auth.uid() lookup differs.
SELECT 'authenticated_auth_usage' AS subcondition,
 has_schema_privilege('authenticated','auth','USAGE') AS allowed;
-- 3. Required when a stored expression invokes auth.uid by resolved OID.
SELECT 'authenticated_uid_execute' AS subcondition,
 has_function_privilege('authenticated','auth.uid()','EXECUTE') AS allowed;
-- 4. Informational: false is valid when the two needed columns are readable.
SELECT 'authenticated_user_access_table_select' AS subcondition,
 has_table_privilege('authenticated','public.user_access','SELECT') AS allowed;
-- 5. Required column referenced by stage70_active_read and owner policy.
SELECT 'authenticated_user_id_select' AS subcondition,
 has_column_privilege('authenticated','public.user_access','user_id','SELECT') AS allowed;
-- 6. Required column referenced by stage70_active_read.
SELECT 'authenticated_status_select' AS subcondition,
 has_column_privilege('authenticated','public.user_access','status','SELECT') AS allowed;
-- 7. Not required by chord SELECT policy; reported for Stage3 comparison only.
SELECT 'authenticated_role_select' AS subcondition,
 has_column_privilege('authenticated','public.user_access','role','SELECT') AS allowed;
-- 8. Combined catalog report. Returns metadata, no Auth/user_access rows.
WITH RECURSIVE inherited(roleid,path) AS (
 SELECT oid,ARRAY[oid] FROM pg_roles WHERE rolname='authenticated'
 UNION ALL SELECT m.roleid,i.path||m.roleid FROM inherited i JOIN pg_auth_members m ON m.member=i.roleid WHERE NOT m.roleid=ANY(i.path)
), flags AS (
 SELECT has_schema_privilege('authenticated','public','USAGE') public_usage,
 has_schema_privilege('authenticated','auth','USAGE') auth_usage,
 has_function_privilege('authenticated','auth.uid()','EXECUTE') uid_execute,
 has_table_privilege('authenticated','public.user_access','SELECT') table_select,
 has_column_privilege('authenticated','public.user_access','user_id','SELECT') user_id_select,
 has_column_privilege('authenticated','public.user_access','status','SELECT') status_select,
 has_column_privilege('authenticated','public.user_access','role','SELECT') role_select
)
SELECT jsonb_build_object(
 'database',current_database(),'operator',current_user,'read_only',current_setting('transaction_read_only'),
 'flags',to_jsonb(f),
 'old_predicate',f.public_usage AND f.auth_usage AND f.uid_execute AND f.table_select,
 'required_policy_acl',f.public_usage AND f.uid_execute AND f.user_id_select AND f.status_select,
 'operator_auth_usage',has_schema_privilege(current_user,'auth','USAGE'),
 'relations',(SELECT jsonb_agg(jsonb_build_object('name',c.oid::regclass::text,'owner',pg_get_userbyid(c.relowner),'rls_enabled',c.relrowsecurity,'rls_forced',c.relforcerowsecurity,'acl',c.relacl)) FROM pg_class c WHERE c.oid IN (to_regclass('public.user_access'),to_regclass('public.chord_voicings'),to_regclass('public.chord_aliases'))),
 'column_acl',(SELECT jsonb_agg(jsonb_build_object('name',attname,'raw_acl',attacl,'effective_select',has_column_privilege('authenticated',attrelid,attnum,'SELECT'))) FROM pg_attribute WHERE attrelid='public.user_access'::regclass AND attnum>0 AND NOT attisdropped),
 'policies',(SELECT jsonb_agg(jsonb_build_object('table',p.polrelid::regclass::text,'name',p.polname,'command',p.polcmd,'permissive',p.polpermissive,'roles',(SELECT jsonb_agg(CASE WHEN role_oid=0 THEN 'PUBLIC' ELSE pg_get_userbyid(role_oid) END) FROM unnest(p.polroles) r(role_oid)),'using',pg_get_expr(p.polqual,p.polrelid),'with_check',pg_get_expr(p.polwithcheck,p.polrelid))) FROM pg_policy p WHERE p.polrelid IN (to_regclass('public.user_access'),to_regclass('public.chord_voicings'),to_regclass('public.chord_aliases'))),
 'policy_dependencies',(SELECT jsonb_agg(jsonb_build_object('policy',p.polname,'reference_kind',d.refclassid::regclass::text,'object_oid',d.refobjid,'column_number',d.refobjsubid,'description',pg_describe_object(d.refclassid,d.refobjid,d.refobjsubid))) FROM pg_policy p JOIN pg_depend d ON d.classid='pg_policy'::regclass AND d.objid=p.oid WHERE p.polrelid IN (to_regclass('public.user_access'),to_regclass('public.chord_voicings'),to_regclass('public.chord_aliases'))),
 'uid_function',(SELECT jsonb_build_object('identity',p.oid::regprocedure::text,'owner',pg_get_userbyid(p.proowner),'security_definer',p.prosecdef,'settings',p.proconfig,'acl',p.proacl,'definition',pg_get_functiondef(p.oid)) FROM pg_proc p WHERE p.oid='auth.uid()'::regprocedure),
 'role_paths',(SELECT jsonb_agg(jsonb_build_object('role',r.rolname,'path',i.path,'privileges_inherited',pg_has_role('authenticated',r.oid,'USAGE'),'inherit',r.rolinherit,'superuser',r.rolsuper,'bypass_rls',r.rolbypassrls)) FROM inherited i JOIN pg_roles r ON r.oid=i.roleid),
 'scope','ACL true is not proof of row visibility. Review user_access owner SELECT policy/dependencies; no privilege repair is authorized.'
) AS stage731_auth_dependencies FROM flags f;
ROLLBACK;

-- Run immediately before any separately approved execution, on Development.
-- project_ref is an OPERATOR assertion; PostgreSQL cannot identify Dashboard ref.
BEGIN READ ONLY;
WITH expected(column_name,type_name) AS (VALUES
 ('id','uuid'),('name','text'),('level','text'),('positions','integer[]'),('fingers','integer[]'),('base_fret','integer')
), checks(name,ok) AS (
 VALUES
 ('session',current_database()='postgres' AND current_user='postgres' AND session_user='postgres' AND current_setting('server_encoding')='UTF8' AND current_setting('client_encoding')='UTF8' AND current_setting('session_replication_role')='origin'),
 ('pg17',current_setting('server_version_num')::int BETWEEN 170000 AND 179999),
 ('prerequisites',to_regclass('public.chords') IS NOT NULL AND to_regclass('public.user_access') IS NOT NULL AND to_regprocedure('auth.uid()') IS NOT NULL AND to_regprocedure('pg_catalog.gen_random_uuid()') IS NOT NULL),
 ('chord_columns',NOT EXISTS(SELECT 1 FROM expected e WHERE NOT EXISTS(SELECT 1 FROM pg_attribute a WHERE a.attrelid=to_regclass('public.chords') AND a.attname=e.column_name AND NOT a.attisdropped AND format_type(a.atttypid,a.atttypmod)=e.type_name))),
 ('user_access_columns',EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid=to_regclass('public.user_access') AND attname='user_id' AND atttypid='uuid'::regtype AND NOT attisdropped) AND EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid=to_regclass('public.user_access') AND attname='status' AND atttypid='text'::regtype AND NOT attisdropped)),
 ('pk_unique',EXISTS(SELECT 1 FROM pg_constraint c JOIN pg_attribute a ON a.attrelid=c.conrelid AND a.attname='id' WHERE c.conrelid=to_regclass('public.chords') AND c.contype='p' AND c.conkey=ARRAY[a.attnum]) AND EXISTS(SELECT 1 FROM pg_constraint c JOIN pg_attribute a ON a.attrelid=c.conrelid AND a.attname='name' WHERE c.conrelid=to_regclass('public.chords') AND c.contype='u' AND c.conkey=ARRAY[a.attnum])),
 ('chords_rls',EXISTS(SELECT 1 FROM pg_class WHERE oid=to_regclass('public.chords') AND relrowsecurity)),
 ('new_objects_absent',to_regclass('public.chord_voicings') IS NULL AND to_regclass('public.chord_aliases') IS NULL AND to_regclass('public.stage70_one_default_voicing') IS NULL AND to_regclass('public.stage70_voicing_chord') IS NULL AND NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='stage70_save_voicing')),
 ('migration_privileges',has_schema_privilege(current_user,'public','CREATE') AND has_table_privilege(current_user,'public.chords','REFERENCES') AND has_table_privilege(current_user,'public.chords','SELECT WITH GRANT OPTION') AND has_table_privilege(current_user,'public.chords','INSERT WITH GRANT OPTION') AND has_table_privilege(current_user,'public.chords','UPDATE WITH GRANT OPTION') AND has_language_privilege(current_user,'plpgsql','USAGE')),
 ('client_role_attributes',(SELECT count(*)=2 FROM pg_roles WHERE rolname IN ('anon','authenticated') AND NOT rolsuper AND NOT rolbypassrls)),
 ('client_memberships',NOT EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.member WHERE r.rolname IN ('anon','authenticated'))),
 ('default_grantees_known',NOT EXISTS(SELECT 1 FROM pg_default_acl d CROSS JOIN LATERAL aclexplode(d.defaclacl) a WHERE d.defaclrole=(SELECT oid FROM pg_roles WHERE rolname=current_user) AND d.defaclobjtype IN ('r','f') AND a.grantee<>0 AND a.grantee NOT IN (SELECT oid FROM pg_roles WHERE rolname IN (current_user,'anon','authenticated','service_role')))),
 ('service_role',EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role' AND rolbypassrls) AND has_schema_privilege('service_role','public','USAGE')),
 ('auth_read_dependencies',has_schema_privilege('authenticated','public','USAGE') AND has_schema_privilege('authenticated','auth','USAGE') AND has_function_privilege('authenticated','auth.uid()','EXECUTE') AND has_table_privilege('authenticated','public.user_access','SELECT')),
 ('baseline_one_C',(SELECT count(*)=1 AND bool_and(name='C') FROM public.chords))
)
SELECT jsonb_build_object(
 'project_ref_operator_asserted','tegpwgotenoqisbwigqv',
 'identity',jsonb_build_object('database',current_database(),'operator',current_user,'version',current_setting('server_version_num'),'read_only',current_setting('transaction_read_only')),
 'checks',(SELECT jsonb_agg(jsonb_build_object('check',name,'status',CASE WHEN ok IS TRUE THEN 'PASS' ELSE 'FAIL' END)) FROM checks),
 'all_pass',(SELECT bool_and(ok IS TRUE) FROM checks),
 'chord_snapshot_md5',(SELECT md5(jsonb_agg(to_jsonb(c) ORDER BY id)::text) FROM public.chords c),
 'manual_review_required',jsonb_build_array('Confirm Dashboard Development ref','Compare column/constraint/policy/ACL metadata with reviewed baseline','Review default grants to any additional roles','Ensure no concurrent schema deployment'),
 'columns',(SELECT jsonb_agg(to_jsonb(c)) FROM information_schema.columns c WHERE table_schema='public' AND table_name='chords'),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid))) FROM pg_constraint WHERE conrelid='public.chords'::regclass),
 'policies',(SELECT jsonb_agg(to_jsonb(p)) FROM pg_policies p WHERE schemaname='public' AND tablename IN ('chords','user_access')),
 'default_acl',(SELECT jsonb_agg(to_jsonb(d)) FROM pg_default_acl d WHERE defaclrole=(SELECT oid FROM pg_roles WHERE rolname=current_user)),
 'chords_acl',(SELECT jsonb_build_object('owner',pg_get_userbyid(relowner),'acl',relacl,'forced_rls',relforcerowsecurity) FROM pg_class WHERE oid='public.chords'::regclass),
 'client_column_acl',(SELECT jsonb_agg(jsonb_build_object('name',attname,'acl',attacl)) FROM pg_attribute WHERE attrelid='public.chords'::regclass AND attacl IS NOT NULL AND NOT attisdropped),
 'warning','PASS is not execution approval. This SELECT does not lock the baseline against later changes.'
) AS stage712_chord_preflight;
ROLLBACK;

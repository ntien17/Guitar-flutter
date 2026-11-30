BEGIN READ ONLY;
SELECT jsonb_build_object(
 'database',current_database(),'operator',current_user,'version',current_setting('server_version_num'),
 'columns',(SELECT jsonb_agg(to_jsonb(c)) FROM information_schema.columns c WHERE table_schema='public' AND table_name IN ('chords','chord_voicings','chord_aliases')),
 'relations',(SELECT jsonb_agg(jsonb_build_object('name',relname,'rls',relrowsecurity,'forced',relforcerowsecurity,'owner',pg_get_userbyid(relowner),'acl',relacl)) FROM pg_class WHERE oid IN (to_regclass('public.chords'),to_regclass('public.chord_voicings'),to_regclass('public.chord_aliases'))),
 'policies',(SELECT jsonb_agg(to_jsonb(p)) FROM pg_policies p WHERE schemaname='public' AND tablename IN ('chords','chord_voicings','chord_aliases')),
 'rpc',(SELECT jsonb_agg(jsonb_build_object('identity',oid::regprocedure::text,'definition',pg_get_functiondef(oid),'acl',proacl)) FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='stage70_save_voicing'),
 'chord_count',(SELECT count(*) FROM public.chords),
 'effective_grants',(SELECT jsonb_agg(jsonb_build_object('role',r.rolname,'table',c.oid::regclass::text,'select',has_table_privilege(r.oid,c.oid,'SELECT'),'insert',has_table_privilege(r.oid,c.oid,'INSERT'),'update',has_table_privilege(r.oid,c.oid,'UPDATE'),'column_acl',(SELECT jsonb_agg(jsonb_build_object('column',attname,'acl',attacl)) FROM pg_attribute WHERE attrelid=c.oid AND attacl IS NOT NULL AND NOT attisdropped))) FROM pg_roles r CROSS JOIN pg_class c WHERE r.rolname IN ('anon','authenticated','service_role') AND c.oid IN (to_regclass('public.chords'),to_regclass('public.chord_voicings'))),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('table',conrelid::regclass::text,'definition',pg_get_constraintdef(oid))) FROM pg_constraint WHERE conrelid IN (to_regclass('public.chords'),to_regclass('public.chord_voicings')))
) AS stage71_chord_metadata;
ROLLBACK;

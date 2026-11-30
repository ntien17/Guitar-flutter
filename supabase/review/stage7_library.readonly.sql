BEGIN READ ONLY;
SELECT jsonb_build_object(
 'scope','Stage 7 library metadata only; no approval granted',
 'database',current_database(),'operator',current_user,
 'columns',(SELECT jsonb_agg(jsonb_build_object('table',table_name,'column',column_name,'type',data_type,'udt',udt_name,'nullable',is_nullable,'default',column_default)) FROM information_schema.columns WHERE table_schema='public' AND table_name IN ('chords','songs','chord_voicings','chord_aliases','genres','rhythms','song_genres','song_voicings')),
 'relations',(SELECT jsonb_agg(jsonb_build_object('name',c.relname,'owner',pg_get_userbyid(c.relowner),'rls',c.relrowsecurity,'forced',c.relforcerowsecurity,'acl',c.relacl)) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relname IN ('chords','songs','chord_voicings','chord_aliases','genres','rhythms','song_genres','song_voicings')),
 'policies',(SELECT jsonb_agg(to_jsonb(p)) FROM pg_policies p WHERE schemaname='public' AND tablename IN ('chords','songs','chord_voicings','chord_aliases','genres','rhythms','song_genres','song_voicings')),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('table',c.conrelid::regclass::text,'name',c.conname,'definition',pg_get_constraintdef(c.oid))) FROM pg_constraint c WHERE c.conrelid IN (to_regclass('public.chords'),to_regclass('public.songs'))),
 'indexes',(SELECT jsonb_agg(to_jsonb(i)) FROM pg_indexes i WHERE schemaname='public' AND tablename IN ('chords','songs'))
) AS stage7_library_metadata;
ROLLBACK;

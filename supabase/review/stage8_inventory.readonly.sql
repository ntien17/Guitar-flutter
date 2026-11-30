-- Run on Development in SQL Editor. Results contain catalog metadata and counts.
BEGIN READ ONLY;
SET LOCAL statement_timeout = '20s';
SELECT current_database() AS database, current_user AS operator,
       system_identifier::text AS cluster_id, current_setting('transaction_read_only') AS read_only
FROM pg_catalog.pg_control_system();

SELECT c.relname AS relation, c.relrowsecurity AS rls, c.relforcerowsecurity AS forced,
       r.rolname AS role, c.relacl AS table_acl,
       has_table_privilege(r.oid,c.oid,'SELECT') AS table_read,
       has_table_privilege(r.oid,c.oid,'DELETE') AS can_delete,
       has_table_privilege(r.oid,c.oid,'TRUNCATE') AS can_truncate,
       has_any_column_privilege(r.oid,c.oid,'INSERT,UPDATE,REFERENCES') AS any_column_write_or_reference,
       (SELECT jsonb_agg(jsonb_build_array(a.attname,a.attacl) ORDER BY a.attnum)
        FROM pg_attribute a WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped AND a.attacl IS NOT NULL) AS column_grants
FROM pg_class c CROSS JOIN pg_roles r
WHERE c.relnamespace='public'::regnamespace AND c.relkind IN ('r','p')
  AND r.rolname IN ('anon','authenticated','service_role')
ORDER BY c.relname,r.rolname;

SELECT schemaname,tablename,policyname,roles,cmd,permissive,qual,with_check
FROM pg_policies WHERE schemaname='public' OR (schemaname='storage' AND tablename IN ('objects','buckets'))
ORDER BY schemaname,tablename,policyname;

SELECT
  (SELECT count(*) FROM public.chords) AS chord_identities,
  (SELECT count(*) FROM public.chord_voicings v LEFT JOIN public.chords c ON c.id=v.chord_id WHERE c.id IS NULL) AS orphan_voicings,
  (SELECT count(*) FROM public.chord_aliases a LEFT JOIN public.chords c ON c.id=a.chord_id WHERE c.id IS NULL OR btrim(a.alias)='') AS invalid_aliases,
  (SELECT count(*) FROM (SELECT chord_id FROM public.chord_voicings WHERE is_default GROUP BY chord_id HAVING count(*)>1) d) AS duplicate_defaults,
  (SELECT count(*) FROM public.chord_voicings v LEFT JOIN public.chord_voicing_reviews r ON v.review_id=r.id
   WHERE v.is_published AND (r.status IS DISTINCT FROM 'PUBLISHED' OR r.chord_id IS DISTINCT FROM v.chord_id)) AS invalid_publications,
  (SELECT count(*) FROM public.lessons l LEFT JOIN public.media_assets a ON l.cover_media_id=a.id
   WHERE l.cover_media_id IS NOT NULL AND a.id IS NULL) AS broken_covers,
  (SELECT count(*) FROM public.user_lesson_progress p LEFT JOIN public.lessons l ON p.lesson_id=l.id
   LEFT JOIN public.profiles u ON p.user_id=u.id WHERE l.id IS NULL OR u.id IS NULL) AS unlinked_progress,
  (SELECT count(*) FROM public.reminders r LEFT JOIN public.profiles u ON r.user_id=u.id WHERE u.id IS NULL) AS unlinked_reminders;
ROLLBACK;

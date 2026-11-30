-- Development metadata needed for existing-table adapters; no user rows.
BEGIN READ ONLY;
SELECT jsonb_build_object(
  'database', current_database(), 'operator', current_user,
  'columns', (SELECT jsonb_agg(jsonb_build_object('table', c.table_name, 'column', c.column_name,
    'type', c.data_type, 'udt', c.udt_name, 'nullable', c.is_nullable, 'default', c.column_default))
    FROM information_schema.columns c WHERE c.table_schema = 'public'
      AND c.table_name IN ('favorites','practice_sessions','user_lesson_progress','chords','songs','exercises')),
  'constraints', (SELECT jsonb_agg(jsonb_build_object('table', k.conrelid::regclass::text,
    'name', k.conname, 'definition', pg_get_constraintdef(k.oid))) FROM pg_constraint k
    WHERE k.conrelid IN (SELECT oid FROM pg_class WHERE relnamespace = 'public'::regnamespace
      AND relname IN ('favorites','practice_sessions','user_lesson_progress','chords','songs','exercises'))),
  'policies', (SELECT jsonb_agg(to_jsonb(p)) FROM pg_policies p WHERE schemaname='public'
    AND tablename IN ('favorites','practice_sessions','user_lesson_progress','chords','songs','exercises'))
) AS mvp_remaining_metadata;
ROLLBACK;

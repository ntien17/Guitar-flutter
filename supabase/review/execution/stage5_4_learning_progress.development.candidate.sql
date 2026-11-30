-- REVIEW ONLY: Development tegpwgotenoqisbwigqv. No approval implied.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $review$
DECLARE review_approved boolean := false;
BEGIN
  IF NOT review_approved THEN RAISE EXCEPTION 'Stage 5.4 requires separate approval'; END IF;
  IF current_database()<>'postgres' OR current_user<>'postgres'
     OR (SELECT system_identifier::text FROM pg_catalog.pg_control_system())<>'7692130048193495360'
     OR current_setting('server_encoding')<>'UTF8' OR current_setting('client_encoding')<>'UTF8'
     OR current_setting('session_replication_role')<>'origin' THEN
    RAISE EXCEPTION 'Wrong Development target/session';
  END IF;
  IF to_regclass('public.learning_sync_operations') IS NOT NULL THEN RAISE EXCEPTION 'One-shot migration'; END IF;
END;
$review$;
-- Existing tables, rows, keys and old API columns remain in place.
-- Compatibility contracts copied from mvp_completion/practice_guided proposals,
-- NOT from column-name guesses. This revision targets the supplied legacy baseline.
LOCK TABLE public.user_lesson_progress, public.practice_sessions IN ACCESS EXCLUSIVE MODE;
DO $baseline$
DECLARE t text;
BEGIN
  IF EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname IN ('anon','authenticated') AND (rolsuper OR rolbypassrls))
     OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='service_role' AND rolbypassrls)
     OR NOT has_schema_privilege('authenticated','public','USAGE')
     OR NOT has_schema_privilege('service_role','public','USAGE') THEN
    RAISE EXCEPTION 'Unexpected client/service role capabilities';
  END IF;
  FOREACH t IN ARRAY ARRAY['user_lesson_progress','practice_sessions'] LOOP
    IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=('public.'||t)::regclass
      AND relkind='r' AND relowner='postgres'::regrole AND relrowsecurity AND NOT relforcerowsecurity AND NOT relispartition) THEN
      RAISE EXCEPTION 'Unexpected owner/kind/RLS on %; stop for review',t;
    END IF;
    IF (SELECT count(*) FROM pg_catalog.pg_policy WHERE polrelid=('public.'||t)::regclass)<>1
      OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_policy WHERE polrelid=('public.'||t)::regclass AND polcmd='*'
        AND polpermissive AND polroles=ARRAY['authenticated'::regrole::oid]
        AND regexp_replace(pg_get_expr(polqual,polrelid),'[[:space:]()]','','g')='auth.uid=user_id'
        AND regexp_replace(pg_get_expr(polwithcheck,polrelid),'[[:space:]()]','','g')='auth.uid=user_id') THEN
      RAISE EXCEPTION 'Owner policy baseline differs on %; stop for review',t;
    END IF;
  END LOOP;
  IF EXISTS(SELECT 1 FROM pg_catalog.pg_attribute WHERE attrelid='public.user_lesson_progress'::regclass
      AND attname='current_step' AND NOT attisdropped)
    OR EXISTS(SELECT 1 FROM pg_catalog.pg_attribute WHERE attrelid='public.practice_sessions'::regclass
      AND attname='practice_config' AND NOT attisdropped)
    OR to_regclass('public.mvp_one_active_practice') IS NOT NULL THEN
    RAISE EXCEPTION 'This revision expects missing compatibility columns/index; do not auto-repair a different baseline';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_constraint WHERE conrelid='public.user_lesson_progress'::regclass
    AND contype='u' AND convalidated AND conkey=ARRAY[
      (SELECT attnum FROM pg_catalog.pg_attribute WHERE attrelid='public.user_lesson_progress'::regclass AND attname='user_id'),
      (SELECT attnum FROM pg_catalog.pg_attribute WHERE attrelid='public.user_lesson_progress'::regclass AND attname='lesson_id')]) THEN
    RAISE EXCEPTION 'Required UNIQUE(user_id,lesson_id) is missing';
  END IF;

END;
$baseline$;
ALTER TABLE public.user_lesson_progress ADD COLUMN current_step integer NOT NULL DEFAULT 0 CHECK(current_step>=0);
ALTER TABLE public.practice_sessions ADD COLUMN practice_config jsonb
  CHECK(practice_config IS NULL OR jsonb_typeof(practice_config)='object');
ALTER TABLE public.user_lesson_progress
  ADD COLUMN completed_block_ids text[] NOT NULL DEFAULT '{}',
  ADD COLUMN total_blocks integer NOT NULL DEFAULT 0 CHECK(total_blocks BETWEEN 0 AND 50),
  ADD COLUMN total_learning_ms bigint NOT NULL DEFAULT 0 CHECK(total_learning_ms>=0),
  ADD COLUMN revision bigint NOT NULL DEFAULT 0,
  ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now();
ALTER TABLE public.practice_sessions
  ADD COLUMN lesson_id uuid REFERENCES public.lessons(id) ON DELETE RESTRICT,
  ADD COLUMN practice_block_id text,
  ADD COLUMN chord_sequence text[],
  ADD COLUMN bpm integer CHECK(bpm BETWEEN 30 AND 240),
  ADD COLUMN beats_per_chord integer CHECK(beats_per_chord IN (2,4,8,16)),
  ADD COLUMN elapsed_ms integer CHECK(elapsed_ms BETWEEN 0 AND 14400000),
  ADD COLUMN credited_ms integer CHECK(credited_ms BETWEEN 0 AND 14400000),
  ADD COLUMN expected_changes integer,
  ADD COLUMN successful_changes integer,
  ADD COLUMN missed_changes integer,
  ADD COLUMN confirmation text CHECK(confirmation='manual'),
  ADD COLUMN completed_at timestamptz,
  ADD CONSTRAINT stage54_manual_counts CHECK(expected_changes IS NULL OR
    (expected_changes BETWEEN 0 AND 28800 AND successful_changes>=0 AND missed_changes>=0
      AND successful_changes+missed_changes=expected_changes)),
  ADD CONSTRAINT stage54_block_lesson CHECK(practice_block_id IS NULL OR lesson_id IS NOT NULL);
CREATE INDEX stage54_practice_history ON public.practice_sessions(user_id,completed_at DESC,id);
-- Completed offline sessions can legitimately have zero credited seconds.
-- Install the legacy single-active-session contract, excluding completed events.
-- Baseline guard proves the index is absent; never drop an unreviewed index.
-- Check the EXACT new predicate after completed_at exists, while locks remain held.
DO $duplicates$
BEGIN
  IF EXISTS(SELECT 1 FROM public.practice_sessions
    WHERE duration_seconds=0 AND completed_at IS NULL AND user_id IS NOT NULL
    GROUP BY user_id HAVING count(*)>1) THEN
    RAISE EXCEPTION 'Duplicate active-practice candidates; operator classification required, no rows changed';
  END IF;
END;
$duplicates$;
CREATE UNIQUE INDEX mvp_one_active_practice ON public.practice_sessions(user_id)
WHERE duration_seconds=0 AND completed_at IS NULL AND user_id IS NOT NULL;
CREATE TABLE public.learning_sync_operations (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK(kind IN ('lesson','practice')),
  lesson_id uuid REFERENCES public.lessons(id) ON DELETE RESTRICT,
  started_at timestamptz,
  clock_closed_at timestamptz,
  finalized_at timestamptz,
  credited_ms integer NOT NULL DEFAULT 0 CHECK(credited_ms BETWEEN 0 AND 14400000),
  payload jsonb,
  result jsonb
);
CREATE INDEX stage54_operations_history ON public.learning_sync_operations(user_id,finalized_at);
ALTER TABLE public.learning_sync_operations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.learning_sync_operations FROM PUBLIC,anon,authenticated,service_role;
-- Prevent direct Data API score/time forgery. Existing owner SELECT policies
-- stay; the restrictive policy adds the required active-account condition.
REVOKE ALL ON public.user_lesson_progress,public.practice_sessions FROM PUBLIC,anon,authenticated;
DO $columns$
DECLARE t text; cols text;
BEGIN
  FOREACH t IN ARRAY ARRAY['user_lesson_progress','practice_sessions'] LOOP
    SELECT string_agg(quote_ident(attname),',') INTO cols FROM pg_catalog.pg_attribute
      WHERE attrelid=('public.'||t)::regclass AND attnum>0 AND NOT attisdropped;
    EXECUTE format('REVOKE SELECT (%s), INSERT (%s), UPDATE (%s), REFERENCES (%s) ON public.%I FROM PUBLIC,anon,authenticated',cols,cols,cols,cols,t);
  END LOOP;
END;
$columns$;
GRANT SELECT ON public.user_lesson_progress,public.practice_sessions TO authenticated;
-- Exact legacy MVP service contract: reads plus validated INSERT/UPDATE; no DELETE.
GRANT SELECT,INSERT,UPDATE ON public.user_lesson_progress,public.practice_sessions TO service_role;
CREATE POLICY stage54_progress_active ON public.user_lesson_progress AS RESTRICTIVE FOR SELECT TO authenticated
USING(user_id=auth.uid() AND EXISTS(SELECT 1 FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status='active'));
CREATE POLICY stage54_practice_active ON public.practice_sessions AS RESTRICTIVE FOR SELECT TO authenticated
USING(user_id=auth.uid() AND EXISTS(SELECT 1 FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status='active'));

-- Server-only RPC. p_user_id is supplied ONLY after existing JWT verification.
-- Clock bounds do not prove attention or audio recognition. Offline completion
-- is retained, but receives ZERO time credit without a prior server clock.
CREATE FUNCTION public.stage54_progress(p_user_id uuid,p_action text,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE lid uuid; oid uuid; op public.learning_sync_operations%ROWTYPE;
  doc jsonb; allowed text[]; merged text[]; total integer; ms integer; credit integer;
  row public.user_lesson_progress%ROWTYPE; out jsonb; days integer;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.user_access a WHERE a.user_id=p_user_id AND a.status='active') THEN
    RAISE EXCEPTION 'Active account required' USING ERRCODE='P5403';
  END IF;
  lid=(p_payload->>'lesson_id')::uuid;
  IF p_action IN ('clock','save_lesson','save_practice') THEN
    oid=(p_payload->>'operation_id')::uuid;
    IF oid IS NULL THEN RAISE EXCEPTION 'Operation required' USING ERRCODE='22023'; END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended(oid::text,54));
    SELECT * INTO op FROM public.learning_sync_operations WHERE id=oid FOR UPDATE;
    IF FOUND AND (op.user_id<>p_user_id OR op.lesson_id IS DISTINCT FROM lid
       OR op.kind<>CASE WHEN p_action='save_lesson' THEN 'lesson' WHEN p_action='save_practice' THEN 'practice' ELSE p_payload->>'kind' END) THEN
      RAISE EXCEPTION 'Operation conflict' USING ERRCODE='23505';
    END IF;
    IF op.finalized_at IS NOT NULL THEN
      IF p_action='clock' THEN RETURN jsonb_build_object('operation_id',oid,'finalized',true); END IF;
      IF op.payload IS DISTINCT FROM p_payload THEN RAISE EXCEPTION 'Payload conflict' USING ERRCODE='23505'; END IF;
      RETURN op.result;
    END IF;
    IF lid IS NOT NULL THEN
      SELECT content INTO doc FROM public.lessons WHERE id=lid AND status='published';
      IF NOT FOUND THEN RAISE EXCEPTION 'Published lesson required' USING ERRCODE='P0002'; END IF;
    END IF;
    IF p_action='clock' THEN
      IF oid IS NOT NULL AND op.id IS NULL THEN
        -- One time-credit lane per user/kind, across devices and lessons.
        PERFORM pg_advisory_xact_lock(hashtextextended(p_user_id::text||(p_payload->>'kind'),54));
        UPDATE public.learning_sync_operations SET clock_closed_at=clock_timestamp()
        WHERE user_id=p_user_id AND kind=p_payload->>'kind' AND started_at IS NOT NULL
          AND finalized_at IS NULL AND clock_closed_at IS NULL;
        INSERT INTO public.learning_sync_operations(id,user_id,kind,lesson_id,started_at)
        VALUES(oid,p_user_id,p_payload->>'kind',lid,clock_timestamp());
      END IF;
      RETURN jsonb_build_object('operation_id',oid,'clock_started',true);
    END IF;
    ms=(p_payload->>'elapsed_ms')::integer;
    IF ms IS NULL OR ms<0 OR ms>14400000 THEN RAISE EXCEPTION 'Invalid time' USING ERRCODE='22023'; END IF;
    -- Cap active stopwatch claims by elapsed SERVER time. No clock => no credit.
    credit=CASE WHEN op.started_at IS NULL THEN 0 ELSE
      LEAST(ms,GREATEST(0,floor(extract(epoch FROM (COALESCE(op.clock_closed_at,clock_timestamp())-op.started_at))*1000)::bigint))::integer END;
    IF p_action='save_lesson' THEN
      IF lid IS NULL OR jsonb_typeof(p_payload->'completed_block_ids') IS DISTINCT FROM 'array' THEN
        RAISE EXCEPTION 'Invalid progress' USING ERRCODE='22023'; END IF;
      allowed=CASE WHEN doc IS NULL THEN ARRAY['legacy-markdown'] ELSE
        ARRAY(SELECT b->>'id' FROM jsonb_array_elements(doc->'blocks') b) END;
      total=cardinality(allowed);
      merged=ARRAY(SELECT jsonb_array_elements_text(p_payload->'completed_block_ids'));
      IF NOT merged<@allowed THEN RAISE EXCEPTION 'Foreign block' USING ERRCODE='22023'; END IF;
      PERFORM pg_advisory_xact_lock(hashtextextended(p_user_id::text||lid::text,54));
      SELECT * INTO row FROM public.user_lesson_progress WHERE user_id=p_user_id AND lesson_id=lid FOR UPDATE;
      -- Preserve an already completed legacy lesson on its first block-aware save.
      IF row.is_completed AND row.revision=0 THEN merged=allowed; END IF;
      merged=ARRAY(SELECT DISTINCT x FROM unnest(COALESCE(row.completed_block_ids,'{}')||merged) x WHERE x=ANY(allowed) ORDER BY x);
      INSERT INTO public.user_lesson_progress(user_id,lesson_id,completed_block_ids,total_blocks,total_learning_ms,revision,is_completed,completed_at,updated_at)
      VALUES(p_user_id,lid,merged,total,credit,1,cardinality(merged)=total,
        CASE WHEN cardinality(merged)=total THEN now() ELSE NULL END,now())
      ON CONFLICT(user_id,lesson_id) DO UPDATE SET completed_block_ids=excluded.completed_block_ids,total_blocks=excluded.total_blocks,
        total_learning_ms=public.user_lesson_progress.total_learning_ms+credit,revision=public.user_lesson_progress.revision+1,
        is_completed=excluded.is_completed,completed_at=CASE WHEN excluded.is_completed THEN COALESCE(public.user_lesson_progress.completed_at,now()) ELSE NULL END,updated_at=now()
      RETURNING * INTO row;
      out=to_jsonb(row)||jsonb_build_object('status',CASE WHEN row.is_completed THEN 'completed' ELSE 'in_progress' END,'credited_ms',credit);
    ELSE
      IF p_payload->>'confirmation' IS DISTINCT FROM 'manual'
        OR (p_payload->>'successful_changes')::integer<0 OR (p_payload->>'missed_changes')::integer<0
        OR (p_payload->>'successful_changes')::integer+(p_payload->>'missed_changes')::integer<>(p_payload->>'expected_changes')::integer
        OR (p_payload->>'expected_changes')::integer>ceil(ms*240::numeric/(60000*(p_payload->>'beats_per_chord')::integer))+1 THEN
        RAISE EXCEPTION 'Invalid practice counts' USING ERRCODE='22023'; END IF;
      IF p_payload->>'practice_block_id' IS NOT NULL AND NOT EXISTS(
        SELECT 1 FROM jsonb_array_elements(doc->'blocks') b WHERE b->>'id'=p_payload->>'practice_block_id' AND b->>'type'='practice'
      ) THEN RAISE EXCEPTION 'Foreign practice block' USING ERRCODE='22023'; END IF;
      INSERT INTO public.practice_sessions(id,user_id,exercise_type,duration_seconds,success_count,total_attempts,score_percent,
        lesson_id,practice_block_id,chord_sequence,bpm,beats_per_chord,elapsed_ms,credited_ms,expected_changes,successful_changes,missed_changes,confirmation,completed_at)
      VALUES(oid,p_user_id,'chord_transition',credit/1000,0,0,0,lid,p_payload->>'practice_block_id',
        ARRAY(SELECT jsonb_array_elements_text(p_payload->'chord_sequence')),(p_payload->>'bpm')::integer,(p_payload->>'beats_per_chord')::integer,
        ms,credit,(p_payload->>'expected_changes')::integer,(p_payload->>'successful_changes')::integer,(p_payload->>'missed_changes')::integer,'manual',now())
      RETURNING to_jsonb(practice_sessions.*) INTO out;
    END IF;
    INSERT INTO public.learning_sync_operations(id,user_id,kind,lesson_id,finalized_at,credited_ms,payload,result)
      VALUES(oid,p_user_id,CASE WHEN p_action='save_lesson' THEN 'lesson' ELSE 'practice' END,lid,now(),credit,p_payload,out)
      ON CONFLICT(id) DO UPDATE SET finalized_at=now(),credited_ms=credit,payload=p_payload,result=out;
    RETURN out;
  ELSIF p_action='summary' THEN
    SELECT jsonb_build_object('completed_lessons',count(*) FILTER(WHERE is_completed),
      'in_progress_lessons',count(*) FILTER(WHERE NOT COALESCE(is_completed,false)),
      'total_learning_ms',COALESCE(sum(total_learning_ms),0)) INTO out FROM public.user_lesson_progress WHERE user_id=p_user_id;
    RETURN out||(SELECT jsonb_build_object('practice_sessions',count(*),'total_practice_ms',COALESCE(sum(COALESCE(credited_ms,duration_seconds::bigint*1000)),0))
      FROM public.practice_sessions WHERE user_id=p_user_id AND (completed_at IS NOT NULL OR duration_seconds>0));
  ELSIF p_action='daily' THEN
    days=LEAST(30,GREATEST(1,COALESCE((p_payload->>'days')::integer,7)));
    RETURN (SELECT COALESCE(jsonb_agg(to_jsonb(d) ORDER BY date),'[]') FROM (
      SELECT day::date AS date,
        COALESCE((SELECT sum(credited_ms) FROM public.learning_sync_operations WHERE user_id=p_user_id AND kind='lesson' AND (finalized_at AT TIME ZONE 'UTC')::date=day::date),0) total_learning_ms,
        COALESCE((SELECT sum(COALESCE(credited_ms,duration_seconds::bigint*1000)) FROM public.practice_sessions WHERE user_id=p_user_id AND (COALESCE(completed_at,practiced_at) AT TIME ZONE 'UTC')::date=day::date),0) total_practice_ms,
        (SELECT count(*) FROM public.user_lesson_progress WHERE user_id=p_user_id AND is_completed AND (completed_at AT TIME ZONE 'UTC')::date=day::date) completed_lessons,
        (SELECT count(*) FROM public.practice_sessions WHERE user_id=p_user_id AND (completed_at IS NOT NULL OR duration_seconds>0) AND (COALESCE(completed_at,practiced_at) AT TIME ZONE 'UTC')::date=day::date) practice_sessions
      FROM generate_series((now() AT TIME ZONE 'UTC')::date-days+1,(now() AT TIME ZONE 'UTC')::date,'1 day') day
    ) d);
  ELSIF p_action IN ('lesson','lessons') THEN
    RETURN (SELECT COALESCE(jsonb_agg(to_jsonb(d)),'[]') FROM (
      SELECT p.*,l.title,CASE WHEN p.is_completed THEN 'completed' ELSE 'in_progress' END status
      FROM public.user_lesson_progress p JOIN public.lessons l ON l.id=p.lesson_id
      WHERE p.user_id=p_user_id AND (lid IS NULL OR p.lesson_id=lid)
      ORDER BY p.updated_at DESC,p.lesson_id LIMIT LEAST(50,COALESCE((p_payload->>'page_size')::integer,20))
      OFFSET (COALESCE((p_payload->>'page')::integer,1)-1)*LEAST(50,COALESCE((p_payload->>'page_size')::integer,20))) d);
  ELSIF p_action='practice' THEN
    RETURN (SELECT COALESCE(jsonb_agg(to_jsonb(d)),'[]') FROM (
      SELECT * FROM public.practice_sessions WHERE user_id=p_user_id AND (completed_at IS NOT NULL OR duration_seconds>0)
      ORDER BY COALESCE(completed_at,practiced_at) DESC,id LIMIT LEAST(50,COALESCE((p_payload->>'page_size')::integer,20))
      OFFSET (COALESCE((p_payload->>'page')::integer,1)-1)*LEAST(50,COALESCE((p_payload->>'page_size')::integer,20))) d);
  END IF;
  RAISE EXCEPTION 'Invalid progress action' USING ERRCODE='22023';
END;
$fn$;
REVOKE ALL ON FUNCTION public.stage54_progress(uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.stage54_progress(uuid,text,jsonb) TO service_role;
DO $post$
BEGIN
  IF has_function_privilege('anon','public.stage54_progress(uuid,text,jsonb)','EXECUTE')
     OR has_function_privilege('authenticated','public.stage54_progress(uuid,text,jsonb)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.stage54_progress(uuid,text,jsonb)','EXECUTE')
     OR has_table_privilege('authenticated','public.user_lesson_progress','INSERT,UPDATE,DELETE,TRUNCATE')
     OR has_any_column_privilege('authenticated','public.user_lesson_progress','INSERT,UPDATE')
     OR has_table_privilege('authenticated','public.practice_sessions','INSERT,UPDATE,DELETE,TRUNCATE')
     OR has_any_column_privilege('authenticated','public.practice_sessions','INSERT,UPDATE')
     OR has_table_privilege('anon','public.practice_sessions','SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
     OR has_table_privilege('anon','public.user_lesson_progress','SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
     OR has_any_column_privilege('anon','public.practice_sessions','SELECT,INSERT,UPDATE')
     OR has_any_column_privilege('anon','public.user_lesson_progress','SELECT,INSERT,UPDATE') THEN
    RAISE EXCEPTION 'Unexpected effective progress privileges';
  END IF;
  IF NOT has_table_privilege('service_role','public.user_lesson_progress','SELECT')
     OR NOT has_table_privilege('service_role','public.user_lesson_progress','INSERT')
     OR NOT has_table_privilege('service_role','public.user_lesson_progress','UPDATE')
     OR NOT has_table_privilege('service_role','public.practice_sessions','SELECT')
     OR NOT has_table_privilege('service_role','public.practice_sessions','INSERT')
     OR NOT has_table_privilege('service_role','public.practice_sessions','UPDATE')
     OR NOT has_column_privilege('authenticated','public.user_lesson_progress','current_step','SELECT')
     OR NOT has_column_privilege('authenticated','public.practice_sessions','practice_config','SELECT') THEN
    RAISE EXCEPTION 'Missing legacy API effective privileges';
  END IF;
END;
$post$;
ROLLBACK;

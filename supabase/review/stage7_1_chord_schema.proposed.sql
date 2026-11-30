-- ALTERNATIVE REVIEW ONLY: chord payload extracted from stage7_library.proposed.sql.
-- Do not apply alongside the full Stage 7 proposal. No Song changes.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $guard$
DECLARE review_approved boolean := false; confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__';
BEGIN
 IF NOT review_approved OR confirmed_project_ref <> 'tegpwgotenoqisbwigqv' THEN RAISE EXCEPTION 'Chord schema approval gate closed'; END IF;
 IF current_database()<>'postgres' OR current_user<>'postgres' OR current_setting('server_encoding')<>'UTF8' OR current_setting('client_encoding')<>'UTF8' OR current_setting('session_replication_role')<>'origin' THEN RAISE EXCEPTION 'Wrong Development session'; END IF;
 IF to_regclass('public.chords') IS NULL OR to_regclass('public.user_access') IS NULL THEN RAISE EXCEPTION 'Prerequisites missing'; END IF;
 IF to_regclass('public.chord_voicings') IS NOT NULL OR to_regclass('public.chord_aliases') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='stage70_save_voicing') THEN RAISE EXCEPTION 'One-shot guard: partial/prior schema needs review'; END IF;
END $guard$;
CREATE TABLE public.chord_voicings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chord_id uuid NOT NULL REFERENCES public.chords(id) ON DELETE RESTRICT,
  frets integer[] NOT NULL CHECK(cardinality(frets)=6 AND frets <@ ARRAY[-1,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24]),
  fingers integer[] NOT NULL CHECK(cardinality(fingers)=6 AND fingers <@ ARRAY[0,1,2,3,4]),
  barres jsonb NOT NULL DEFAULT '[]' CHECK(jsonb_typeof(barres)='array'),
  base_fret integer NOT NULL CHECK(base_fret BETWEEN 1 AND 20),
  difficulty text NOT NULL CHECK(difficulty IN ('basic','intermediate','advanced')),
  position integer NOT NULL DEFAULT 0 CHECK(position BETWEEN 0 AND 100),
  is_default boolean NOT NULL DEFAULT false,
  notes text NOT NULL DEFAULT '',
  UNIQUE(id,chord_id)
);
CREATE UNIQUE INDEX stage70_one_default_voicing ON public.chord_voicings(chord_id) WHERE is_default;
CREATE INDEX stage70_voicing_chord ON public.chord_voicings(chord_id,position);
CREATE TABLE public.chord_aliases (
  alias text PRIMARY KEY CHECK(length(alias) BETWEEN 1 AND 30),
  chord_id uuid NOT NULL REFERENCES public.chords(id) ON DELETE RESTRICT
);

CREATE FUNCTION public.stage70_save_voicing(p_id uuid,p_chord_id uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $fn$
DECLARE result public.chord_voicings; target uuid := COALESCE(p_id,gen_random_uuid());
BEGIN
  PERFORM 1 FROM public.chords WHERE id=p_chord_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Chord not found' USING ERRCODE='P0002'; END IF;
  IF p_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.chord_voicings WHERE id=p_id AND chord_id=p_chord_id) THEN
    RAISE EXCEPTION 'Voicing not found for chord' USING ERRCODE='P0002';
  END IF;
  IF (p_data->>'is_default')::boolean THEN UPDATE public.chord_voicings SET is_default=false WHERE chord_id=p_chord_id AND is_default; END IF;
  INSERT INTO public.chord_voicings(id,chord_id,frets,fingers,barres,base_fret,difficulty,position,is_default,notes)
  VALUES(target,p_chord_id,ARRAY(SELECT jsonb_array_elements_text(p_data->'frets')::integer),ARRAY(SELECT jsonb_array_elements_text(p_data->'fingers')::integer),p_data->'barres',(p_data->>'base_fret')::integer,p_data->>'difficulty',(p_data->>'position')::integer,(p_data->>'is_default')::boolean,COALESCE(p_data->>'notes',''))
  ON CONFLICT(id) DO UPDATE SET frets=excluded.frets,fingers=excluded.fingers,barres=excluded.barres,base_fret=excluded.base_fret,difficulty=excluded.difficulty,position=excluded.position,is_default=excluded.is_default,notes=excluded.notes
  RETURNING * INTO result;
  IF result.is_default THEN UPDATE public.chords SET positions=result.frets,fingers=result.fingers,base_fret=result.base_fret,level=result.difficulty WHERE id=p_chord_id; END IF;
  RETURN to_jsonb(result);
END $fn$;

REVOKE ALL ON FUNCTION public.stage70_save_voicing(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.stage70_save_voicing(uuid,uuid,jsonb) TO service_role;
GRANT SELECT,INSERT,UPDATE ON public.chords TO service_role;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.chord_voicings,public.chord_aliases TO service_role;
REVOKE ALL ON public.chord_voicings,public.chord_aliases FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.chord_voicings,public.chord_aliases TO authenticated;
ALTER TABLE public.chord_voicings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chord_aliases ENABLE ROW LEVEL SECURITY;
CREATE POLICY stage70_active_read ON public.chord_voicings FOR SELECT TO authenticated USING(EXISTS(SELECT 1 FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status='active'));
CREATE POLICY stage70_active_read ON public.chord_aliases FOR SELECT TO authenticated USING(EXISTS(SELECT 1 FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status='active'));
DO $verify$ BEGIN
 IF has_function_privilege('anon','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE') OR has_function_privilege('authenticated','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE') OR NOT has_function_privilege('service_role','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE') THEN RAISE EXCEPTION 'Unexpected RPC ACL'; END IF;
 IF has_table_privilege('authenticated','public.chord_voicings','INSERT,UPDATE,DELETE,TRUNCATE') THEN RAISE EXCEPTION 'Unexpected direct writes'; END IF;
 IF EXISTS(SELECT 1 FROM pg_class WHERE oid IN ('public.chord_voicings'::regclass,'public.chord_aliases'::regclass) AND NOT relrowsecurity) THEN RAISE EXCEPTION 'Missing RLS'; END IF;
END $verify$;
ROLLBACK;

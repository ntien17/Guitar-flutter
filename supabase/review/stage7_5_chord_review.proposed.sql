-- REVIEW ONLY. Stage 7.4 must already be committed. No identity/candidate seed.
-- New DDL needs separate operator approval. Never execute this file on hosted DB.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $guard$
DECLARE review_approved boolean := false; confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__';
BEGIN
 IF NOT review_approved OR confirmed_project_ref<>'tegpwgotenoqisbwigqv' THEN RAISE EXCEPTION 'Stage75 approval gate closed'; END IF;
 IF current_database()<>'postgres' OR current_user<>'postgres' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('server_encoding')<>'UTF8' OR current_setting('client_encoding')<>'UTF8' OR current_setting('session_replication_role')<>'origin' THEN RAISE EXCEPTION 'Wrong Development session'; END IF;
 IF to_regclass('public.chord_voicings') IS NULL OR to_regprocedure('public.stage70_save_voicing(uuid,uuid,jsonb)') IS NULL OR to_regclass('public.chord_voicing_reviews') IS NOT NULL THEN RAISE EXCEPTION 'Missing Stage71 or Stage75 already/partially applied'; END IF;
 LOCK TABLE public.chords,public.chord_voicings IN SHARE ROW EXCLUSIVE MODE;
 IF (SELECT count(*) FROM public.chords)<>181 OR (SELECT jsonb_agg(to_jsonb(v) ORDER BY id) FROM public.chord_voicings v) IS DISTINCT FROM '[{"id":"f832bd6f-884b-4aca-95f9-f2a067541bc6","chord_id":"9c8c9f62-fa50-5783-a6e1-4db8cc41aeaa","frets":[-1,0,2,2,2,0],"fingers":[0,0,1,1,1,0],"barres":[{"fret":2,"finger":1,"to_string":2,"from_string":4}],"base_fret":1,"difficulty":"basic","position":1,"is_default":false,"notes":"Dùng ngón trỏ chặn cả 3 dây 234."}]'::jsonb THEN RAISE EXCEPTION 'Expected 181 identities and exact captured Admin voice. Review drift; never overwrite/delete it'; END IF;
 IF (SELECT md5(jsonb_agg(to_jsonb(c) ORDER BY id)::text) FROM public.chords c WHERE name IN ('C','G','Am','Em','D','F','G/B')) IS DISTINCT FROM 'b61e3c116c86478c2c89e4ee7510e2bc' THEN RAISE EXCEPTION 'Seven legacy chords drifted; review instead of overwriting'; END IF;
END $guard$;

CREATE TABLE public.chord_voicing_reviews(
 id uuid PRIMARY KEY,
 chord_id uuid NOT NULL REFERENCES public.chords(id) ON DELETE RESTRICT,
 source jsonb NOT NULL CHECK(jsonb_typeof(source)='object'),
 source_hash text NOT NULL CHECK(source_hash ~ '^[a-f0-9]{64}$'),
 payload jsonb NOT NULL CHECK(jsonb_typeof(payload)='object'),
 status text NOT NULL DEFAULT 'NEEDS_REVIEW' CHECK(status IN ('NEEDS_REVIEW','APPROVED','REJECTED','PUBLISHED')),
 version integer NOT NULL DEFAULT 0 CHECK(version>=0),
 human_review text NOT NULL DEFAULT '' CHECK(length(human_review)<=2000),
 approved_by uuid REFERENCES public.user_access(user_id) ON DELETE RESTRICT,
 approved_hash text,
 baseline_default jsonb,
 audit jsonb NOT NULL DEFAULT '[]' CHECK(jsonb_typeof(audit)='array'),
 CHECK((status IN ('APPROVED','PUBLISHED'))=(approved_by IS NOT NULL AND approved_hash IS NOT NULL))
);
ALTER TABLE public.chord_voicing_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.chord_voicing_reviews FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.chord_voicing_reviews TO service_role;
ALTER TABLE public.chord_voicings ADD COLUMN review_id uuid UNIQUE REFERENCES public.chord_voicing_reviews(id) ON DELETE RESTRICT;
ALTER TABLE public.chord_voicings ADD COLUMN is_published boolean NOT NULL DEFAULT false;
CREATE POLICY stage75_published_only ON public.chord_voicings AS RESTRICTIVE FOR SELECT TO authenticated USING(is_published);

-- Existing draft save RPC cannot mutate a reviewed/published row or leak an
-- unapproved default through the legacy chords projection. No Song/Auth/Progress policy changes.
CREATE FUNCTION public.stage75_protect_reviewed() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $protect$
BEGIN
 IF current_setting('stage75.review_write',true) IS DISTINCT FROM 'on' THEN
  IF TG_TABLE_NAME='chords' THEN
   IF TG_OP='INSERT' THEN
    IF cardinality(NEW.positions)>0 OR cardinality(NEW.fingers)>0 THEN RAISE EXCEPTION 'Use the voicing review workflow for diagrams' USING ERRCODE='42501'; END IF;
   ELSIF (NEW.positions,NEW.fingers,NEW.base_fret,NEW.level) IS DISTINCT FROM (OLD.positions,OLD.fingers,OLD.base_fret,OLD.level) THEN
    RAISE EXCEPTION 'Use the voicing review workflow for default diagrams' USING ERRCODE='42501';
   END IF;
  ELSIF TG_OP='INSERT' THEN
   IF NEW.review_id IS NOT NULL OR NEW.is_published THEN RAISE EXCEPTION 'Review publishing RPC required' USING ERRCODE='42501'; END IF;
  ELSIF OLD.review_id IS NOT NULL OR (TG_OP='UPDATE' AND (NEW.review_id IS NOT NULL OR NEW.is_published)) THEN
   RAISE EXCEPTION 'Review publishing RPC required' USING ERRCODE='42501';
  END IF;
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; ELSE RETURN NEW; END IF;
END $protect$;
REVOKE ALL ON FUNCTION public.stage75_protect_reviewed() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER stage75_protect_default BEFORE INSERT OR UPDATE OF positions,fingers,base_fret,level ON public.chords FOR EACH ROW EXECUTE FUNCTION public.stage75_protect_reviewed();
CREATE TRIGGER stage75_protect_voice BEFORE INSERT OR UPDATE OR DELETE ON public.chord_voicings FOR EACH ROW EXECUTE FUNCTION public.stage75_protect_reviewed();

CREATE FUNCTION public.stage75_review_voicing(p_action text,p_id uuid,p_chord_id uuid,p_expected_version integer,p_actor uuid,p_source jsonb,p_source_hash text,p_payload jsonb,p_human_review text,p_default boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $review$
DECLARE r public.chord_voicing_reviews; c public.chords; previous_default jsonb; voice public.chord_voicings; v_frets integer[]; v_fingers integer[];
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.user_access WHERE user_id=p_actor AND role='admin' AND status='active') THEN RAISE EXCEPTION 'Active admin required' USING ERRCODE='42501'; END IF;
 IF p_action NOT IN ('save','approve','reject','publish','unpublish','default') OR p_action IS NULL THEN RAISE EXCEPTION 'Unknown review action' USING ERRCODE='22023'; END IF;
 IF p_expected_version IS NULL OR p_expected_version<0 OR p_source_hash IS NULL OR p_source_hash !~ '^[a-f0-9]{64}$' OR p_default IS NULL THEN RAISE EXCEPTION 'Review version/source/default parameters required' USING ERRCODE='22023'; END IF;
 SELECT * INTO c FROM public.chords WHERE id=p_chord_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Chord not found' USING ERRCODE='P0002'; END IF;
 SELECT * INTO r FROM public.chord_voicing_reviews WHERE id=p_id FOR UPDATE;
 IF NOT FOUND THEN
  IF p_expected_version<>0 OR p_action NOT IN ('save','approve','reject') THEN RAISE EXCEPTION 'Review transition requires a saved source' USING ERRCODE='22023'; END IF;
  INSERT INTO public.chord_voicing_reviews(id,chord_id,source,source_hash,payload) VALUES(p_id,p_chord_id,p_source,p_source_hash,p_payload) RETURNING * INTO r;
 END IF;
 IF r.chord_id<>p_chord_id OR r.source_hash<>p_source_hash OR r.source IS DISTINCT FROM p_source THEN RAISE EXCEPTION 'Review source drift' USING ERRCODE='22023'; END IF;
 IF r.version<>p_expected_version THEN RAISE EXCEPTION 'Stale review version' USING ERRCODE='40001'; END IF;
 IF p_action='save' THEN
  IF r.status='PUBLISHED' THEN RAISE EXCEPTION 'Unpublish before editing' USING ERRCODE='22023'; END IF;
  r.payload:=p_payload;r.status:='NEEDS_REVIEW';r.approved_by:=NULL;r.approved_hash:=NULL;r.human_review:=COALESCE(p_human_review,'');
 ELSIF p_action='approve' THEN
  IF r.status<>'NEEDS_REVIEW' OR length(trim(p_human_review))<10 THEN RAISE EXCEPTION 'Human review and pending status required' USING ERRCODE='22023'; END IF;
  r.status:='APPROVED';r.approved_by:=p_actor;r.approved_hash:=md5(r.payload::text);r.human_review:=p_human_review;
 ELSIF p_action='reject' THEN
  IF r.status NOT IN ('NEEDS_REVIEW','APPROVED') OR length(trim(p_human_review))<3 THEN RAISE EXCEPTION 'Rejection reason and unpublished review required' USING ERRCODE='22023'; END IF;
  r.status:='REJECTED';r.approved_by:=NULL;r.approved_hash:=NULL;r.human_review:=p_human_review;
 ELSIF p_action IN ('publish','default') THEN
  IF (p_action='publish' AND r.status<>'APPROVED') OR (p_action='default' AND (r.status<>'PUBLISHED' OR NOT p_default)) OR r.approved_hash IS DISTINCT FROM md5(r.payload::text) THEN RAISE EXCEPTION 'Approved unchanged payload required' USING ERRCODE='22023'; END IF;
  v_frets:=ARRAY(SELECT jsonb_array_elements_text(r.payload->'frets')::integer);v_fingers:=ARRAY(SELECT jsonb_array_elements_text(r.payload->'fingers')::integer);
  IF cardinality(v_frets)<>6 OR cardinality(v_fingers)<>6 OR EXISTS(SELECT 1 FROM unnest(v_frets) f WHERE f < -1 OR f >12) OR EXISTS(SELECT 1 FROM unnest(v_fingers) f WHERE f<0 OR f>4) THEN RAISE EXCEPTION 'Invalid reviewed structure' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.chord_voicings v WHERE v.chord_id=p_chord_id AND v.id<>p_id AND v.frets=v_frets AND v.fingers=v_fingers) THEN RAISE EXCEPTION 'Duplicate voicing' USING ERRCODE='23505'; END IF;
  IF EXISTS(SELECT 1 FROM public.chord_voicings v WHERE v.id=p_id AND v.review_id IS DISTINCT FROM p_id AND NOT COALESCE((v.review_id IS NULL AND r.source->>'kind'='EXISTING_ADMIN_VOICING' AND (to_jsonb(v)-'review_id'-'is_published')=(r.source->'voicing')),false)) THEN RAISE EXCEPTION 'Voicing ID conflict or Admin source changed' USING ERRCODE='23505'; END IF;
  PERFORM set_config('stage75.review_write','on',true);
  IF p_default THEN
   SELECT rv.baseline_default INTO previous_default FROM public.chord_voicings v JOIN public.chord_voicing_reviews rv ON rv.id=v.review_id WHERE v.chord_id=p_chord_id AND v.is_default;
   r.baseline_default:=COALESCE(r.baseline_default,previous_default,jsonb_build_object('positions',c.positions,'fingers',c.fingers,'base_fret',c.base_fret,'level',c.level));
   UPDATE public.chord_voicings SET is_default=false WHERE chord_id=p_chord_id AND is_default;
   UPDATE public.chord_voicing_reviews SET baseline_default=NULL WHERE chord_id=p_chord_id AND id<>p_id AND baseline_default IS NOT NULL;
  END IF;
  INSERT INTO public.chord_voicings(id,chord_id,frets,fingers,barres,base_fret,difficulty,position,is_default,notes,review_id,is_published)
  VALUES(p_id,p_chord_id,v_frets,v_fingers,r.payload->'barres',(r.payload->>'base_fret')::int,r.payload->>'difficulty',(r.payload->>'position')::int,p_default,COALESCE(r.payload->>'notes',''),p_id,true)
  ON CONFLICT(id) DO UPDATE SET frets=excluded.frets,fingers=excluded.fingers,barres=excluded.barres,base_fret=excluded.base_fret,difficulty=excluded.difficulty,position=excluded.position,is_default=excluded.is_default,notes=excluded.notes,review_id=excluded.review_id,is_published=true;
  IF p_default THEN UPDATE public.chords SET positions=v_frets,fingers=v_fingers,base_fret=(r.payload->>'base_fret')::int,level=r.payload->>'difficulty' WHERE id=p_chord_id; END IF;
  r.status:='PUBLISHED';
  PERFORM set_config('stage75.review_write','off',true);
 ELSIF p_action='unpublish' THEN
  IF r.status<>'PUBLISHED' THEN RAISE EXCEPTION 'Published status required' USING ERRCODE='22023'; END IF;
  SELECT * INTO voice FROM public.chord_voicings WHERE review_id=p_id;
  PERFORM set_config('stage75.review_write','on',true);
  IF voice.is_default THEN
   IF r.baseline_default IS NULL THEN RAISE EXCEPTION 'Default recovery snapshot missing' USING ERRCODE='22023'; END IF;
   UPDATE public.chords SET positions=ARRAY(SELECT jsonb_array_elements_text(r.baseline_default->'positions')::int),fingers=ARRAY(SELECT jsonb_array_elements_text(r.baseline_default->'fingers')::int),base_fret=(r.baseline_default->>'base_fret')::int,level=r.baseline_default->>'level' WHERE id=p_chord_id;
  END IF;
  UPDATE public.chord_voicings SET is_published=false,is_default=false WHERE review_id=p_id;
  r.baseline_default:=NULL;r.status:='APPROVED';
  PERFORM set_config('stage75.review_write','off',true);
 END IF;
 r.version:=r.version+1;
 r.audit:=r.audit||jsonb_build_array(jsonb_build_object('actor',p_actor,'action',p_action,'at',clock_timestamp(),'version',r.version,'payload_md5',md5(r.payload::text)));
 UPDATE public.chord_voicing_reviews SET payload=r.payload,status=r.status,version=r.version,human_review=r.human_review,approved_by=r.approved_by,approved_hash=r.approved_hash,baseline_default=r.baseline_default,audit=r.audit WHERE id=p_id RETURNING * INTO r;
 RETURN to_jsonb(r);
END $review$;
REVOKE ALL ON FUNCTION public.stage75_review_voicing(text,uuid,uuid,integer,uuid,jsonb,text,jsonb,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.stage75_review_voicing(text,uuid,uuid,integer,uuid,jsonb,text,jsonb,text,boolean) TO service_role;

DO $post$ BEGIN
 IF has_table_privilege('anon','public.chord_voicing_reviews','SELECT,INSERT,UPDATE,DELETE,TRUNCATE') OR has_table_privilege('authenticated','public.chord_voicing_reviews','SELECT,INSERT,UPDATE,DELETE,TRUNCATE') OR has_table_privilege('service_role','public.chord_voicing_reviews','INSERT,UPDATE,DELETE,TRUNCATE') THEN RAISE EXCEPTION 'Unexpected review table ACL'; END IF;
 IF has_function_privilege('anon','public.stage75_review_voicing(text,uuid,uuid,integer,uuid,jsonb,text,jsonb,text,boolean)','EXECUTE') OR has_function_privilege('authenticated','public.stage75_review_voicing(text,uuid,uuid,integer,uuid,jsonb,text,jsonb,text,boolean)','EXECUTE') OR NOT has_function_privilege('service_role','public.stage75_review_voicing(text,uuid,uuid,integer,uuid,jsonb,text,jsonb,text,boolean)','EXECUTE') THEN RAISE EXCEPTION 'Unexpected review RPC ACL'; END IF;
 IF (SELECT count(*) FROM public.chords)<>181 OR (SELECT count(*) FROM public.chord_voicings)<>1 OR EXISTS(SELECT 1 FROM public.chord_voicings WHERE is_published OR review_id IS NOT NULL) OR EXISTS(SELECT 1 FROM public.chord_voicing_reviews) THEN RAISE EXCEPTION 'Unexpected data mutation'; END IF;
END $post$;
ROLLBACK;

-- REVIEW ONLY. No execution approval. Existing rows remain; old songs become draft.
-- Apply only after fresh Development metadata review and separate approval.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
DO $guard$
DECLARE
  review_approved boolean := false;
  confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__';
BEGIN
  IF NOT review_approved OR confirmed_project_ref <> 'tegpwgotenoqisbwigqv' THEN
    RAISE EXCEPTION 'Stage 7 review-only approval gate is closed';
  END IF;
  IF current_database() <> 'postgres' OR current_user <> 'postgres'
     OR current_setting('server_encoding') <> 'UTF8'
     OR current_setting('client_encoding') <> 'UTF8'
     OR current_setting('session_replication_role') <> 'origin' THEN
    RAISE EXCEPTION 'Unexpected Development session';
  END IF;
  IF to_regclass('public.chords') IS NULL OR to_regclass('public.songs') IS NULL OR to_regclass('public.user_access') IS NULL THEN
    RAISE EXCEPTION 'Missing existing library/Auth prerequisites';
  END IF;
  IF to_regclass('public.chord_voicings') IS NOT NULL OR EXISTS (
    SELECT 1 FROM pg_attribute WHERE attrelid='public.songs'::regclass AND attname='content_raw' AND NOT attisdropped
  ) THEN RAISE EXCEPTION 'One-shot proposal: partial/prior Stage 7 requires review'; END IF;
  IF EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid IN ('public.songs'::regclass,'public.chords'::regclass) AND attacl IS NOT NULL AND NOT attisdropped) THEN
    RAISE EXCEPTION 'Column ACL differs from reviewed baseline';
  END IF;
END $guard$;

-- Stage 7 payload: reused identity rows, normalized voicings and taxonomies.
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
CREATE TABLE public.genres (id uuid PRIMARY KEY DEFAULT gen_random_uuid(),name text NOT NULL CHECK(length(name) BETWEEN 1 AND 100),slug text NOT NULL UNIQUE,active boolean NOT NULL DEFAULT true);
CREATE TABLE public.rhythms (id uuid PRIMARY KEY DEFAULT gen_random_uuid(),name text NOT NULL CHECK(length(name) BETWEEN 1 AND 100),slug text NOT NULL UNIQUE,active boolean NOT NULL DEFAULT true);
CREATE FUNCTION public.stage70_search_text(value text) RETURNS text LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE SET search_path=pg_catalog AS $fn$
  SELECT replace(regexp_replace(normalize(lower(value), NFD), U&'[\0300-\036f]', '', 'g'),'đ','d')
$fn$;
REVOKE ALL ON FUNCTION public.stage70_search_text(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.stage70_search_text(text) TO service_role;
ALTER TABLE public.songs
  ADD COLUMN slug text,
  ADD COLUMN composer text NOT NULL DEFAULT '',
  ADD COLUMN rhythm_id uuid REFERENCES public.rhythms(id) ON DELETE RESTRICT,
  ADD COLUMN original_key text,
  ADD COLUMN arrangement_key text,
  ADD COLUMN default_capo integer NOT NULL DEFAULT 0 CHECK(default_capo BETWEEN 0 AND 12),
  ADD COLUMN description text NOT NULL DEFAULT '',
  ADD COLUMN content_raw text NOT NULL DEFAULT '',
  ADD COLUMN source_url text NOT NULL DEFAULT '',
  ADD COLUMN attribution text NOT NULL DEFAULT '',
  ADD COLUMN content_rights_status text NOT NULL DEFAULT 'unknown' CHECK(content_rights_status IN ('unknown','original','licensed','public_domain','permission')),
  ADD COLUMN status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','published','archived')),
  ADD COLUMN chord_keys text[] NOT NULL DEFAULT '{}',
  ADD COLUMN rights_confirmed_at timestamptz,
  ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN search_document text GENERATED ALWAYS AS (public.stage70_search_text(title||' '||artist||' '||composer)) STORED,
  ADD CONSTRAINT stage70_publish_rights CHECK(status <> 'published' OR (
    content_rights_status <> 'unknown' AND rights_confirmed_at IS NOT NULL AND length(trim(content_raw)) > 0
    AND original_key IS NOT NULL AND arrangement_key IS NOT NULL AND slug IS NOT NULL
  ));
CREATE UNIQUE INDEX stage70_song_slug ON public.songs(slug) WHERE slug IS NOT NULL;
CREATE INDEX stage70_song_listing ON public.songs(status,title,id);
CREATE INDEX stage70_song_updated ON public.songs(status,updated_at DESC,id);
CREATE INDEX stage70_song_chords ON public.songs USING gin(chord_keys);
CREATE TABLE public.song_genres (
  song_id uuid NOT NULL REFERENCES public.songs(id) ON DELETE CASCADE,
  genre_id uuid NOT NULL REFERENCES public.genres(id) ON DELETE RESTRICT,
  PRIMARY KEY(song_id,genre_id)
);
CREATE INDEX stage70_genre_songs ON public.song_genres(genre_id,song_id);
CREATE TABLE public.song_voicings (
  song_id uuid NOT NULL REFERENCES public.songs(id) ON DELETE CASCADE,
  chord_id uuid NOT NULL REFERENCES public.chords(id) ON DELETE RESTRICT,
  voicing_id uuid NOT NULL,
  PRIMARY KEY(song_id,chord_id),
  FOREIGN KEY(voicing_id,chord_id) REFERENCES public.chord_voicings(id,chord_id) ON DELETE RESTRICT
);
CREATE FUNCTION public.stage70_song_timestamp() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
BEGIN NEW.updated_at=clock_timestamp(); RETURN NEW; END $fn$;
REVOKE ALL ON FUNCTION public.stage70_song_timestamp() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER stage70_song_updated BEFORE UPDATE ON public.songs FOR EACH ROW EXECUTE FUNCTION public.stage70_song_timestamp();

-- No public RPC or direct client writes. Backend validates music and rights
-- after JWT/RBAC, then uses these invoker functions for atomic related writes.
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
CREATE FUNCTION public.stage70_save_song(p_id uuid,p_data jsonb,p_publish boolean) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $fn$
DECLARE result public.songs; target uuid := COALESCE(p_id,gen_random_uuid()); current_status text := 'draft'; inserted integer;
BEGIN
  IF p_id IS NOT NULL THEN
    SELECT status INTO current_status FROM public.songs WHERE id=p_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Song not found' USING ERRCODE='P0002'; END IF;
  END IF;
  IF p_publish AND (current_status='archived' OR p_data->>'content_rights_status'='unknown') THEN RAISE EXCEPTION 'Restore draft and confirm rights' USING ERRCODE='23514'; END IF;
  INSERT INTO public.songs(id,title,artist,difficulty,chords_used,lyrics_with_chords,slug,composer,rhythm_id,original_key,arrangement_key,default_capo,description,content_raw,source_url,attribution,content_rights_status,status,chord_keys,rights_confirmed_at)
  VALUES(target,p_data->>'title',p_data->>'artist',p_data->>'difficulty',ARRAY(SELECT jsonb_array_elements_text(p_data->'chords_used')),jsonb_build_object('raw',p_data->>'content_raw'),p_data->>'slug',p_data->>'composer',(p_data->>'rhythm_id')::uuid,p_data->>'original_key',p_data->>'arrangement_key',(p_data->>'default_capo')::integer,p_data->>'description',p_data->>'content_raw',p_data->>'source_url',p_data->>'attribution',p_data->>'content_rights_status',CASE WHEN p_publish THEN 'published' ELSE current_status END,ARRAY(SELECT jsonb_array_elements_text(p_data->'chord_keys')),CASE WHEN p_publish THEN clock_timestamp() ELSE (SELECT rights_confirmed_at FROM public.songs WHERE id=target) END)
  ON CONFLICT(id) DO UPDATE SET title=excluded.title,artist=excluded.artist,difficulty=excluded.difficulty,chords_used=excluded.chords_used,lyrics_with_chords=excluded.lyrics_with_chords,slug=excluded.slug,composer=excluded.composer,rhythm_id=excluded.rhythm_id,original_key=excluded.original_key,arrangement_key=excluded.arrangement_key,default_capo=excluded.default_capo,description=excluded.description,content_raw=excluded.content_raw,source_url=excluded.source_url,attribution=excluded.attribution,content_rights_status=excluded.content_rights_status,status=excluded.status,chord_keys=excluded.chord_keys,rights_confirmed_at=excluded.rights_confirmed_at
  RETURNING * INTO result;
  DELETE FROM public.song_genres WHERE song_id=target;
  INSERT INTO public.song_genres SELECT target,jsonb_array_elements_text(p_data->'genre_ids')::uuid;
  DELETE FROM public.song_voicings WHERE song_id=target;
  INSERT INTO public.song_voicings SELECT target,chord_id,id FROM public.chord_voicings WHERE id IN (SELECT jsonb_array_elements_text(p_data->'voicing_ids')::uuid);
  GET DIAGNOSTICS inserted = ROW_COUNT;
  IF inserted <> jsonb_array_length(p_data->'voicing_ids') THEN RAISE EXCEPTION 'Unknown voicing' USING ERRCODE='23503'; END IF;
  RETURN to_jsonb(result);
END $fn$;
REVOKE ALL ON FUNCTION public.stage70_save_voicing(uuid,uuid,jsonb),public.stage70_save_song(uuid,jsonb,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.stage70_save_voicing(uuid,uuid,jsonb),public.stage70_save_song(uuid,jsonb,boolean) TO service_role;
GRANT SELECT,INSERT,UPDATE ON public.chords,public.songs TO service_role;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.chord_voicings,public.chord_aliases,public.genres,public.rhythms,public.song_genres,public.song_voicings TO service_role;

DO $rls$
DECLARE name text;
BEGIN
  FOREACH name IN ARRAY ARRAY['chord_voicings','chord_aliases','genres','rhythms','song_genres','song_voicings'] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',name);
    EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated',name);
    EXECUTE format('GRANT SELECT ON public.%I TO authenticated',name);
    EXECUTE format('CREATE POLICY stage70_active_read ON public.%I FOR SELECT TO authenticated USING (EXISTS (SELECT 1 FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status=''active''))',name);
  END LOOP;
END $rls$;
REVOKE ALL ON public.songs FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.songs TO authenticated;
ALTER TABLE public.songs ENABLE ROW LEVEL SECURITY;
-- Restrictive policy intersects the legacy permissive SELECT policy; it does
-- not remove the existing owner/legacy policy definitions.
CREATE POLICY stage70_published_song ON public.songs AS RESTRICTIVE FOR SELECT TO authenticated
USING (status='published' AND EXISTS(SELECT 1 FROM public.user_access a WHERE a.user_id=auth.uid() AND a.status='active'));
CREATE POLICY stage70_song_genre_visibility ON public.song_genres AS RESTRICTIVE FOR SELECT TO authenticated
USING (EXISTS(SELECT 1 FROM public.songs s WHERE s.id=song_id AND s.status='published'));
CREATE POLICY stage70_song_voicing_visibility ON public.song_voicings AS RESTRICTIVE FOR SELECT TO authenticated
USING (EXISTS(SELECT 1 FROM public.songs s WHERE s.id=song_id AND s.status='published'));
DO $verify$
BEGIN
  IF EXISTS(SELECT 1 FROM public.songs WHERE status='published' AND (content_rights_status='unknown' OR rights_confirmed_at IS NULL)) THEN RAISE EXCEPTION 'Unsafe published content'; END IF;
  IF has_function_privilege('authenticated','public.stage70_save_song(uuid,jsonb,boolean)','EXECUTE')
    OR has_function_privilege('anon','public.stage70_save_voicing(uuid,uuid,jsonb)','EXECUTE')
    OR has_table_privilege('authenticated','public.songs','INSERT,UPDATE,DELETE,TRUNCATE') THEN
    RAISE EXCEPTION 'Unexpected client write/execute privileges';
  END IF;
  IF EXISTS(SELECT 1 FROM pg_class WHERE oid IN ('public.chord_voicings'::regclass,'public.song_genres'::regclass,'public.song_voicings'::regclass) AND NOT relrowsecurity) THEN RAISE EXCEPTION 'RLS missing'; END IF;
END $verify$;
ROLLBACK;

-- STAGE 7.5.3: READONLY diagnosis only. Confirm Development tegpwgotenoqisbwigqv.
-- Does NOT call stage70_save_voicing. Do not rerun migrations or repair SQL.
BEGIN READ ONLY;
WITH expected AS (SELECT $stage753_expected$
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
END $stage753_expected$::text body),
func AS (SELECT * FROM pg_proc WHERE oid=to_regprocedure('public.stage70_save_voicing(uuid,uuid,jsonb)')),
checks AS (SELECT
 EXISTS(SELECT 1 FROM func) target_exists,
 (SELECT count(*)=1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='stage70_save_voicing') single_overload,
 COALESCE((SELECT pg_get_userbyid(proowner)='postgres' FROM func),false) owner_postgres,
 COALESCE((SELECT NOT prosecdef FROM func),false) security_invoker,
 COALESCE((SELECT prokind='f' FROM func),false) ordinary_function,
 COALESCE((SELECT provolatile='v' FROM func),false) volatile_function,
 COALESCE((SELECT prorettype='jsonb'::regtype FROM func),false) returns_jsonb,
 COALESCE((SELECT proconfig=ARRAY['search_path=pg_catalog'] FROM func),false) exact_search_path,
 COALESCE((SELECT md5(prosrc)='8a4a71a31052131b846975a5adfa9601' FROM func),false) original_raw_hash_matches,
 COALESCE((SELECT f.prosrc=e.body FROM func f CROSS JOIN expected e),false) raw_body_equal,
 COALESCE((SELECT replace(replace(f.prosrc,E'\r\n',E'\n'),E'\r',E'\n')=replace(replace(e.body,E'\r\n',E'\n'),E'\r',E'\n') FROM func f CROSS JOIN expected e),false) line_ending_only_equal,
 COALESCE((SELECT NOT has_function_privilege('anon',oid,'EXECUTE') AND NOT has_function_privilege('authenticated',oid,'EXECUTE') AND has_function_privilege('service_role',oid,'EXECUTE') FROM func),false) required_execute_acl,
 NOT EXISTS(SELECT 1 FROM func f CROSS JOIN LATERAL aclexplode(COALESCE(f.proacl,acldefault('f',f.proowner))) a WHERE a.grantee NOT IN(SELECT oid FROM pg_roles WHERE rolname IN ('postgres','service_role'))) known_execute_grantees
), result AS (SELECT *,target_exists AND single_overload AND owner_postgres AND security_invoker AND ordinary_function AND volatile_function AND returns_jsonb AND exact_search_path metadata_valid FROM checks)
SELECT jsonb_build_object(
 'project_ref_operator_confirm_required','tegpwgotenoqisbwigqv',
 'identity',jsonb_build_object('database',current_database(),'operator',current_user,'version',current_setting('server_version_num'),'read_only',current_setting('transaction_read_only')),
 'subconditions',to_jsonb(r),
 'original_rpc_definition_pass',metadata_valid AND original_raw_hash_matches,
 'classification',CASE WHEN NOT target_exists THEN 'MISSING_RPC' WHEN NOT metadata_valid OR NOT required_execute_acl OR NOT known_execute_grantees THEN 'METADATA_OR_SECURITY_MISMATCH' WHEN raw_body_equal AND original_raw_hash_matches THEN 'EXACT_BASELINE_MATCH' WHEN line_ending_only_equal AND COALESCE((SELECT md5(replace(replace(prosrc,E'\r\n',E'\n'),E'\r',E'\n'))='8a4a71a31052131b846975a5adfa9601' FROM func),false) THEN 'LINE_ENDINGS_ONLY' ELSE 'BODY_DIFFERENCE_REQUIRES_REVIEW' END,
 'expected_md5','8a4a71a31052131b846975a5adfa9601',
 'expected_body',(SELECT body FROM expected),
 'actual',(SELECT jsonb_build_object('definition',pg_get_functiondef(oid),'body',prosrc,'body_md5',md5(prosrc),'lf_body_md5',md5(replace(replace(prosrc,E'\r\n',E'\n'),E'\r',E'\n')),'owner',pg_get_userbyid(proowner),'security_definer',prosecdef,'kind',prokind,'volatility',provolatile,'return_type',format_type(prorettype,NULL),'settings',proconfig,'acl',proacl) FROM func),
 'scope','Evidence only. No general whitespace/comment normalization is accepted as proof of unchanged logic. No automatic repair or migration replay.'
) AS stage753_rpc_diagnostic FROM result r;
ROLLBACK;

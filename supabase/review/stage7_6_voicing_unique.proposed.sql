-- Stage 7.6: Enforce uniqueness of (chord_id, frets, fingers) on public.chord_voicings.
-- Review and run once in Supabase SQL Editor after verifying no duplicates remain.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $guard$
DECLARE
  review_approved boolean := false;
  confirmed_project_ref text := '__CONFIRM_DEV_PROJECT_REF__';
BEGIN
  IF NOT review_approved OR confirmed_project_ref <> 'tegpwgotenoqisbwigqv' THEN
    RAISE EXCEPTION 'Stage 7.6 review-only approval gate is closed';
  END IF;
  IF to_regclass('public.chord_voicings') IS NULL THEN
    RAISE EXCEPTION 'Missing public.chord_voicings';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM public.chord_voicings
    GROUP BY chord_id, frets, fingers
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Duplicate (chord_id, frets, fingers) rows exist; deduplicate before adding constraint';
  END IF;
END $guard$;

ALTER TABLE public.chord_voicings
  ADD CONSTRAINT stage76_unique_chord_voicing UNIQUE (chord_id, frets, fingers);

ROLLBACK;

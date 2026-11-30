-- Milestone 2, Part A. Apply once through migration history, after review.
-- A name collision intentionally aborts instead of overwriting an existing
-- table, function, trigger or policy. No DROP/TRUNCATE or production execution.
begin;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_display_name_length
    check (char_length(display_name) <= 80),
  constraint profiles_display_name_trimmed
    check (display_name = btrim(display_name))
);

comment on table public.profiles is
  'Private account profile. One row per auth user; no password or auth tokens.';
comment on column public.profiles.display_name is
  'Display only, never used for authorization. Empty until the user sets a name.';

alter table public.profiles enable row level security;

-- Supabase projects may grant broad default privileges on public tables.
-- RLS does not restrict TRUNCATE, so revoke those defaults explicitly.
revoke all on table public.profiles from public, anon, authenticated;
grant select on table public.profiles to authenticated;
grant insert (id, display_name) on public.profiles to authenticated;
grant update (display_name) on public.profiles to authenticated;

create policy profiles_select_own on public.profiles
  for select to authenticated
  using ((select auth.uid()) = id);

create policy profiles_insert_own on public.profiles
  for insert to authenticated
  with check ((select auth.uid()) = id);

create policy profiles_update_own on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- No delete policy/grant: account deletion is not a client-side profile action.
-- Primary key already indexes the owner-id lookup; no duplicate index needed.

create function public.guitar_learning_touch_profile()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.created_at := old.created_at;
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;

revoke all on function public.guitar_learning_touch_profile()
  from public, anon, authenticated;

create trigger guitar_learning_profile_updated
before update on public.profiles
for each row execute function public.guitar_learning_touch_profile();

-- Called by auth.users insertion, not callable as a public client RPC.
-- A missing/long/unexpected display_name in signup metadata cannot violate
-- the profile constraints. No metadata field is used as an authorization role.
create function public.guitar_learning_create_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  initial_name text := '';
begin
  if pg_catalog.jsonb_typeof(new.raw_user_meta_data -> 'display_name') = 'string' then
    initial_name := pg_catalog.btrim(pg_catalog.left(
      pg_catalog.btrim(new.raw_user_meta_data ->> 'display_name'), 80));
  end if;
  insert into public.profiles (id, display_name)
    values (new.id, initial_name);
  return new;
end;
$$;

revoke all on function public.guitar_learning_create_profile()
  from public, anon, authenticated;

create trigger guitar_learning_auth_user_created
after insert on auth.users
for each row execute function public.guitar_learning_create_profile();

-- Existing auth users are deliberately not backfilled here. Part B can insert
-- a missing own profile using profiles_insert_own after successful login.
commit;

-- Test fixtures only. Run against a disposable LOCAL Supabase database after
-- applying migrations there. Never use production. All changes roll back.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(17);

insert into auth.users (id, aud, role, email, raw_user_meta_data)
values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated',
   'guitar-rls-a@example.invalid', '{"display_name":"  Test A  "}'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated',
   'guitar-rls-b@example.invalid', '{}');

select is((select display_name from public.profiles
  where id = '11111111-1111-4111-8111-111111111111'), 'Test A',
  'Signup trigger creates and trims the display name');
select is((select display_name from public.profiles
  where id = '22222222-2222-4222-8222-222222222222'), '',
  'Signup without metadata creates an empty name, not fake profile data');
select ok((select relrowsecurity from pg_class
  where oid = 'public.profiles'::regclass), 'RLS is enabled');
select ok(not has_table_privilege('authenticated', 'public.profiles', 'TRUNCATE'),
  'Authenticated cannot truncate profiles');
select ok(not has_table_privilege('authenticated', 'public.profiles', 'DELETE'),
  'Authenticated cannot delete profiles');
select ok(not has_function_privilege('authenticated',
  'public.guitar_learning_create_profile()', 'EXECUTE'),
  'Signup trigger is not an authenticated RPC');

set local role anon;
select throws_ok('select id from public.profiles', '42501',
  'permission denied for table profiles', 'Anon cannot read private profiles');
reset role;

-- Remove one fixture profile as owner so the authenticated INSERT policy can
-- be tested independently of signup trigger creation (test only).
delete from public.profiles where id = '22222222-2222-4222-8222-222222222222';

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}', true);
select is((select count(*) from public.profiles), 1::bigint,
  'User A reads exactly their own profile');
select throws_ok($sql$
  insert into public.profiles (id, display_name)
  values ('22222222-2222-4222-8222-222222222222', 'Forbidden')
$sql$, '42501', 'new row violates row-level security policy for table "profiles"',
  'User A cannot create a profile for B');
select lives_ok($sql$
  update public.profiles set display_name = 'Updated A'
  where id = '11111111-1111-4111-8111-111111111111'
$sql$, 'User A can update own display name');
select is((select display_name from public.profiles
  where id = '11111111-1111-4111-8111-111111111111'), 'Updated A',
  'Own update persists inside test transaction');
select throws_ok($sql$
  update public.profiles set id = '22222222-2222-4222-8222-222222222222'
  where id = '11111111-1111-4111-8111-111111111111'
$sql$, '42501', 'permission denied for table profiles', 'Owner id is immutable to client');
select throws_ok($sql$
  update public.profiles set created_at = now()
  where id = '11111111-1111-4111-8111-111111111111'
$sql$, '42501', 'permission denied for table profiles', 'Client cannot set timestamps');
select throws_ok($sql$
  update public.profiles set display_name = repeat('x', 81)
  where id = '11111111-1111-4111-8111-111111111111'
$sql$, '23514',
  'new row for relation "profiles" violates check constraint "profiles_display_name_length"',
  'Name length is constrained');

select set_config('request.jwt.claims',
  '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}', true);
select lives_ok($sql$
  insert into public.profiles (id, display_name)
  values ('22222222-2222-4222-8222-222222222222', 'Test B')
$sql$, 'Existing user B can create their missing own profile');
with changed as (
  update public.profiles set display_name = 'Forbidden'
  where id = '11111111-1111-4111-8111-111111111111' returning id
)
select is(count(*), 0::bigint, 'User B cannot update A') from changed;
select is((select count(*) from public.profiles
  where id = '11111111-1111-4111-8111-111111111111'), 0::bigint,
  'User B cannot read A');

reset role;
select * from finish();
rollback;

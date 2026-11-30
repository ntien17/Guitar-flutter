-- GUITAR LEARNING v4 - INDEPENDENT READ-ONLY PREFLIGHT (UTF-8)
-- Run ONLY this file in a NEW Supabase Development SQL Editor query, as postgres.
-- This is NOT the migration. No CREATE/ALTER/GRANT/REVOKE/DML, temporary objects,
-- exclusive locks, user-row reads, RPC calls, approval changes or allowlist writes.
-- One result set: PASS/FAIL by group + precise reasons + observed metadata.
-- Unknown/missing objects produce failed checks instead of unsafe regclass casts.
-- Run the complete file; if a SQL/permission/timeout error occurs, ROLLBACK and
-- resolve it. A query error is NOT a PASS. Do not remove READ ONLY to bypass it.
--
-- MANUAL CONFIGURATION: the cfg CTE mirrors v4's expected identity/hashes/maps.
-- Supplied identity/version are filled. Project ref, source hashes, exposed-schema
-- confirmation and independent review acknowledgements remain unset on purpose.
-- Copy ONLY independently reviewed hashes/maps to BOTH files after human review.
-- Observed fingerprints in this output are evidence, not automatic approval.
-- No pg_read_file/secret/JWT inputs and no execution of application functions.
-- Official semantics: https://www.postgresql.org/docs/17/sql-set-transaction.html
-- https://www.postgresql.org/docs/17/functions-info.html
begin read only;
set local search_path = pg_catalog;
set local statement_timeout = '30s';
set local lock_timeout = '5s';
set local idle_in_transaction_session_timeout = '60s';

-- Anonymous read-only metadata probe. PL/pgSQL plans this SELECT only inside
-- the permitted branch; a SQL CASE alone cannot reliably avoid executor-time
-- EXECUTE checks on a restricted function. Store OBSERVATION only in a LOCAL
-- GUC so the result SELECT can report failure without creating any object.
-- This GUC is unrelated to review approval and is discarded by ROLLBACK.
do $preflight_identity$
declare observed jsonb;
begin
  if not coalesce(has_function_privilege(current_user,
    to_regprocedure('pg_catalog.pg_control_system()'),'EXECUTE'),false) then
    observed := jsonb_build_object('system_identifier',null,
      'status','FAIL','reason','No EXECUTE privilege on pg_control_system(); identity is unverified.');
  else
    begin
      select jsonb_build_object('system_identifier',system_identifier::text,
        'status','PASS','reason','System identifier read from pg_control_system().')
      into observed from pg_catalog.pg_control_system();
    exception when others then
      observed := jsonb_build_object('system_identifier',null,'status','FAIL',
        'reason','pg_control_system probe failed: ' || sqlstate || ' ' || sqlerrm);
    end;
  end if;
  perform set_config('guitar_learning.preflight_identity_observed',observed::text,true);
end;
$preflight_identity$;

with recursive
cfg as materialized (
  select 'postgres'::text as expected_database,
    '7692130048193495360'::text as expected_system_identifier,
    170011::integer as expected_server_version_num,
    '__CONFIRMED_DEV_PROJECT_REF__'::text as dashboard_project_ref,
    '__AUDITED_SIGNUP_BODY_MD5__'::text as expected_signup_body_md5,
    '__AUDITED_RLS_BODY_MD5__'::text as expected_rls_body_md5,
    array['public']::text[] as reviewed_exposed_schemas,
    false as exposed_schemas_confirmed,
    false as execution_window_confirmed,
    false as indirect_paths_reviewed,
    '{}'::jsonb as reviewed_routines,
    '{}'::jsonb as reviewed_views,
    '{}'::jsonb as reviewed_event_functions
), identity_info as materialized (
  select current_database()::text as database_name, current_user::text as current_role,
    session_user::text as session_role, current_setting('server_version_num')::integer as version_num,
    version() as version_description, current_setting('server_encoding') as server_encoding,
    current_setting('client_encoding') as client_encoding,
    current_setting('session_replication_role') as replication_role,
    current_setting('transaction_read_only') as transaction_read_only,
    (current_setting('guitar_learning.preflight_identity_observed',true)::jsonb)->>'system_identifier' as system_identifier,
    current_setting('guitar_learning.preflight_identity_observed',true)::jsonb as control_system_probe
), targets as materialized (
  select name, to_regclass(name)::oid as oid from
    (values ('public.profiles'),('public.reminders'),('auth.users')) v(name)
), client_roles as materialized (
  select oid, rolname, rolsuper, rolbypassrls, rolcreaterole, rolcreatedb, rolreplication,
    rolinherit from pg_roles where rolname in ('anon','authenticated')
), role_paths(root_role,role_oid,path) as (
  select rolname::text,oid,array[oid] from client_roles
  union all
  select rp.root_role,m.roleid,rp.path||m.roleid
  from role_paths rp join pg_auth_members m on m.member=rp.role_oid
  where not m.roleid=any(rp.path)
), membership_info as materialized (
  select distinct rp.root_role, m.member::regrole::text as member,
    m.roleid::regrole::text as parent, to_jsonb(m) as options
  from role_paths rp join pg_auth_members m on m.member=rp.role_oid
), attrs as materialized (
  select t.name as table_name,t.oid as table_oid,a.attnum,a.attname,a.atttypid,a.attnotnull,
    a.attacl,a.attidentity,a.attgenerated,pg_get_expr(d.adbin,d.adrelid) as default_expr
  from targets t join pg_attribute a on a.attrelid=t.oid
  left join pg_attrdef d on d.adrelid=a.attrelid and d.adnum=a.attnum
  where a.attnum>0 and not a.attisdropped
), expected_columns(table_name,column_name,type_id) as (
  values ('public.profiles','id','uuid'::regtype),
    ('public.profiles','full_name','text'::regtype),
    ('public.profiles','avatar_url','text'::regtype),
    ('public.profiles','level','text'::regtype),
    ('public.profiles','created_at','timestamptz'::regtype),
    ('public.reminders','user_id','uuid'::regtype),
    ('public.reminders','is_enabled','bool'::regtype),
    ('public.reminders','reminder_time','text'::regtype),
    ('public.reminders','days_of_week','int4[]'::regtype),
    ('public.reminders','updated_at','timestamptz'::regtype)
), expected_defaults(table_name,column_name,default_expr) as (
  values ('public.profiles','full_name',quote_literal('Người chơi Guitar')||'::text'),
    ('public.profiles','level',quote_literal('basic')||'::text'),
    ('public.profiles','created_at','now()'),
    ('public.reminders','is_enabled','true'),
    ('public.reminders','reminder_time',quote_literal('20:00')||'::text'),
    ('public.reminders','days_of_week',quote_literal('{1,2,3,4,5}')||'::integer[]'),
    ('public.reminders','updated_at','now()')
), default_findings as materialized (
  select e.*, a.default_expr as observed_default,
    coalesce(a.default_expr=e.default_expr,false) as matches
  from expected_defaults e left join attrs a
    on a.table_name=e.table_name and a.attname=e.column_name
), key_findings as materialized (
  select e.table_name,e.column_name,exists (
    select 1 from pg_constraint c join targets t on t.oid=c.conrelid
    where t.name=e.table_name and c.contype='p' and c.convalidated
      and c.conkey=array[(select attnum from attrs where table_name=e.table_name and attname=e.column_name)]
  ) as matches
  from (values ('public.profiles','id'),('public.reminders','user_id')) e(table_name,column_name)
), fk_findings as materialized (
  select e.*, exists (
    select 1 from pg_constraint c join targets src on src.oid=c.conrelid
      join targets dst on dst.oid=c.confrelid
    where src.name=e.source_table and dst.name=e.target_table and c.contype='f'
      and c.convalidated and c.confdeltype='c'
      and c.conkey=array[(select attnum from attrs where table_name=e.source_table and attname=e.source_column)]
      and c.confkey=array[(select attnum from attrs where table_name=e.target_table and attname=e.target_column)]
  ) as matches
  from (values ('public.profiles','id','auth.users','id'),
    ('public.reminders','user_id','public.profiles','id')) e(source_table,source_column,target_table,target_column)
), policy_info as materialized (
  select t.name as table_name,p.polname,p.polcmd::text as command,p.polpermissive,p.polroles,
    pg_get_expr(p.polqual,p.polrelid) as using_expr,
    pg_get_expr(p.polwithcheck,p.polrelid) as check_expr
  from targets t join pg_policy p on p.polrelid=t.oid
  where t.name in ('public.profiles','public.reminders')
), policy_findings as materialized (
  select e.*, exists (
    select 1 from policy_info p where p.table_name=e.table_name and p.command=e.command
      and p.polpermissive and p.polroles=array[to_regrole('authenticated')::oid]
      and case when e.needs_using then
        regexp_replace(p.using_expr,'[[:space:]()]','','g')=e.expression else p.using_expr is null end
      and case when e.needs_check then
        regexp_replace(p.check_expr,'[[:space:]()]','','g')=e.expression else p.check_expr is null end
  ) as matches
  from (values ('public.profiles','r',true,false,'auth.uid=id'),
    ('public.profiles','a',false,true,'auth.uid=id'),
    ('public.profiles','w',true,true,'auth.uid=id'),
    ('public.reminders','*',true,true,'auth.uid=user_id'))
    e(table_name,command,needs_using,needs_check,expression)
), known_functions as materialized (
  select e.identity,e.expected_type,e.expected_source_md5,p.oid,
    p.proowner::regrole::text as owner,p.prorettype::regtype::text as return_type,
    p.prosecdef,l.lanname,p.proconfig,p.proacl,md5(p.prosrc) as observed_source_md5,
    p.prorettype=e.expected_type as type_matches,
    exists(select 1 from pg_options_to_table(p.proconfig) o
      where o.option_name='search_path' and o.option_value='pg_catalog') as catalog_search_path
  from cfg cross join lateral (values
    ('public.handle_new_user()','trigger'::regtype,cfg.expected_signup_body_md5),
    ('public.rls_auto_enable()','event_trigger'::regtype,cfg.expected_rls_body_md5)
  ) e(identity,expected_type,expected_source_md5)
  left join pg_proc p on p.oid=to_regprocedure(e.identity)
  left join pg_language l on l.oid=p.prolang
), trigger_info as materialized (
  select t.name as table_name,tr.tgname,tr.tgtype,tr.tgenabled,tr.tgfoid,tr.tgqual,
    pg_get_triggerdef(tr.oid,true) as definition,tr.tgfoid::regprocedure::text as function_name
  from targets t join pg_trigger tr on tr.tgrelid=t.oid where not tr.tgisinternal
), routine_inventory as materialized (
  -- EXACT fingerprint recipe used by the migration (search_path=pg_catalog).
  select p.oid,p.oid::regprocedure::text as identity,n.nspname,p.prosecdef,
    p.proowner::regrole::text as owner,p.proconfig,p.proacl,
    md5(jsonb_build_object('definition',pg_get_functiondef(p.oid),
      'owner',p.proowner,'acl',p.proacl,
      'anon_execute',has_function_privilege(to_regrole('anon')::oid,p.oid,'EXECUTE'),
      'authenticated_execute',has_function_privilege(to_regrole('authenticated')::oid,p.oid,'EXECUTE'))::text) as fingerprint
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace cross join cfg
  where p.prokind in ('f','p') and n.nspname !~ '^pg_' and n.nspname<>'information_schema'
    and (n.nspname=any(cfg.reviewed_exposed_schemas) or p.prosecdef)
    and p.oid is distinct from to_regprocedure('public.handle_new_user()')::oid
    and p.oid is distinct from to_regprocedure('public.rls_auto_enable()')::oid
    and exists(select 1 from client_roles r where has_schema_privilege(r.oid,n.oid,'USAGE')
      and has_function_privilege(r.oid,p.oid,'EXECUTE'))
), routine_findings as materialized (
  select r.*,cfg.reviewed_routines->>r.identity as reviewed_fingerprint,
    coalesce(cfg.reviewed_routines->>r.identity=r.fingerprint,false) as matches
  from routine_inventory r cross join cfg
), view_inventory as materialized (
  -- EXACT fingerprint recipe used by the migration; source is not exported.
  select c.oid,format('%I.%I',n.nspname,c.relname) as identity,c.relkind,
    c.relowner::regrole::text as owner,c.reloptions,c.relacl,
    md5(jsonb_build_object('definition',pg_get_viewdef(c.oid,true),
      'owner',c.relowner,'acl',c.relacl,'options',c.reloptions,
      'column_acls',(select jsonb_agg(jsonb_build_array(a.attname,a.attacl) order by a.attnum)
        from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped))::text) as fingerprint
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where c.relkind in ('v','m') and n.nspname !~ '^pg_' and n.nspname<>'information_schema'
    and exists(select 1 from client_roles r where has_schema_privilege(r.oid,n.oid,'USAGE')
      and (has_any_column_privilege(r.oid,c.oid,'SELECT,INSERT,UPDATE,REFERENCES')
        or has_table_privilege(r.oid,c.oid,'DELETE')))
), view_findings as materialized (
  select v.*,cfg.reviewed_views->>v.identity as reviewed_fingerprint,
    coalesce(cfg.reviewed_views->>v.identity=v.fingerprint,false) as matches
  from view_inventory v cross join cfg
), event_findings as materialized (
  select e.evtname,e.evtevent,e.evtenabled,e.evttags,
    e.evtowner::regrole::text as event_owner,p.oid::regprocedure::text as function_name,
    p.proowner::regrole::text as function_owner,p.prosecdef,p.proconfig,
    md5(p.prosrc) as source_md5,md5(pg_get_functiondef(p.oid)) as definition_fingerprint,
    case when p.oid=to_regprocedure('public.rls_auto_enable()')::oid
      then coalesce(cfg.expected_rls_body_md5=md5(p.prosrc),false)
      else coalesce(cfg.reviewed_event_functions->>p.oid::regprocedure::text=md5(pg_get_functiondef(p.oid)),false)
      end as reviewed
  from pg_event_trigger e join pg_proc p on p.oid=e.evtfoid cross join cfg
), acl_entries as materialized (
  select t.name as object_name,null::text as column_name,x.*
  from targets t join pg_class c on c.oid=t.oid
  cross join lateral aclexplode(case when c.relacl is null then acldefault('r',c.relowner)
    when cardinality(c.relacl)>0 then c.relacl else null::aclitem[] end) x
  where t.name in ('public.profiles','public.reminders')
  union all
  select a.table_name,a.attname,x.* from attrs a
  cross join lateral aclexplode(case when cardinality(a.attacl)>0 then a.attacl else null::aclitem[] end) x
  where a.table_name in ('public.profiles','public.reminders')
  union all
  select f.identity,null::text,x.* from known_functions f join pg_proc p on p.oid=f.oid
  cross join lateral aclexplode(case when p.proacl is null then acldefault('f',p.proowner)
    when cardinality(p.proacl)>0 then p.proacl else null::aclitem[] end) x
), revoke_blockers as materialized (
  select object_name,column_name,grantor::regrole::text as grantor,
    case when grantee=0 then 'PUBLIC' else grantee::regrole::text end as grantee,
    privilege_type,is_grantable
  from acl_entries
  where grantor in (select oid from client_roles)
    or (grantee in (0,to_regrole('anon')::oid,to_regrole('authenticated')::oid)
      and grantor is distinct from to_regrole('postgres')::oid)
), current_client_acl as materialized (
  select object_name,column_name,grantor::regrole::text as grantor,
    case when grantee=0 then 'PUBLIC' else grantee::regrole::text end as grantee,
    privilege_type,is_grantable
  from acl_entries where grantee in (0,to_regrole('anon')::oid,to_regrole('authenticated')::oid)
), checks(group_name,check_name,scope,passed,reason,details) as (
  select 'identity','database','precondition',i.database_name=cfg.expected_database,
    format('Expected database %s; observed %s.',cfg.expected_database,i.database_name),to_jsonb(i)
  from cfg cross join identity_info i
  union all
  select 'identity','cluster','precondition',coalesce(i.system_identifier=cfg.expected_system_identifier,false),
    format('Expected cluster %s; observed %s. NULL means the identity probe did not succeed; inspect control_system_probe.',
      cfg.expected_system_identifier,coalesce(i.system_identifier,'NULL')),null::jsonb
  from cfg cross join identity_info i
  union all
  select 'identity','operator','precondition',i.current_role='postgres',
    format('Expected current_user postgres; observed %s (session_user %s).',i.current_role,i.session_role),null::jsonb
  from identity_info i
  union all
  select 'version_encoding','postgresql_version','precondition',i.version_num=cfg.expected_server_version_num,
    format('Expected audited PostgreSQL 17.11 / %s; observed %s. Re-review identity/version after upgrades.',
      cfg.expected_server_version_num,i.version_num),to_jsonb(i.version_description)
  from cfg cross join identity_info i
  union all
  select 'version_encoding','utf8','precondition',server_encoding='UTF8' and client_encoding='UTF8',
    format('Required UTF8 server/client; observed %s / %s.',server_encoding,client_encoding),null::jsonb from identity_info
  union all
  select 'version_encoding','origin','precondition',replication_role='origin',
    format('Required session_replication_role=origin; observed %s.',replication_role),null::jsonb from identity_info
  union all
  select 'readonly','read_only_transaction','precondition',transaction_read_only='on',
    'This preflight must remain READ ONLY; no application function is invoked.',null::jsonb from identity_info
  union all
  select 'tables_schema','presence','precondition',(select count(*) from targets where oid is not null)=3,
    'Required: public.profiles, public.reminders, auth.users.',(select jsonb_agg(to_jsonb(t)) from targets t)
  union all
  select 'tables_schema','owner_kind','precondition',
    (select count(*) from targets t join pg_class c on c.oid=t.oid
      where t.name in ('public.profiles','public.reminders') and c.relkind='r'
        and not c.relispartition and c.relowner=to_regrole('postgres')::oid)=2,
    'profiles/reminders must be ordinary, non-partitioned tables owned by postgres.',
    (select jsonb_agg(jsonb_build_object('table',t.name,'owner',c.relowner::regrole::text,
      'kind',c.relkind,'partition',c.relispartition)) from targets t join pg_class c on c.oid=t.oid)
  union all
  select 'tables_schema','inheritance_rules','precondition',
    not exists(select 1 from pg_inherits where inhrelid in
      (select oid from targets where name in ('public.profiles','public.reminders'))
      or inhparent in(select oid from targets where name in ('public.profiles','public.reminders')))
    and not exists(select 1 from pg_rewrite where ev_class in
      (select oid from targets where name in ('public.profiles','public.reminders'))),
    'No table inheritance/partition attachments or rewrite rules on the two base tables.',null::jsonb
  union all
  select 'tables_schema','columns_types','precondition',
    (select count(*) from attrs where table_name in ('public.profiles','public.reminders'))=10
    and not exists(select 1 from expected_columns e where not exists(select 1 from attrs a
      where a.table_name=e.table_name and a.attname=e.column_name and a.atttypid=e.type_id)),
    'Exactly the 10 audited original columns/types; profiles.updated_at must not already exist.',
    (select jsonb_agg(to_jsonb(a)) from attrs a where table_name in ('public.profiles','public.reminders'))
  union all
  select 'tables_schema','full_name_not_null','precondition',
    exists(select 1 from attrs where table_name='public.profiles' and attname='full_name' and attnotnull),
    'profiles.full_name must remain NOT NULL; no data repair is attempted.',null::jsonb
  union all
  select 'keys','primary_keys','precondition',coalesce((select bool_and(matches) from key_findings),false),
    'Expected profiles(id) and reminders(user_id) single-column validated primary keys.',
    (select jsonb_agg(to_jsonb(k)) from key_findings k)
  union all
  select 'keys','foreign_keys','precondition',coalesce((select bool_and(matches) from fk_findings),false),
    'Expected validated profiles.id -> auth.users.id and reminders.user_id -> profiles.id, ON DELETE CASCADE.',
    (select jsonb_agg(to_jsonb(f)) from fk_findings f)
  union all
  select 'keys','constraint_inventory','inventory',true,
    'Metadata inventory only: inspect every CHECK/FK and inbound reference; expected PK/FK assertions are separate checks.',
    coalesce((select jsonb_agg(jsonb_build_object('name',c.conname,'type',c.contype,
      'source',c.conrelid::regclass::text,'target',c.confrelid::regclass::text,
      'validated',c.convalidated,'definition',pg_get_constraintdef(c.oid,true)) order by c.conrelid,c.conname)
      from pg_constraint c where c.conrelid in(select oid from targets)
        or c.confrelid in(select oid from targets where name in ('public.profiles','public.reminders'))),'[]'::jsonb)
  union all
  select 'defaults','audited_defaults','precondition',coalesce((select bool_and(matches) from default_findings),false),
    'Each default is compared independently. No default/backfill is applied by preflight.',
    (select jsonb_agg(to_jsonb(d)) from default_findings d)
  union all
  select 'rls','enabled_not_forced','precondition',
    (select count(*) from targets t join pg_class c on c.oid=t.oid
      where t.name in ('public.profiles','public.reminders') and c.relrowsecurity and not c.relforcerowsecurity)=2,
    'Both tables require RLS enabled, FORCE RLS false, matching the reviewed signup-owner contract.',
    (select jsonb_agg(jsonb_build_object('table',t.name,'enabled',c.relrowsecurity,'forced',c.relforcerowsecurity))
      from targets t join pg_class c on c.oid=t.oid where t.name in ('public.profiles','public.reminders'))
  union all
  select 'rls','owner_policies','precondition',
    (select count(*) from policy_info where table_name='public.profiles')=3
    and (select count(*) from policy_info where table_name='public.reminders')=1
    and coalesce((select bool_and(matches) from policy_findings),false),
    'Expected authenticated permissive SELECT/INSERT/UPDATE for profiles and ALL for reminders, with owner USING/WITH CHECK.',
    jsonb_build_object('observed',(select jsonb_agg(to_jsonb(p)) from policy_info p),
      'matches',(select jsonb_agg(to_jsonb(p)) from policy_findings p))
  union all
  select 'roles','client_attributes','precondition',
    (select count(*) from client_roles)=2 and not exists(select 1 from client_roles
      where rolsuper or rolbypassrls or rolcreaterole or rolcreatedb or rolreplication),
    'Both client roles must exist and lack SUPERUSER/BYPASSRLS/CREATEROLE/CREATEDB/REPLICATION.',
    (select jsonb_agg(to_jsonb(r)) from client_roles r)
  union all
  select 'roles','membership_paths','precondition',not exists(select 1 from membership_info),
    'v4 expects no OUTGOING membership for anon/authenticated, including NOINHERIT + SET paths. Incoming authenticator membership is normal.',
    coalesce((select jsonb_agg(to_jsonb(m)) from membership_info m),'[]'::jsonb)
  union all
  select 'roles','authenticated_schema_uid','precondition',
    coalesce(has_schema_privilege(to_regrole('authenticated')::oid,to_regnamespace('public')::oid,'USAGE'),false)
    and coalesce(has_schema_privilege(to_regrole('authenticated')::oid,to_regnamespace('auth')::oid,'USAGE'),false)
    and coalesce(has_function_privilege(to_regrole('authenticated')::oid,to_regprocedure('auth.uid()')::oid,'EXECUTE'),false),
    'Authenticated needs USAGE on public/auth and EXECUTE on auth.uid().',null::jsonb
  union all
  select 'roles','no_client_public_create','precondition',not exists(select 1 from client_roles
    where has_schema_privilege(oid,to_regnamespace('public')::oid,'CREATE')),
    'No client CREATE on public; drift requires separate schema privilege review.',null::jsonb
  union all
  select 'roles','operator_ddl_capability','precondition',
    coalesce(has_schema_privilege(current_user,to_regnamespace('public')::oid,'CREATE'),false)
    and coalesce(has_language_privilege(current_user,(select oid from pg_language where lanname='plpgsql'),'USAGE'),false),
    'Operator needs CREATE in public and USAGE on plpgsql; table/function ownership checked separately.',null::jsonb
  union all
  select 'roles','signup_owner_insert','precondition',
    not exists(select 1 from (values
      ('public.profiles','id'),('public.profiles','full_name'),
      ('public.profiles','avatar_url'),('public.profiles','level'),
      ('public.reminders','user_id'),('public.reminders','is_enabled'),
      ('public.reminders','reminder_time'),('public.reminders','days_of_week')
    ) e(table_name,column_name) left join attrs a
      on a.table_name=e.table_name and a.attname=e.column_name
      where not coalesce(has_column_privilege(to_regrole('postgres')::oid,
        a.table_oid,a.attnum,'INSERT'),false)),
    'SECURITY DEFINER signup owner must retain INSERT on every column used by its two existing INSERT statements.',null::jsonb
  union all
  select 'triggers','base_tables_clean','precondition',
    not exists(select 1 from trigger_info where table_name in ('public.profiles','public.reminders')),
    'v4 installs new BEFORE UPDATE triggers only when no non-internal base-table trigger exists.',
    coalesce((select jsonb_agg(to_jsonb(t)) from trigger_info t where table_name in ('public.profiles','public.reminders')),'[]'::jsonb)
  union all
  select 'triggers','signup_binding','precondition',
    (select count(*) from trigger_info where table_name='auth.users')=1
    and exists(select 1 from trigger_info where table_name='auth.users' and tgname='on_auth_user_created'
      and tgfoid=to_regprocedure('public.handle_new_user()')::oid and tgtype=5
      and tgenabled in ('O','A') and tgqual is null),
    'Exactly one enabled, unconditional AFTER INSERT FOR EACH ROW on_auth_user_created -> handle_new_user().',
    coalesce((select jsonb_agg(to_jsonb(t)) from trigger_info t where table_name='auth.users'),'[]'::jsonb)
  union all
  select 'triggers','one_shot_collisions','precondition',
    to_regprocedure('public.guitar_learning_profile_alignment_touch_v1()') is null
    and to_regprocedure('public.guitar_learning_reminders_alignment_touch_v1()') is null
    and not exists(select 1 from pg_policy where polrelid in
      (select oid from targets where name in ('public.profiles','public.reminders'))
      and polname in ('guitar_learning_profiles_owner_guard_v1','guitar_learning_reminders_owner_guard_v1')),
    'No v4 helper/policy name collisions; this is not a rerun or automatic repair.',null::jsonb
  union all
  select 'functions','identity_owner_language','precondition',
    coalesce((select bool_and(oid is not null and type_matches and owner='postgres' and prosecdef and lanname='plpgsql') from known_functions),false),
    'Both known functions must exist, be postgres-owned SECURITY DEFINER plpgsql, and return trigger/event_trigger.',
    (select jsonb_agg(to_jsonb(f)) from known_functions f)
  union all
  select 'functions','rls_search_path','precondition',
    coalesce((select catalog_search_path from known_functions where identity='public.rls_auto_enable()'),false),
    'rls_auto_enable search_path must be pg_catalog. Signup search_path is reported and hardened only by migration.',null::jsonb
  union all
  select 'function_fingerprints','reviewed_sources','precondition',
    coalesce((select bool_and(expected_source_md5 ~ '^[a-f0-9]{32}$'
      and observed_source_md5=expected_source_md5) from known_functions),false),
    'FAIL until independently reviewed source MD5 values are configured. Observed hashes are NOT auto-approved.',
    (select jsonb_agg(jsonb_build_object('function',identity,'expected',expected_source_md5,
      'observed',observed_source_md5)) from known_functions)
  union all
  select 'rpc','reviewed_routes','precondition',not exists(select 1 from routine_findings where not matches),
    'Every visible RPC in confirmed exposed schemas, plus client-callable SECURITY DEFINER anywhere, needs a matching reviewed fingerprint.',
    coalesce((select jsonb_agg(to_jsonb(r)) from routine_findings r),'[]'::jsonb)
  union all
  select 'views','reviewed_routes','precondition',not exists(select 1 from view_findings where not matches),
    'Every client-visible non-system view/materialized view needs independent owner/RLS/write-path review and fingerprint.',
    coalesce((select jsonb_agg(to_jsonb(v)) from view_findings v),'[]'::jsonb)
  union all
  select 'event_triggers','reviewed_functions','precondition',
    not exists(select 1 from event_findings where evtenabled<>'D' and not reviewed),
    'Enabled event-trigger functions need source review; known rls_auto_enable uses its independently reviewed source MD5. Others use reviewed_event_functions.',
    coalesce((select jsonb_agg(to_jsonb(e)) from event_findings e),'[]'::jsonb)
  union all
  select 'grants','revoke_restrict_feasibility','precondition',not exists(select 1 from revoke_blockers),
    'Foreign-grantor or client-granted ACL chains can defeat owner REVOKE/RESTRICT. Stop for review instead of adding CASCADE.',
    coalesce((select jsonb_agg(to_jsonb(a)) from revoke_blockers a),'[]'::jsonb)
  union all
  select 'grants','current_client_acl','current_security',
    not exists(select 1 from current_client_acl where is_grantable or grantee<>'authenticated'
      or not coalesce((object_name='public.profiles' and (
        (privilege_type='SELECT' and column_name in ('id','full_name','avatar_url','level','created_at','updated_at'))
        or (privilege_type='INSERT' and column_name='id')
        or (privilege_type='UPDATE' and column_name in ('full_name','avatar_url'))))
        or (object_name='public.reminders' and (
          (privilege_type='SELECT' and column_name in ('user_id','is_enabled','reminder_time','days_of_week','updated_at'))
          or (privilege_type='INSERT' and column_name in ('user_id','is_enabled','reminder_time','days_of_week'))
          or (privilege_type='UPDATE' and column_name in ('is_enabled','reminder_time','days_of_week')))),false)),
    'Broad current grants are expected findings for migration to remove; FAIL here alone is not a structural preflight blocker. See scope=current_security.',
    coalesce((select jsonb_agg(to_jsonb(a)) from current_client_acl a),'[]'::jsonb)
  union all
  select 'manual_review','dashboard_ref','approval',dashboard_project_ref ~ '^[a-z0-9]{20}$',
    'Confirm actual Development project ref on Dashboard; database name and a copied cluster ID alone do not classify dev/prod.',
    to_jsonb(dashboard_project_ref) from cfg
  union all
  select 'manual_review','exposed_schemas','approval',exposed_schemas_confirmed,
    'Confirm complete API exposed-schema list. public is an unconfirmed starting list, not proof there are no other RPCs.',
    to_jsonb(reviewed_exposed_schemas) from cfg
  union all
  select 'manual_review','indirect_paths','approval',indirect_paths_reviewed,
    'Review invoker wrappers, dynamic SQL, event bodies and indirect/non-exposed call paths; hashes alone do not establish safety.',null::jsonb from cfg
  union all
  select 'manual_review','execution_contract','approval',execution_window_confirmed,
    'Confirm fresh dedicated migration connection, no outer transaction, quiet dev window and whole-file execution. Read-only preflight cannot reserve future DDL locks.',null::jsonb from cfg
  union all
  select 'integration','actual_two_user_jwt','integration',false,
    'NOT RUN by this SQL: real signup, updated_at runtime and two-user JWT Auth/RLS/RPC/view tests remain required after approval/application.',null::jsonb
), normalized as materialized (
  select *,coalesce(passed,false) as ok from checks
), grouped as (
  select group_name,
    case when bool_and(ok) then 'PASS' else 'FAIL' end as status,
    coalesce(string_agg(check_name||': '||reason,' ' order by check_name) filter(where not ok),
      string_agg(check_name||': '||reason,' ' order by check_name)) as reason,
    jsonb_agg(jsonb_build_object('check',check_name,'scope',scope,
      'status',case when ok then 'PASS' else 'FAIL' end,'reason',reason,'observed',details)
      order by check_name) as details
  from normalized group by group_name
)
select '00_summary' as group_name,
  case when bool_and(ok) filter(where scope='precondition') then 'PASS' else 'FAIL' end as status,
  'Summary status covers technical preconditions ONLY. This preflight grants no migration authorization and proves no real-JWT RLS safety.' as reason,
  jsonb_build_object('technical_preconditions_passed',bool_and(ok) filter(where scope='precondition'),
    'failed_technical_checks',coalesce(jsonb_agg(group_name||'.'||check_name order by group_name,check_name)
      filter(where scope='precondition' and not ok),'[]'::jsonb),
    'manual_review_complete',bool_and(ok) filter(where scope='approval'),
    'migration_authorized_by_preflight',false,
    'review_approved_changed',false,'allowlists_changed',false,
    'actual_supabase_jwt_rls_tested',false) as details
from normalized
union all
select group_name,status,reason,details from grouped
order by group_name;
rollback;

-- Local verification: SQL/PLpgSQL parser + 33 PostgreSQL 18.6/PGlite fixture
-- assertions passed (including missing objects/columns/roles, ACL/grant chains,
-- read-only execution, denied identity probe, matching v4 route fingerprints,
-- and rollback of the LOCAL observation GUC). This is NOT a PostgreSQL 17.11
-- Supabase execution or a real-JWT RLS test. Neither preflight nor migration has
-- been executed by the agent on Supabase. No approval/allowlist was auto-filled.

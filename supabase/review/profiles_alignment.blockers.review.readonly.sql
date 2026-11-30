-- GUITAR LEARNING v4: BLOCKER EVIDENCE COLLECTION ONLY (UTF-8).
-- Run manually on confirmed Supabase DEVELOPMENT, SQL Editor role postgres.
-- No DDL/DML, no function/RPC invocation, no SELECT from application/statistics
-- views, no approvals/allowlist writes. CREATE strings below are OUTPUT TEXT.
-- Export the complete single JSON result. Review definitions locally before
-- sharing: function bodies may contain private constants; redact any secrets.
-- pg_depend is NOT a complete call graph for PL/pgSQL/string/dynamic SQL.
-- Dashboard lists below were confirmed by the user; they are observations, NOT
-- RPC/view approvals. Keep migration and existing preflight unchanged.
begin read only;
set local search_path = pg_catalog;
set local statement_timeout = '30s';
set local lock_timeout = '5s';

with recursive
cfg as materialized (
  select array['graphql_public','public']::text[] as dashboard_exposed_schemas,
    array['public','extensions']::text[] as dashboard_extra_search_path,
    7 as reported_event_trigger_count,2 as reported_view_count
), reported_functions(identity,reported_observed_source_md5) as (
  values ('public.handle_new_user()','f1a23724d4ad5e4c8596772299569ca5'),
    ('public.rls_auto_enable()','c44fb229ea8a6b0afd04a0a33261c16c')
), known_event_patterns(event_name,event_type,function_identity,command_tags) as (
  -- Identification candidates from Supabase upstream schema-17.sql, NOT approvals.
  values
    ('issue_graphql_placeholder','sql_drop','extensions.set_graphql_placeholder()',array['DROP EXTENSION']),
    ('issue_pg_cron_access','ddl_command_end','extensions.grant_pg_cron_access()',array['CREATE EXTENSION']),
    ('issue_pg_graphql_access','ddl_command_end','extensions.grant_pg_graphql_access()',array['CREATE EXTENSION']),
    ('issue_pg_net_access','ddl_command_end','extensions.grant_pg_net_access()',array['CREATE EXTENSION']),
    ('pgrst_ddl_watch','ddl_command_end','extensions.pgrst_ddl_watch()',null::text[]),
    ('pgrst_drop_watch','sql_drop','extensions.pgrst_drop_watch()',null::text[])
), roles as materialized (
  select oid,rolname,rolsuper,rolbypassrls,rolinherit
  from pg_roles where rolname in ('anon','authenticated')
), role_paths(root_role,role_oid,path) as (
  select rolname::text,oid,array[oid] from roles
  union all
  select rp.root_role,m.roleid,rp.path||m.roleid from role_paths rp
    join pg_auth_members m on m.member=rp.role_oid where not m.roleid=any(rp.path)
), selected_views as materialized (
  select c.oid,n.nspname,c.relname,c.relowner,c.relkind,c.relacl,c.reloptions,c.relrowsecurity,
    format('%I.%I',n.nspname,c.relname) as identity,
    format('%I.%I',n.nspname,c.relname) in
      ('extensions.pg_stat_statements','extensions.pg_stat_statements_info') as explicitly_reported,
    exists(select 1 from roles r where has_schema_privilege(r.oid,n.oid,'USAGE')
      and (has_any_column_privilege(r.oid,c.oid,'SELECT,INSERT,UPDATE,REFERENCES')
        or has_table_privilege(r.oid,c.oid,'DELETE'))) as matched_preflight_selector
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where c.relkind in ('v','m') and n.nspname !~ '^pg_' and n.nspname<>'information_schema'
    and (format('%I.%I',n.nspname,c.relname) in
      ('extensions.pg_stat_statements','extensions.pg_stat_statements_info')
      or exists(select 1 from roles r where has_schema_privilege(r.oid,n.oid,'USAGE')
        and (has_any_column_privilege(r.oid,c.oid,'SELECT,INSERT,UPDATE,REFERENCES')
          or has_table_privilege(r.oid,c.oid,'DELETE'))))
), view_relation_closure(oid) as (
  select oid from selected_views
  union
  select d.refobjid from view_relation_closure v
    join pg_rewrite rw on rw.ev_class=v.oid
    join pg_depend d on d.classid='pg_rewrite'::regclass and d.objid=rw.oid
      and d.refclassid='pg_class'::regclass
), function_roots(oid) as (
  select to_regprocedure(identity)::oid from reported_functions where to_regprocedure(identity) is not null
  -- The previous preflight assumed public only. Include the now-confirmed
  -- graphql_public/public caller-visible routines to close that coverage gap.
  union select p.oid from pg_proc p join pg_namespace n on n.oid=p.pronamespace cross join cfg
    where p.prokind in ('f','p') and n.nspname=any(cfg.dashboard_exposed_schemas)
      and exists(select 1 from roles r where has_schema_privilege(r.oid,n.oid,'USAGE')
        and has_function_privilege(r.oid,p.oid,'EXECUTE'))
  -- SQL/PLpgSQL text bodies may not record the wrapper->native resolver edge.
  -- Collect known GraphQL resolver overload definitions without invoking them.
  union select p.oid from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='graphql' and p.proname='resolve' and p.prokind='f'
  union select evtfoid from pg_event_trigger
  union select d.refobjid from view_relation_closure v join pg_rewrite rw on rw.ev_class=v.oid
    join pg_depend d on d.classid='pg_rewrite'::regclass and d.objid=rw.oid and d.refclassid='pg_proc'::regclass
  union select t.tgfoid from pg_trigger t join view_relation_closure v on v.oid=t.tgrelid where not t.tgisinternal
), function_closure(oid) as (
  select oid from function_roots
  union
  select d.refobjid from function_closure f join pg_depend d
    on d.classid='pg_proc'::regclass and d.objid=f.oid and d.refclassid='pg_proc'::regclass
), selected_functions as materialized (
  select p.*,n.nspname,l.lanname,p.oid::regprocedure::text as identity
  from function_closure f join pg_proc p on p.oid=f.oid join pg_namespace n on n.oid=p.pronamespace
    join pg_language l on l.oid=p.prolang where p.prokind in ('f','p')
), objects(classid,objid) as (
  select 'pg_proc'::regclass::oid,oid from selected_functions
  union select 'pg_class'::regclass::oid,oid from view_relation_closure
  union select 'pg_event_trigger'::regclass::oid,oid from pg_event_trigger
  union select 'pg_rewrite'::regclass::oid,rw.oid from pg_rewrite rw join view_relation_closure v on v.oid=rw.ev_class
  union select 'pg_trigger'::regclass::oid,t.oid from pg_trigger t join view_relation_closure v on v.oid=t.tgrelid
), extension_members as materialized (
  select d.classid,d.objid,e.extname,e.extversion,e.extowner::regrole::text as extension_owner,
    n.nspname as extension_schema,d.deptype
  from pg_depend d join pg_extension e on d.refclassid='pg_extension'::regclass and d.refobjid=e.oid
    join pg_namespace n on n.oid=e.extnamespace
  where d.deptype='e' and (d.classid,d.objid) in(select classid,objid from objects)
), event_report as materialized (
  select e.evtname,e.evtevent,e.evttags,e.evtenabled,
    e.evtowner::regrole::text as event_owner,e.evtfoid::regprocedure::text as function_identity,
    p.proowner::regrole::text as function_owner,
    format('CREATE EVENT TRIGGER %I ON %s%s EXECUTE FUNCTION %s;',e.evtname,e.evtevent,
      case when cardinality(e.evttags)>0 then ' WHEN TAG IN ('||
        (select string_agg(quote_literal(t.tag),', ' order by t.position)
          from unnest(e.evttags) with ordinality t(tag,position))||')' else '' end,
      e.evtfoid::regprocedure::text) as definition_text_not_executed,
    case when k.event_name is not null and e.evtevent=k.event_type
      and e.evtfoid::regprocedure::text=k.function_identity
      and e.evttags is not distinct from k.command_tags
      and e.evtowner::regrole::text='supabase_admin' and p.proowner::regrole::text='supabase_admin'
      then 'SUPABASE_PLATFORM_CANDIDATE_REVIEW_BODY_AND_BUILD'
      when e.evtfoid=to_regprocedure('public.rls_auto_enable()')::oid
        then 'APPLICATION_RLS_AUTOMATION_SOURCE_REVIEW_REQUIRED'
      else 'UNCLASSIFIED_REQUIRES_REVIEW' end as identification,
    md5(pg_get_functiondef(p.oid)) as event_function_definition_fingerprint,
    exists(select 1 from unnest(coalesce(e.evttags,array[
      'ALTER TABLE','CREATE FUNCTION','ALTER FUNCTION','CREATE TRIGGER','CREATE POLICY','GRANT','REVOKE'])) t(tag)
      where t.tag in ('ALTER TABLE','CREATE FUNCTION','ALTER FUNCTION','CREATE TRIGGER','CREATE POLICY','GRANT','REVOKE'))
      and e.evtenabled in ('O','A') and e.evtevent in ('ddl_command_start','ddl_command_end')
      as tags_may_cover_v4_ddl_requires_body_review
  from pg_event_trigger e join pg_proc p on p.oid=e.evtfoid
    left join known_event_patterns k on k.event_name=e.evtname
), function_report as materialized (
  select p.oid,p.identity,p.nspname,p.proowner::regrole::text as owner,p.lanname,
    p.prorettype::regtype::text as return_type,p.prosecdef,p.proconfig,p.proacl,
    p.provolatile,p.proleakproof,p.probin,
    pg_get_functiondef(p.oid) as complete_definition,p.prosrc as complete_catalog_source,
    md5(p.prosrc) as observed_source_md5,
    md5(pg_get_functiondef(p.oid)) as definition_fingerprint,
    r.reported_observed_source_md5,
    case when r.identity is null then null
      else md5(p.prosrc)=r.reported_observed_source_md5 end as matches_reported_observation_not_approval,
    md5(jsonb_build_object('definition',pg_get_functiondef(p.oid),'owner',p.proowner,'acl',p.proacl,
      'anon_execute',has_function_privilege(to_regrole('anon')::oid,p.oid,'EXECUTE'),
      'authenticated_execute',has_function_privilege(to_regrole('authenticated')::oid,p.oid,'EXECUTE'))::text)
      as v4_rpc_fingerprint_if_applicable,
    case when p.prorettype in ('trigger'::regtype,'event_trigger'::regtype)
      then 'TRIGGER_CONTEXT_REQUIRED_NOT_ORDINARY_DIRECT_RPC' else 'REVIEW_EXPOSED_SCHEMA_SIGNATURE_AND_EXECUTE' end as call_context,
    jsonb_build_object(
      'execute_token',p.prosrc ~* '(^|[^a-z_])execute([^a-z_]|$)',
      'format_token',p.prosrc ~* '(^|[^a-z_])format[[:space:]]*\(',
      'profiles_or_reminders_text',p.prosrc ~* '(profiles|reminders)',
      'external_or_privilege_tokens',p.prosrc ~* '(dblink|net[.]|http_|set[[:space:]]+role|set_config|security[[:space:]]+definer)',
      'limitation','Lexical hints only: comments/strings can match; absence is NOT a complete dynamic-call analysis.') as source_review_hints,
    coalesce((select jsonb_agg(to_jsonb(m)) from extension_members m
      where m.classid='pg_proc'::regclass and m.objid=p.oid),'[]'::jsonb) as extension_membership,
    coalesce((select jsonb_agg(jsonb_build_object('role',r.rolname,
      'schema_usage',has_schema_privilege(r.oid,p.pronamespace,'USAGE'),
      'execute',has_function_privilege(r.oid,p.oid,'EXECUTE'),
      'schema_in_dashboard_exposed_list',case when cfg.dashboard_exposed_schemas is null then null
        else p.nspname=any(cfg.dashboard_exposed_schemas) end)) from roles r cross join cfg),'[]'::jsonb) as client_access,
    coalesce((select jsonb_agg(jsonb_build_object('grantor',x.grantor::regrole::text,
      'grantee',case when x.grantee=0 then 'PUBLIC' else x.grantee::regrole::text end,
      'privilege',x.privilege_type,'grantable',x.is_grantable))
      from aclexplode(case when p.proacl is null then acldefault('f',p.proowner)
        when cardinality(p.proacl)>0 then p.proacl else null::aclitem[] end) x),'[]'::jsonb) as effective_acl_entries
  from selected_functions p left join reported_functions r on r.identity=p.identity
), view_report as materialized (
  select v.*,pg_get_viewdef(v.oid,true) as complete_select_definition,
    case when v.relkind='v' then format('CREATE VIEW %s AS %s',v.identity,pg_get_viewdef(v.oid,true))
      else format('CREATE MATERIALIZED VIEW %s AS %s',v.identity,pg_get_viewdef(v.oid,true)) end
      as definition_text_not_executed_options_and_owner_reported_separately,
    v.relowner::regrole::text as owner,
    pg_relation_is_updatable(v.oid,false) as updatable_mask_without_triggers,
    md5(jsonb_build_object('definition',pg_get_viewdef(v.oid,true),'owner',v.relowner,'acl',v.relacl,
      'options',v.reloptions,'column_acls',(select jsonb_agg(jsonb_build_array(a.attname,a.attacl) order by a.attnum)
        from pg_attribute a where a.attrelid=v.oid and a.attnum>0 and not a.attisdropped))::text) as v4_view_fingerprint,
    coalesce((select jsonb_agg(to_jsonb(m)) from extension_members m
      where m.classid='pg_class'::regclass and m.objid=v.oid),'[]'::jsonb) as extension_membership,
    case when exists(select 1 from extension_members m where m.classid='pg_class'::regclass
      and m.objid=v.oid and m.extname='pg_stat_statements')
      then 'EXTENSION_MEMBER_STATS_VIEW_REVIEW_DEFINITION_ACCESS_AND_EXPOSURE'
      else 'NO_EXTENSION_MEMBERSHIP_PROOF_DO_NOT_CLASSIFY_FROM_NAME' end as identification,
    coalesce((select jsonb_agg(jsonb_build_object('column',a.attname,'type',format_type(a.atttypid,a.atttypmod),
      'acl',a.attacl)) from pg_attribute a where a.attrelid=v.oid and a.attnum>0 and not a.attisdropped),'[]'::jsonb) as columns,
    coalesce((select jsonb_agg(jsonb_build_object('name',rw.rulename,'definition',pg_get_ruledef(rw.oid,true)))
      from pg_rewrite rw where rw.ev_class=v.oid),'[]'::jsonb) as all_rules,
    coalesce((select jsonb_agg(jsonb_build_object('name',t.tgname,'definition',pg_get_triggerdef(t.oid,true),
      'enabled',t.tgenabled,'function',t.tgfoid::regprocedure::text)) from pg_trigger t
      where t.tgrelid=v.oid and not t.tgisinternal),'[]'::jsonb) as noninternal_triggers,
    coalesce((select jsonb_agg(jsonb_build_object('role',r.rolname,
      'schema_usage',has_schema_privilege(r.oid,to_regnamespace(v.nspname)::oid,'USAGE'),
      'table_select',has_table_privilege(r.oid,v.oid,'SELECT'),
      'any_column_select',has_any_column_privilege(r.oid,v.oid,'SELECT'),
      'any_insert',has_any_column_privilege(r.oid,v.oid,'INSERT'),
      'any_update',has_any_column_privilege(r.oid,v.oid,'UPDATE'),
      'delete',has_table_privilege(r.oid,v.oid,'DELETE'),
      'pg_read_all_stats',pg_has_role(r.oid,to_regrole('pg_read_all_stats')::oid,'USAGE'),
      'schema_in_dashboard_exposed_list',case when cfg.dashboard_exposed_schemas is null then null
        else v.nspname=any(cfg.dashboard_exposed_schemas) end)) from roles r cross join cfg),'[]'::jsonb) as client_access
  from selected_views v
), dependency_report as materialized (
  select d.classid::regclass::text as object_catalog,d.objid,d.objsubid,
    pg_describe_object(d.classid,d.objid,d.objsubid) as object_description,
    d.refclassid::regclass::text as referenced_catalog,d.refobjid,d.refobjsubid,
    pg_describe_object(d.refclassid,d.refobjid,d.refobjsubid) as referenced_description,d.deptype,
    (d.classid,d.objid) in(select classid,objid from objects) as forward_edge,
    (d.refclassid,d.refobjid) in(select classid,objid from objects) as reverse_edge
  from pg_depend d where (d.classid,d.objid) in(select classid,objid from objects)
    or (d.refclassid,d.refobjid) in(select classid,objid from objects)
), api_setting_hints as materialized (
  select coalesce(r.rolname,'ALL_ROLES') as role_name,
    coalesce(db.datname,'ALL_DATABASES') as database_name,o.setting
  from pg_db_role_setting s left join pg_roles r on r.oid=s.setrole
    left join pg_database db on db.oid=s.setdatabase
    cross join lateral unnest(s.setconfig) o(setting)
  where s.setdatabase in (0,(select oid from pg_database where datname=current_database()))
    and (s.setrole=0 or r.rolname in ('authenticator','anon','authenticated'))
    and split_part(o.setting,'=',1) in
      ('pgrst.db_schemas','pgrst.db_extra_search_path','pgrst.db_pre_config','pgrst.db_pre_request')
)
select jsonb_pretty(jsonb_build_object(
  'collection',jsonb_build_object('database',current_database(),'operator',current_user,
    'version',version(),'read_only',current_setting('transaction_read_only'),
    'server_encoding',current_setting('server_encoding'),'client_encoding',current_setting('client_encoding'),
    'migration_executed',false,'ddl_executed',false,'approval_granted',false,
    'counts',jsonb_build_object('known_functions_found',(select count(*) from function_report where reported_observed_source_md5 is not null),
      'event_triggers_found',(select count(*) from event_report),
      'reported_views_found',(select count(*) from selected_views where explicitly_reported),
      'current_preflight_view_matches',(select count(*) from selected_views where matched_preflight_selector)),
    'capture_matches_reported_counts',(select count(*) from event_report)=cfg.reported_event_trigger_count
      and (select count(*) from selected_views where explicitly_reported)=cfg.reported_view_count
      and (select count(*) from function_report where reported_observed_source_md5 is not null)=2),
  'known_functions_expected_presence',(select jsonb_agg(jsonb_build_object('identity',r.identity,
    'exists',to_regprocedure(r.identity) is not null,'reported_observed_source_md5',r.reported_observed_source_md5)) from reported_functions r),
  'functions_complete_definitions',coalesce((select jsonb_agg(to_jsonb(f) order by f.identity) from function_report f),'[]'::jsonb),
  'event_triggers_complete_bindings',coalesce((select jsonb_agg(to_jsonb(e) order by e.evtname) from event_report e),'[]'::jsonb),
  'views_complete_definitions',coalesce((select jsonb_agg(to_jsonb(v) order by v.identity) from view_report v),'[]'::jsonb),
  'catalog_dependencies',coalesce((select jsonb_agg(to_jsonb(d)) from dependency_report d),'[]'::jsonb),
  'relation_dependency_closure',coalesce((select jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,
    'kind',c.relkind,'owner',c.relowner::regrole::text,'rls',c.relrowsecurity))
    from view_relation_closure v join pg_class c on c.oid=v.oid),'[]'::jsonb),
  'function_to_application_relation_edges',coalesce((select jsonb_agg(jsonb_build_object(
    'function',d.objid::regprocedure::text,'relation',d.refobjid::regclass::text))
    from pg_depend d where d.classid='pg_proc'::regclass and d.objid in(select oid from function_closure)
      and d.refclassid='pg_class'::regclass
      and d.refobjid in(to_regclass('public.profiles')::oid,to_regclass('public.reminders')::oid)),'[]'::jsonb),
  'client_role_memberships',coalesce((select jsonb_agg(jsonb_build_object('root',rp.root_role,
    'member',m.member::regrole::text,'parent',m.roleid::regrole::text,'options',to_jsonb(m)))
    from role_paths rp join pg_auth_members m on m.member=rp.role_oid),'[]'::jsonb),
  'api_settings_evidence',jsonb_build_object('dashboard_exposed_schemas',cfg.dashboard_exposed_schemas,
    'dashboard_extra_search_path',cfg.dashboard_extra_search_path,
    'dashboard_confirmed',cfg.dashboard_exposed_schemas is not null and cfg.dashboard_extra_search_path is not null,
    'dashboard_evidence_source','User confirmed the displayed Development Data API Settings; agent browser inventory was empty.',
    'previous_preflight_assumed_exposed_schemas',jsonb_build_array('public'),
    'new_coverage_required',jsonb_build_array('graphql_public routines and indirect resolver calls'),
    'current_session_db_schemas_hint',current_setting('pgrst.db_schemas',true),
    'current_session_extra_search_path_hint',current_setting('pgrst.db_extra_search_path',true),
    'role_database_setting_hints',coalesce((select jsonb_agg(to_jsonb(h)) from api_setting_hints h),'[]'::jsonb),
    'hints_are_authoritative_dashboard_verification',false,
    'note','Exposed schemas differ from extra search path. SQL-session/role hints may differ from runtime PostgREST environment/cache. Confirm Dashboard explicitly.'),
  'exposed_nontrigger_routines_collected',coalesce((select jsonb_agg(jsonb_build_object(
    'function',f.identity,'schema',f.nspname,'owner',f.owner,'security_definer',f.prosecdef,
    'v4_rpc_fingerprint',f.v4_rpc_fingerprint_if_applicable,'client_access',f.client_access))
    from function_report f where f.nspname=any(cfg.dashboard_exposed_schemas)
      and f.return_type not in ('trigger','event_trigger')),'[]'::jsonb),
  'review_limitations',jsonb_build_array(
    'Identification candidates are not allowlist entries or safety approval.',
    'Absence of catalog dependencies does not exclude dynamic SQL, string SQL or indirect external calls.',
    'C/internal function definitions identify a symbol/library, not the full native implementation.',
    'Statistics view rows and SQL query text were NOT read.',
    'No actual anon/authenticated/JWT request or application function call was performed.')
)) as blocker_evidence
from cfg;
rollback;

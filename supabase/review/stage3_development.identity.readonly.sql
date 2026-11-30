-- DEVELOPMENT ONLY: known identity snapshot, not part of portable Core/Storage.
-- No approval, DDL/DML or application function invocation. Do not use on Production.
BEGIN READ ONLY;
SET LOCAL statement_timeout = '15s';
WITH identity AS (
  SELECT current_database() AS database_name, current_user AS operator,
    current_setting('server_version_num')::integer AS version_num,
    current_setting('server_encoding') AS server_encoding,
    current_setting('client_encoding') AS client_encoding,
    current_setting('session_replication_role') AS replication_role,
    system_identifier::text AS cluster_id FROM pg_catalog.pg_control_system()
)
SELECT jsonb_build_object(
  'scope','Development identity only; matching values are NOT migration approval.',
  'dashboard_ref_to_confirm','tegpwgotenoqisbwigqv',
  'observed',to_jsonb(i),
  'checks',jsonb_build_array(
    jsonb_build_object('check','database_operator','status',CASE WHEN database_name='postgres' AND operator='postgres' THEN 'PASS' ELSE 'FAIL' END,
      'reason','Expected postgres database/operator on reviewed Supabase target.'),
    jsonb_build_object('check','cluster','status',CASE WHEN cluster_id='7692130048193495360' THEN 'PASS' ELSE 'FAIL' END,
      'reason','Expected historical Development cluster; a mismatch needs fresh operator confirmation.'),
    jsonb_build_object('check','version','status',CASE WHEN version_num=170011 THEN 'PASS' ELSE 'FAIL' END,
      'reason','Historical snapshot 17.11/170011. An upgrade requires review and recording the new exact version, not deleting migration guards.'),
    jsonb_build_object('check','utf8_origin','status',CASE WHEN server_encoding='UTF8' AND client_encoding='UTF8' AND replication_role='origin' THEN 'PASS' ELSE 'FAIL' END,
      'reason','Required UTF8 and normal trigger execution.'),
    jsonb_build_object('check','dashboard_project_environment','status','MANUAL',
      'reason','Operator must independently confirm Development project ref in Dashboard; SQL cannot classify dev/prod by database name.')
  )
) AS stage3_development_identity FROM identity i;
ROLLBACK;

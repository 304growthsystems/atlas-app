begin;
create extension if not exists pgtap;
select no_plan();

select has_table('public','client_service_reports','report identity exists');
select has_table('public','client_service_report_snapshots','immutable snapshots exist');
select has_table('public','client_service_report_events','immutable report events exist');
select has_table('public','client_service_report_operations','replay ledger exists');
select has_function('public','get_client_service_reporting_options',
  array['uuid','integer'],'bounded provider options RPC exists');
select has_function('public','preview_client_service_report',
  array['uuid','text','date','date','integer'],'bounded live preview RPC exists');
select has_function('public','finalize_client_service_report',
  array['uuid','text','date','date','integer','text','text','bigint','uuid'],
  'stale- and replay-safe finalization RPC exists');
select has_function('public','get_finalized_client_service_reports',
  array['uuid','integer'],'bounded finalized history RPC exists');

select ok((select pg_catalog.bool_and(
  not pg_catalog.has_table_privilege('authenticated', table_name, 'select')
  and not pg_catalog.has_table_privilege('authenticated', table_name, 'insert')
  and not pg_catalog.has_table_privilege('authenticated', table_name, 'update')
  and not pg_catalog.has_table_privilege('authenticated', table_name, 'delete')
  and not pg_catalog.has_table_privilege('service_role', table_name, 'select')
) from (values
  ('public.client_service_reports'),
  ('public.client_service_report_snapshots'),
  ('public.client_service_report_events'),
  ('public.client_service_report_operations')
) as private_table(table_name)), 'application roles have no direct report table privileges');
select function_privs_are('public','preview_client_service_report',
  array['uuid','text','date','date','integer'],
  'authenticated',array['EXECUTE'],'preview execution is authenticated-only');
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.client_service_report_preview_internal(uuid,uuid,text,date,date,integer)',
  'EXECUTE'
), 'raw internal preview remains private');

insert into auth.users(
  id,instance_id,aud,role,email,encrypted_password,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) values
  ('d9100000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','report-owner@local.test','x','{}','{}',now(),now()),
  ('d9100000-0000-4000-8000-000000000002','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','report-provider@local.test','x','{}','{}',now(),now()),
  ('d9100000-0000-4000-8000-000000000003','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','report-limited@local.test','x','{}','{}',now(),now()),
  ('d9100000-0000-4000-8000-000000000004','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','report-foreign@local.test','x','{}','{}',now(),now()),
  ('d9100000-0000-4000-8000-000000000005','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','report-no-core@local.test','x','{}','{}',now(),now()),
  ('d9100000-0000-4000-8000-000000000006','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','report-no-service@local.test','x','{}','{}',now(),now()),
  ('d9100000-0000-4000-8000-000000000007','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','report-no-reporting@local.test','x','{}','{}',now(),now());

insert into public.organizations(id,name,timezone,status,timezone_confirmed) values
  ('d9200000-0000-4000-8000-000000000001','Report Client','America/New_York','active',true),
  ('d9200000-0000-4000-8000-000000000002','Report Provider','America/New_York','active',true),
  ('d9200000-0000-4000-8000-000000000003','Foreign Client','America/Chicago','active',true);
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
  ('d9100000-0000-4000-8000-000000000001','Report Owner',
    'report-owner@local.test','d9200000-0000-4000-8000-000000000001','active'),
  ('d9100000-0000-4000-8000-000000000002','Report Provider',
    'report-provider@local.test','d9200000-0000-4000-8000-000000000001','active'),
  ('d9100000-0000-4000-8000-000000000003','Limited Provider',
    'report-limited@local.test','d9200000-0000-4000-8000-000000000001','active'),
  ('d9100000-0000-4000-8000-000000000004','Foreign Owner',
    'report-foreign@local.test','d9200000-0000-4000-8000-000000000003','active'),
  ('d9100000-0000-4000-8000-000000000005','No Core Provider',
    'report-no-core@local.test','d9200000-0000-4000-8000-000000000001','active'),
  ('d9100000-0000-4000-8000-000000000006','No Service Provider',
    'report-no-service@local.test','d9200000-0000-4000-8000-000000000001','active'),
  ('d9100000-0000-4000-8000-000000000007','No Reporting Provider',
    'report-no-reporting@local.test','d9200000-0000-4000-8000-000000000001','active');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('d9300000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000001','owner','active'),
  ('d9300000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000002',
    'd9100000-0000-4000-8000-000000000002','owner','active'),
  ('d9300000-0000-4000-8000-000000000003','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000002','administrator','archived'),
  ('d9300000-0000-4000-8000-000000000004','d9200000-0000-4000-8000-000000000002',
    'd9100000-0000-4000-8000-000000000003','owner','active'),
  ('d9300000-0000-4000-8000-000000000005','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000003','administrator','archived'),
  ('d9300000-0000-4000-8000-000000000006','d9200000-0000-4000-8000-000000000003',
    'd9100000-0000-4000-8000-000000000004','owner','active'),
  ('d9300000-0000-4000-8000-000000000007','d9200000-0000-4000-8000-000000000002',
    'd9100000-0000-4000-8000-000000000005','owner','active'),
  ('d9300000-0000-4000-8000-000000000008','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000005','administrator','archived'),
  ('d9300000-0000-4000-8000-000000000009','d9200000-0000-4000-8000-000000000002',
    'd9100000-0000-4000-8000-000000000006','owner','active'),
  ('d9300000-0000-4000-8000-000000000010','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000006','administrator','archived'),
  ('d9300000-0000-4000-8000-000000000011','d9200000-0000-4000-8000-000000000002',
    'd9100000-0000-4000-8000-000000000007','owner','active'),
  ('d9300000-0000-4000-8000-000000000012','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000007','administrator','archived');
insert into public.organization_client_operations_entitlements(organization_id,enabled)
values ('d9200000-0000-4000-8000-000000000001',true)
on conflict (organization_id) do update set enabled=excluded.enabled;

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values (
  'd9400000-0000-4000-8000-000000000001',
  'd9200000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
  array['client_core','client_requests','reporting','service_delivery']::public.managed_service_scope[],
  'active'
);
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values
  ('d9500000-0000-4000-8000-000000000001','d9400000-0000-4000-8000-000000000001',
    'd9200000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000002','d9300000-0000-4000-8000-000000000002',
    'd9300000-0000-4000-8000-000000000003','administrator',
    array['client_core','client_requests','reporting','service_delivery']::public.managed_service_scope[],
    'active'),
  ('d9500000-0000-4000-8000-000000000002','d9400000-0000-4000-8000-000000000001',
    'd9200000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000003','d9300000-0000-4000-8000-000000000004',
    'd9300000-0000-4000-8000-000000000005','administrator',
    array['client_core','reporting','service_delivery']::public.managed_service_scope[],
    'active'),
  ('d9500000-0000-4000-8000-000000000003','d9400000-0000-4000-8000-000000000001',
    'd9200000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000005','d9300000-0000-4000-8000-000000000007',
    'd9300000-0000-4000-8000-000000000008','administrator',
    array['client_requests','reporting','service_delivery']::public.managed_service_scope[],
    'active'),
  ('d9500000-0000-4000-8000-000000000004','d9400000-0000-4000-8000-000000000001',
    'd9200000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000006','d9300000-0000-4000-8000-000000000009',
    'd9300000-0000-4000-8000-000000000010','administrator',
    array['client_core','client_requests','reporting']::public.managed_service_scope[],
    'active'),
  ('d9500000-0000-4000-8000-000000000005','d9400000-0000-4000-8000-000000000001',
    'd9200000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9100000-0000-4000-8000-000000000007','d9300000-0000-4000-8000-000000000011',
    'd9300000-0000-4000-8000-000000000012','administrator',
    array['client_core','client_requests','service_delivery']::public.managed_service_scope[],
    'active');
update public.profiles set active_managed_service_assignment_id =
  case id
    when 'd9100000-0000-4000-8000-000000000002' then 'd9500000-0000-4000-8000-000000000001'::uuid
    when 'd9100000-0000-4000-8000-000000000003' then 'd9500000-0000-4000-8000-000000000002'::uuid
    when 'd9100000-0000-4000-8000-000000000005' then 'd9500000-0000-4000-8000-000000000003'::uuid
    when 'd9100000-0000-4000-8000-000000000006' then 'd9500000-0000-4000-8000-000000000004'::uuid
    when 'd9100000-0000-4000-8000-000000000007' then 'd9500000-0000-4000-8000-000000000005'::uuid
  end
where id in (
  'd9100000-0000-4000-8000-000000000002','d9100000-0000-4000-8000-000000000003',
  'd9100000-0000-4000-8000-000000000005','d9100000-0000-4000-8000-000000000006',
  'd9100000-0000-4000-8000-000000000007'
);

create temporary table report_clock on commit drop as
select pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date as today;
grant select on report_clock to authenticated;
insert into public.service_definitions(id,organization_id,code,name,status) values
  ('d9600000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000001',
    'managed_care','Managed Care','active'),
  ('d9600000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'missing_care','Missing Care','active');
insert into public.clients(
  id,organization_id,name,normalized_name,status,primary_account_owner_membership_id
) values ('d9700000-0000-4000-8000-000000000001',
  'd9200000-0000-4000-8000-000000000001','Reporting Client','reporting client',
  'active','d9300000-0000-4000-8000-000000000001');
insert into public.client_services(
  id,organization_id,client_id,service_definition_id,status,
  primary_owner_membership_id,started_on
) values
  ('d9800000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000001',
    'd9700000-0000-4000-8000-000000000001','d9600000-0000-4000-8000-000000000001',
    'active','d9300000-0000-4000-8000-000000000001',(select today-30 from report_clock)),
  ('d9800000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9700000-0000-4000-8000-000000000001','d9600000-0000-4000-8000-000000000002',
    'active','d9300000-0000-4000-8000-000000000001',(select today-30 from report_clock));
insert into public.client_service_events(
  id,organization_id,client_service_id,actor_membership_id,event_type,new_values,created_at
) values
  ('d9900000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000001',
    'd9800000-0000-4000-8000-000000000001','d9300000-0000-4000-8000-000000000001',
    'activated','{"status":"active"}',
    ((select today-20 from report_clock)::timestamp at time zone 'America/New_York')),
  ('d9900000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9800000-0000-4000-8000-000000000002','d9300000-0000-4000-8000-000000000001',
    'activated','{"status":"active"}',
    ((select today-20 from report_clock)::timestamp at time zone 'America/New_York'));
insert into public.service_obligations(
  id,organization_id,client_service_id,code,title,status,schedule_type,anchor_on
) values
  ('da000000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000001',
    'd9800000-0000-4000-8000-000000000001','report_once','Report Once','active','one_time',
    (select today-2 from report_clock)),
  ('da000000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9800000-0000-4000-8000-000000000002','missing_once','Missing Once','active','one_time',
    (select today-2 from report_clock));
insert into public.service_obligation_events(
  id,organization_id,service_obligation_id,actor_membership_id,event_type,new_values,created_at
) values
  ('da100000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000001',
    'da000000-0000-4000-8000-000000000001','d9300000-0000-4000-8000-000000000001',
    'activated','{"status":"active"}',
    ((select today-10 from report_clock)::timestamp at time zone 'America/New_York')),
  ('da100000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'da000000-0000-4000-8000-000000000002','d9300000-0000-4000-8000-000000000001',
    'activated','{"status":"active"}',
    ((select today-10 from report_clock)::timestamp at time zone 'America/New_York'));
insert into public.service_obligation_occurrences(
  id,organization_id,service_obligation_id,client_service_id,scheduled_on,status,
  obligation_code_snapshot,obligation_title_snapshot,schedule_type_snapshot,
  anchor_on_snapshot,satisfied_at
) values ('da200000-0000-4000-8000-000000000001',
  'd9200000-0000-4000-8000-000000000001','da000000-0000-4000-8000-000000000001',
  'd9800000-0000-4000-8000-000000000001',(select today-2 from report_clock),
  'satisfied','report_once','Report Once','one_time',(select today-2 from report_clock),
  ((select today-2 from report_clock)::timestamp at time zone 'America/New_York'));
insert into public.service_occurrence_resolution_evidence(
  id,organization_id,occurrence_id,actor_membership_id,resolution_type,summary,created_at
) values ('da300000-0000-4000-8000-000000000001',
  'd9200000-0000-4000-8000-000000000001','da200000-0000-4000-8000-000000000001',
  'd9300000-0000-4000-8000-000000000001','manual_completion','Completed safely.',
  ((select today-2 from report_clock)::timestamp at time zone 'America/New_York'));

insert into public.service_delivery_playbooks(
  id,organization_id,service_definition_id,created_by_membership_id
) values ('da400000-0000-4000-8000-000000000001',
  'd9200000-0000-4000-8000-000000000001','d9600000-0000-4000-8000-000000000001',
  'd9300000-0000-4000-8000-000000000001');
insert into public.service_delivery_playbook_versions(
  id,organization_id,playbook_id,version_number,state,revision,name,
  created_by_membership_id
) values ('da500000-0000-4000-8000-000000000001',
  'd9200000-0000-4000-8000-000000000001','da400000-0000-4000-8000-000000000001',
  1,'draft',1,'Reporting Playbook','d9300000-0000-4000-8000-000000000001');
select set_config('atlas.service_playbook_mutation','allowed',true);
insert into public.service_delivery_playbook_request_templates(
  id,organization_id,playbook_version_id,family_code,kind,title,instructions,
  channel,sensitivity,first_due_offset_days,responsible_role,display_order
) values
  ('da600000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000001',
    'da500000-0000-4000-8000-000000000001','standard_approval','approval',
    'Standard approval','Approve standard work.','email','standard',0,'owner',1),
  ('da600000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'da500000-0000-4000-8000-000000000001','restricted_approval','approval',
    'Restricted approval','Approve restricted work.','email','restricted',0,'owner',2);
update public.service_delivery_playbook_versions
set state='active',revision=2,
  activated_by_membership_id='d9300000-0000-4000-8000-000000000001',
  activated_at=((select today-20 from report_clock)::timestamp at time zone 'America/New_York'),
  updated_at=pg_catalog.transaction_timestamp()+interval '1 microsecond'
where id='da500000-0000-4000-8000-000000000001';
insert into public.service_delivery_playbook_applications(
  id,organization_id,playbook_version_id,client_service_id,
  primary_owner_membership_id,first_due_on,applied_by_membership_id,applied_at
) values ('da700000-0000-4000-8000-000000000001',
  'd9200000-0000-4000-8000-000000000001','da500000-0000-4000-8000-000000000001',
  'd9800000-0000-4000-8000-000000000001','d9300000-0000-4000-8000-000000000001',
  (select today-7 from report_clock),'d9300000-0000-4000-8000-000000000003',
  ((select today-7 from report_clock)::timestamp at time zone 'America/New_York'));
insert into public.client_requests(
  id,organization_id,client_id,kind,title,instructions,created_by_membership_id,
  responsible_owner_membership_id,channel,due_on,sensitivity,state,version,
  response_outcome,response_note,response_recorded_by_membership_id,received_at,
  resolved_by_membership_id,resolved_at,source_system,source_reference
) values
  ('da800000-0000-4000-8000-000000000001','d9200000-0000-4000-8000-000000000001',
    'd9700000-0000-4000-8000-000000000001','approval','Standard approval','Approve standard work.',
    'd9300000-0000-4000-8000-000000000003','d9300000-0000-4000-8000-000000000001',
    'email',(select today-1 from report_clock),'standard','resolved',3,'approved','Approved.',
    'd9300000-0000-4000-8000-000000000001',now()-interval '2 days',
    'd9300000-0000-4000-8000-000000000003',now()-interval '1 day',
    'atlas.playbook','report-standard'),
  ('da800000-0000-4000-8000-000000000002','d9200000-0000-4000-8000-000000000001',
    'd9700000-0000-4000-8000-000000000001','approval','Restricted secret','Do not expose.',
    'd9300000-0000-4000-8000-000000000003','d9300000-0000-4000-8000-000000000001',
    'email',(select today-1 from report_clock),'restricted','requested',1,
    null,null,null,null,null,null,'atlas.playbook','report-restricted');
insert into public.service_delivery_playbook_application_requests(
  organization_id,application_id,playbook_version_id,template_id,client_request_id
) values
  ('d9200000-0000-4000-8000-000000000001','da700000-0000-4000-8000-000000000001',
    'da500000-0000-4000-8000-000000000001','da600000-0000-4000-8000-000000000001',
    'da800000-0000-4000-8000-000000000001'),
  ('d9200000-0000-4000-8000-000000000001','da700000-0000-4000-8000-000000000001',
    'da500000-0000-4000-8000-000000000001','da600000-0000-4000-8000-000000000002',
    'da800000-0000-4000-8000-000000000002');

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','d9100000-0000-4000-8000-000000000002',true);
create temporary table report_options on commit drop as
select * from public.get_client_service_reporting_options(
  'd9200000-0000-4000-8000-000000000001',100
);
select is((select count(*) from report_options),2::bigint,
  'fully scoped provider receives bounded report targets');
select ok((select pg_catalog.bool_and(
  client_service_key ~ '^msp1_[0-9a-f]{64}$'
  and current_report_revision=0 and not is_truncated
) from report_options), 'options expose opaque targets and current revisions');

create temporary table report_preview on commit drop as
select * from public.preview_client_service_report(
  'd9200000-0000-4000-8000-000000000001',
  (select client_service_key from report_options where service_code='managed_care'),
  (select today-7 from report_clock),(select today from report_clock),100
);
select ok((select expected_occurrence_count=1
  and materialized_occurrence_count=1 and missing_occurrence_count=0
  and satisfied_occurrence_count=1 and on_time_satisfied_count=1
  and standard_request_count=1 and resolved_request_count=1
  and request_lineage_available and priority_code='healthy'
  and evaluated_source_count=3 and not is_truncated and evaluation_complete
  from report_preview), 'preview derives exact complete Service and standard Request evidence');
select ok(not exists(select 1 from report_preview
  where pg_catalog.row_to_json(report_preview)::text ~* 'Restricted secret|Do not expose'),
  'restricted Requests are omitted rather than redacted or counted');
select ok(not exists(select 1 from report_preview
  where pg_catalog.row_to_json(report_preview)::text ~* 'd9[0-9a-f]{6}-|da[0-9a-f]{6}-|operation_id|membership_id'),
  'preview exposes no raw identifiers or operation evidence');
select ok((select is_truncated and not evaluation_complete
  from public.preview_client_service_report(
    'd9200000-0000-4000-8000-000000000001',
    (select client_service_key from report_options where service_code='managed_care'),
    (select today-7 from report_clock),(select today from report_clock),1)),
  'bounded preview marks source truncation incomplete');
select ok((select missing_occurrence_count=1 and not evaluation_complete
  and not request_lineage_available and standard_request_count is null
  from public.preview_client_service_report(
    'd9200000-0000-4000-8000-000000000001',
    (select client_service_key from report_options where service_code='missing_care'),
    (select today-7 from report_clock),(select today from report_clock),100)),
  'missing materialization and absent Request lineage remain explicit');
select throws_ok(format($sql$select * from public.preview_client_service_report(
  'd9200000-0000-4000-8000-000000000001',%L,
  (select today-366 from report_clock),(select today from report_clock),100)$sql$,
  (select client_service_key from report_options where service_code='managed_care')),
  '22023','CLIENT_SERVICE_REPORT_INVALID_INPUT','window longer than 366 days is rejected');
select throws_ok(format($sql$select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',%L,
  (select today-7 from report_clock),(select today from report_clock),1,
  'Delivery was reviewed.','Follow up on exceptions.',0,
  'db000000-0000-4000-8000-000000000001')$sql$,
  (select client_service_key from report_options where service_code='managed_care')),
  '55000','CLIENT_SERVICE_REPORT_INCOMPLETE','truncated preview cannot finalize');
select throws_ok(format($sql$select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',%L,
  (select today-7 from report_clock),(select today from report_clock),100,
  'Delivery was reviewed.','Follow up on exceptions.',0,
  'db000000-0000-4000-8000-000000000002')$sql$,
  (select client_service_key from report_options where service_code='missing_care')),
  '55000','CLIENT_SERVICE_REPORT_INCOMPLETE','missing occurrence evidence cannot finalize');
select throws_ok(format($sql$select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',%L,
  (select today-7 from report_clock),(select today from report_clock),100,
  'Password: exposed','Follow up safely.',0,
  'db000000-0000-4000-8000-000000000006')$sql$,
  (select client_service_key from report_options where service_code='managed_care')),
  '22023','CLIENT_SERVICE_REPORT_INVALID_INPUT','credential-like operator text is rejected');
select throws_ok(format($sql$select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',%L,
  (select today-7 from report_clock),(select today from report_clock),100,
  U&'Hidden\200Btext','Follow up safely.',0,
  'db000000-0000-4000-8000-000000000007')$sql$,
  (select client_service_key from report_options where service_code='managed_care')),
  '22023','CLIENT_SERVICE_REPORT_INVALID_INPUT','Unicode format controls are rejected');
select throws_ok(format($sql$select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',%L,
  (select today-7 from report_clock),(select today from report_clock),100,
  'Internal operation_id should not render.','Follow up safely.',0,
  'db000000-0000-4000-8000-000000000008')$sql$,
  (select client_service_key from report_options where service_code='managed_care')),
  '22023','CLIENT_SERVICE_REPORT_INVALID_INPUT','internal-token operator text is rejected');

create temporary table report_finalized on commit drop as
select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',
  (select client_service_key from report_options where service_code='managed_care'),
  (select today-7 from report_clock),(select today from report_clock),100,
  'Delivery was reviewed.','Follow up on exceptions.',0,
  'db000000-0000-4000-8000-000000000003'
);
select ok((select report_key ~ '^msp1_[0-9a-f]{64}$'
  and report_snapshot_key ~ '^msp1_[0-9a-f]{64}$'
  and report_revision=1 and evaluation_complete and not replayed
  and operator_summary_text='Delivery was reviewed.'
  and operator_priorities_text='Follow up on exceptions.'
  from report_finalized), 'first finalization returns only opaque complete evidence');
select ok((select replayed from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',
  (select client_service_key from report_options where service_code='managed_care'),
  (select today-7 from report_clock),(select today from report_clock),100,
  'Delivery was reviewed.','Follow up on exceptions.',0,
  'db000000-0000-4000-8000-000000000003')),
  'exact finalization replay returns the immutable result');
select throws_ok(format($sql$select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',%L,
  (select today-7 from report_clock),(select today from report_clock),100,
  'Changed operator summary.','Follow up on exceptions.',0,
  'db000000-0000-4000-8000-000000000003')$sql$,
  (select client_service_key from report_options where service_code='managed_care')),
  '55000','CLIENT_SERVICE_REPORT_OPERATION_CONFLICT','changed replay conflicts');
select throws_ok(format($sql$select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',%L,
  (select today-7 from report_clock),(select today from report_clock),100,
  'Delivery was reviewed.','Follow up on exceptions.',0,
  'db000000-0000-4000-8000-000000000004')$sql$,
  (select client_service_key from report_options where service_code='managed_care')),
  '40001','CLIENT_SERVICE_REPORT_STALE_REVISION','stale correction revision is rejected');

select is((select report_revision from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',
  (select client_service_key from report_options where service_code='managed_care'),
  (select today-7 from report_clock),(select today from report_clock),100,
  'Correction confirms delivery.','Continue routine monitoring.',1,
  'db000000-0000-4000-8000-000000000005')),2::bigint,
  'correction creates the next report revision');
reset role;
select is((select count(*) from public.client_service_report_snapshots),2::bigint,
  'correction preserves both immutable snapshots');
select is((select count(*) from public.client_service_report_events),2::bigint,
  'finalization and correction each have one immutable event');
select is((select count(*) from public.client_service_report_operations),2::bigint,
  'failed and replayed commands leave no operation residue');
select ok((select supersedes_snapshot_id is not null
  from public.client_service_report_snapshots where report_revision=2),
  'correction explicitly supersedes the prior snapshot');
select throws_ok($$delete from public.client_service_report_snapshots$$,
  '55000','CLIENT_SERVICE_REPORT_EVIDENCE_IMMUTABLE','snapshot deletion is forbidden');
select throws_ok($$update public.client_service_report_snapshots
  set summary_text='Changed'$$,
  '55000','CLIENT_SERVICE_REPORT_EVIDENCE_IMMUTABLE','snapshot updates are forbidden');

set local role authenticated;
select set_config('request.jwt.claim.sub','d9100000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.preview_client_service_report(
  'd9200000-0000-4000-8000-000000000001','msp1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  current_date-7,current_date,100)$$,
  '42501','NOT_AUTHORIZED','direct Owner cannot access live preview');
select throws_ok($$select * from public.finalize_client_service_report(
  'd9200000-0000-4000-8000-000000000001',
  'msp1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  current_date-7,current_date,100,'Summary.','Priorities.',0,
  'db000000-0000-4000-8000-000000000009')$$,
  '42501','NOT_AUTHORIZED','direct Owner cannot finalize reports');
select ok((select count(*)=2 and pg_catalog.bool_or(is_current)
  and pg_catalog.bool_and(evaluation_complete)
  from public.get_finalized_client_service_reports(
    'd9200000-0000-4000-8000-000000000001',50)),
  'direct Owner sees finalized immutable history only');
select ok((select pg_catalog.bool_and(
  operator_summary_text in ('Delivery was reviewed.','Correction confirms delivery.')
  and operator_priorities_text in ('Follow up on exceptions.','Continue routine monitoring.')
) from public.get_finalized_client_service_reports(
  'd9200000-0000-4000-8000-000000000001',50)),
  'direct Owner sees only finalized normalized operator text');
select ok(not exists(select 1 from public.get_finalized_client_service_reports(
  'd9200000-0000-4000-8000-000000000001',50) as report
  where pg_catalog.row_to_json(report)::text ~* 'd9[0-9a-f]{6}-|da[0-9a-f]{6}-|operation_id|membership_id'),
  'finalized DTO exposes no raw identifiers or operation evidence');
select results_eq($$select family,title,destination_kind,notification_state,
    notification_version,evaluated_notification_count
  from public.get_client_action_notifications(
    'd9200000-0000-4000-8000-000000000001',50)$$,
  $$values ('finalized_report_available'::text,
    'Client Service Report is ready'::text,
    'client_service_report'::text,'unread'::text,1::bigint,1::integer)$$,
  'direct Owner receives only the latest finalized Report event as awareness');
select ok((select destination_key ~ '^msp1_[0-9a-f]{64}$'
    and notification_key ~ '^msp1_[0-9a-f]{64}$'
    and correlation_key ~ '^msp1_[0-9a-f]{64}$'
    and evaluation_complete and not is_truncated
  from public.get_client_action_notifications(
    'd9200000-0000-4000-8000-000000000001',50)),
  'Report notification exposes a focused opaque destination and safe completeness');

select set_config('request.jwt.claim.sub','d9100000-0000-4000-8000-000000000003',true);
select throws_ok($$select * from public.get_client_service_reporting_options(
  'd9200000-0000-4000-8000-000000000001',100)$$,
  '42501','NOT_AUTHORIZED','provider missing client_requests scope is denied');
select set_config('request.jwt.claim.sub','d9100000-0000-4000-8000-000000000005',true);
select throws_ok($$select * from public.get_client_service_reporting_options(
  'd9200000-0000-4000-8000-000000000001',100)$$,
  '42501','NOT_AUTHORIZED','provider missing client_core scope is denied');
select set_config('request.jwt.claim.sub','d9100000-0000-4000-8000-000000000006',true);
select ok((select onboarding_source_applicable and not onboarding_source_complete
  and onboarding_decision_required_count is null
  and request_lineage_available is null and expected_occurrence_count is null
  and standard_request_count is null and not evaluation_complete
  from public.preview_client_service_report(
    'd9200000-0000-4000-8000-000000000001',
    (select client_service_key from public.get_client_service_reporting_options(
      'd9200000-0000-4000-8000-000000000001',100)
      where service_code='managed_care'),
    (select today-7 from report_clock),(select today from report_clock),100)),
  'provider missing service_delivery scope sees incomplete onboarding evidence');
select set_config('request.jwt.claim.sub','d9100000-0000-4000-8000-000000000007',true);
select throws_ok($$select * from public.get_client_service_reporting_options(
  'd9200000-0000-4000-8000-000000000001',100)$$,
  '42501','NOT_AUTHORIZED','provider missing reporting scope is denied');
select set_config('request.jwt.claim.sub','d9100000-0000-4000-8000-000000000004',true);
select throws_ok($$select * from public.get_finalized_client_service_reports(
  'd9200000-0000-4000-8000-000000000001',50)$$,
  '42501','NOT_AUTHORIZED','wrong selected Organization is denied');

reset role;
update public.managed_service_operator_assignments
set status='revoked',version=version+1,revoked_at=pg_catalog.transaction_timestamp()
where id='d9500000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','d9100000-0000-4000-8000-000000000002',true);
select throws_ok($$select * from public.get_finalized_client_service_reports(
  'd9200000-0000-4000-8000-000000000001',50)$$,
  '42501','NOT_AUTHORIZED','revocation immediately denies finalized reporting');

reset role;
select * from finish();
rollback;

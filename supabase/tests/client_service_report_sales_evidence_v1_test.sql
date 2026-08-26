begin;
create extension if not exists pgtap;
select no_plan();

select is((
  select pg_catalog.array_agg(column_name::text order by ordinal_position)
  from information_schema.columns
  where table_schema='public' and table_name='client_service_report_snapshots'
    and column_name in (
      'sales_source_applicable','sales_source_complete','lead_received_count',
      'first_contact_completed_count','awaiting_first_contact_count',
      'overdue_first_contact_count','follow_up_completed_count',
      'overdue_follow_up_count','lead_qualified_count','lead_disqualified_count',
      'lead_converted_count','opportunity_created_count','opportunity_open_count',
      'opportunity_won_count','opportunity_lost_count',
      'opportunity_overdue_next_action_count','opportunity_stage_distribution',
      'onboarding_source_applicable','onboarding_source_complete',
      'onboarding_decision_required_count','no_onboarding_decision_count',
      'sold_service_confirmed_count','service_handoff_pending_count',
      'service_handoff_completed_count','existing_service_linked_count'
    )
), array[
  'sales_source_applicable','sales_source_complete','lead_received_count',
  'first_contact_completed_count','awaiting_first_contact_count',
  'overdue_first_contact_count','follow_up_completed_count',
  'overdue_follow_up_count','lead_qualified_count','lead_disqualified_count',
  'lead_converted_count','opportunity_created_count','opportunity_open_count',
  'opportunity_won_count','opportunity_lost_count',
  'opportunity_overdue_next_action_count','opportunity_stage_distribution',
  'onboarding_source_applicable','onboarding_source_complete',
  'onboarding_decision_required_count','no_onboarding_decision_count',
  'sold_service_confirmed_count','service_handoff_pending_count',
  'service_handoff_completed_count','existing_service_linked_count'
]::text[], 'snapshot has the exact additive Sales and onboarding evidence columns');

select is((
  select pg_catalog.array_agg(
    proc.proargnames[arg.ordinality] order by arg.ordinality
  )::text[]
  from pg_catalog.pg_proc as proc
  cross join lateral pg_catalog.generate_subscripts(
    proc.proallargtypes, 1
  ) as arg(ordinality)
  where proc.oid =
    'public.preview_client_service_report(uuid,text,date,date,integer)'::regprocedure
    and proc.proargmodes[arg.ordinality] = 't'
), array[
  'client_service_key','current_report_revision','client_name','service_code',
  'service_name','service_status','organization_timezone','local_today',
  'playbook_version','playbook_applied_on','request_lineage_available',
  'expected_occurrence_count','materialized_occurrence_count',
  'missing_occurrence_count','unexpected_occurrence_count',
  'satisfied_occurrence_count','waived_occurrence_count','open_occurrence_count',
  'overdue_occurrence_count','on_time_satisfied_count','standard_request_count',
  'requested_request_count','received_request_count','resolved_request_count',
  'canceled_request_count','priority_code','summary_text',
  'evaluated_source_count','is_truncated','evaluation_complete',
  'sales_source_applicable','sales_source_complete','lead_received_count',
  'first_contact_completed_count','awaiting_first_contact_count',
  'overdue_first_contact_count','follow_up_completed_count',
  'overdue_follow_up_count','lead_qualified_count','lead_disqualified_count',
  'lead_converted_count','opportunity_created_count','opportunity_open_count',
  'opportunity_won_count','opportunity_lost_count',
  'opportunity_overdue_next_action_count','opportunity_stage_distribution',
  'onboarding_source_applicable','onboarding_source_complete',
  'onboarding_decision_required_count','no_onboarding_decision_count',
  'sold_service_confirmed_count','service_handoff_pending_count',
  'service_handoff_completed_count','existing_service_linked_count'
]::text[], 'preview RPC result columns are exact and ordered');

select is((
  select pg_catalog.array_agg(
    proc.proargnames[arg.ordinality] order by arg.ordinality
  )::text[]
  from pg_catalog.pg_proc as proc
  cross join lateral pg_catalog.generate_subscripts(
    proc.proallargtypes, 1
  ) as arg(ordinality)
  where proc.oid = 'public.client_service_report_result(jsonb,boolean)'::regprocedure
    and proc.proargmodes[arg.ordinality] = 't'
), array[
  'report_key','report_snapshot_key','report_revision','priority_code',
  'summary_text','operator_summary_text','operator_priorities_text',
  'expected_occurrence_count','satisfied_occurrence_count',
  'waived_occurrence_count','open_occurrence_count','standard_request_count',
  'evaluation_complete','replayed'
]::text[], 'private replay and public finalize result columns remain exact');

select is((
  select pg_catalog.array_agg(
    proc.proargnames[arg.ordinality] order by arg.ordinality
  )::text[]
  from pg_catalog.pg_proc as proc
  cross join lateral pg_catalog.generate_subscripts(
    proc.proallargtypes, 1
  ) as arg(ordinality)
  where proc.oid =
    'public.get_finalized_client_service_reports(uuid,integer)'::regprocedure
    and proc.proargmodes[arg.ordinality] = 't'
), array[
  'report_key','report_snapshot_key','supersedes_snapshot_key',
  'client_service_key','report_revision','is_current','window_start','window_end',
  'organization_timezone','client_name','service_code','service_name',
  'service_status','playbook_version','playbook_applied_on',
  'request_lineage_available','expected_occurrence_count',
  'satisfied_occurrence_count','waived_occurrence_count','open_occurrence_count',
  'overdue_occurrence_count','on_time_satisfied_count','standard_request_count',
  'requested_request_count','received_request_count','resolved_request_count',
  'canceled_request_count','priority_code','summary_text',
  'operator_summary_text','operator_priorities_text','finalized_at',
  'evaluated_report_count','is_truncated','evaluation_complete',
  'sales_source_applicable','sales_source_complete','lead_received_count',
  'first_contact_completed_count','awaiting_first_contact_count',
  'overdue_first_contact_count','follow_up_completed_count',
  'overdue_follow_up_count','lead_qualified_count','lead_disqualified_count',
  'lead_converted_count','opportunity_created_count','opportunity_open_count',
  'opportunity_won_count','opportunity_lost_count',
  'opportunity_overdue_next_action_count','opportunity_stage_distribution',
  'onboarding_source_applicable','onboarding_source_complete',
  'onboarding_decision_required_count','no_onboarding_decision_count',
  'sold_service_confirmed_count','service_handoff_pending_count',
  'service_handoff_completed_count','existing_service_linked_count'
]::text[], 'finalized history result columns are exact and ordered');

select is(
  pg_catalog.pg_get_function_result(
    'public.get_finalized_client_service_report_focus(uuid,text)'::regprocedure
  ),
  pg_catalog.pg_get_function_result(
    'public.get_finalized_client_service_reports(uuid,integer)'::regprocedure
  ),
  'focused finalized result exactly matches finalized history'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.finalize_client_service_report(uuid,text,date,date,integer,text,text,bigint,uuid)'::regprocedure
  ),
  pg_catalog.pg_get_function_result(
    'public.client_service_report_result(jsonb,boolean)'::regprocedure
  ),
  'finalize result exactly matches the private replay projector'
);
select function_privs_are('public','preview_client_service_report',
  array['uuid','text','date','date','integer'],'authenticated',array['EXECUTE'],
  'preview remains authenticated-only');
select function_privs_are('public','finalize_client_service_report',
  array['uuid','text','date','date','integer','text','text','bigint','uuid'],
  'authenticated',array['EXECUTE'],'finalize remains authenticated-only');
select function_privs_are('public','get_finalized_client_service_reports',
  array['uuid','integer'],'authenticated',array['EXECUTE'],
  'finalized history remains authenticated-only');
select function_privs_are('public','get_finalized_client_service_report_focus',
  array['uuid','text'],'authenticated',array['EXECUTE'],
  'focused finalized report remains authenticated-only');
select function_privs_are('public','preview_client_service_report',
  array['uuid','text','date','date','integer'],'anon',array[]::text[],
  'anon cannot preview report evidence');
select function_privs_are('public','finalize_client_service_report',
  array['uuid','text','date','date','integer','text','text','bigint','uuid'],
  'service_role',array[]::text[],'service role cannot finalize reports');
select function_privs_are('public','client_service_report_result',
  array['jsonb','boolean'],'authenticated',array[]::text[],
  'authenticated cannot execute the replay projector directly');
select function_privs_are('public','client_service_report_finalized_projection_internal',
  array['uuid','uuid','boolean','boolean','integer','text','boolean'],
  'authenticated',array[]::text[],
  'authenticated cannot execute the finalized projector directly');
select ok(not pg_catalog.has_table_privilege(
  'authenticated','public.client_service_report_snapshots','select'),
  'authenticated users retain no raw snapshot access');
select ok((select column_default in ('false','false::boolean')
  from information_schema.columns where table_schema='public'
    and table_name='client_service_report_snapshots'
    and column_name='sales_source_applicable')
  and (select column_default in ('true','true::boolean')
  from information_schema.columns where table_schema='public'
    and table_name='client_service_report_snapshots'
    and column_name='sales_source_complete'),
  'legacy snapshots default Sales to safely non-applicable and complete');
select ok((select column_default in ('false','false::boolean')
  from information_schema.columns where table_schema='public'
    and table_name='client_service_report_snapshots'
    and column_name='onboarding_source_applicable')
  and (select column_default in ('true','true::boolean')
  from information_schema.columns where table_schema='public'
    and table_name='client_service_report_snapshots'
    and column_name='onboarding_source_complete'),
  'legacy snapshots default onboarding to safely non-applicable and complete');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('ec100000-0000-4000-8000-000000000001','report-sales-owner@test.invalid','x','{}',now(),now()),
 ('ec100000-0000-4000-8000-000000000002','report-sales-provider@test.invalid','x','{}',now(),now()),
 ('ec100000-0000-4000-8000-000000000003','report-salesless@test.invalid','x','{}',now(),now()),
 ('ec100000-0000-4000-8000-000000000004','report-deliveryless@test.invalid','x','{}',now(),now()),
 ('ec100000-0000-4000-8000-000000000005','report-client-admin@test.invalid','x','{}',now(),now()),
 ('ec100000-0000-4000-8000-000000000006','report-foreign@test.invalid','x','{}',now(),now()),
 ('ec100000-0000-4000-8000-000000000007','report-salesperson@test.invalid','x','{}',now(),now());
insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
 ('ec200000-0000-4000-8000-000000000001','Evidence Client','America/New_York',true,'active'),
 ('ec200000-0000-4000-8000-000000000002','Evidence Provider','America/New_York',true,'active'),
 ('ec200000-0000-4000-8000-000000000003','Evidence Foreign','America/Chicago',true,'active');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('ec300000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000001','owner','active'),
 ('ec300000-0000-4000-8000-000000000002','ec200000-0000-4000-8000-000000000002','ec100000-0000-4000-8000-000000000002','owner','active'),
 ('ec300000-0000-4000-8000-000000000003','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000002','administrator','archived'),
 ('ec300000-0000-4000-8000-000000000004','ec200000-0000-4000-8000-000000000002','ec100000-0000-4000-8000-000000000003','owner','active'),
 ('ec300000-0000-4000-8000-000000000005','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000003','administrator','archived'),
 ('ec300000-0000-4000-8000-000000000006','ec200000-0000-4000-8000-000000000002','ec100000-0000-4000-8000-000000000004','owner','active'),
 ('ec300000-0000-4000-8000-000000000007','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000004','administrator','archived'),
 ('ec300000-0000-4000-8000-000000000008','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000005','administrator','active'),
 ('ec300000-0000-4000-8000-000000000009','ec200000-0000-4000-8000-000000000003','ec100000-0000-4000-8000-000000000006','owner','active'),
 ('ec300000-0000-4000-8000-000000000010','ec200000-0000-4000-8000-000000000002','ec100000-0000-4000-8000-000000000007','owner','active'),
 ('ec300000-0000-4000-8000-000000000011','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000007','salesperson','archived');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('ec100000-0000-4000-8000-000000000001','Evidence Owner','report-sales-owner@test.invalid','ec200000-0000-4000-8000-000000000001','active'),
 ('ec100000-0000-4000-8000-000000000002','Evidence Provider','report-sales-provider@test.invalid','ec200000-0000-4000-8000-000000000001','active'),
 ('ec100000-0000-4000-8000-000000000003','Evidence Salesless','report-salesless@test.invalid','ec200000-0000-4000-8000-000000000001','active'),
 ('ec100000-0000-4000-8000-000000000004','Evidence Deliveryless','report-deliveryless@test.invalid','ec200000-0000-4000-8000-000000000001','active'),
 ('ec100000-0000-4000-8000-000000000005','Evidence Client Admin','report-client-admin@test.invalid','ec200000-0000-4000-8000-000000000001','active'),
 ('ec100000-0000-4000-8000-000000000006','Evidence Foreign','report-foreign@test.invalid','ec200000-0000-4000-8000-000000000003','active'),
 ('ec100000-0000-4000-8000-000000000007','Evidence Salesperson','report-salesperson@test.invalid','ec200000-0000-4000-8000-000000000001','active');
insert into public.organization_client_operations_entitlements(organization_id,enabled)
values ('ec200000-0000-4000-8000-000000000001',true)
on conflict (organization_id) do update set enabled=excluded.enabled;
insert into public.managed_service_relationships(
 id,provider_organization_id,client_organization_id,scopes,status
) values ('ec400000-0000-4000-8000-000000000001',
 'ec200000-0000-4000-8000-000000000002','ec200000-0000-4000-8000-000000000001',
 array['client_core','client_requests','reporting','sales','service_delivery']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
 id,relationship_id,provider_organization_id,client_organization_id,
 operator_user_id,provider_membership_id,execution_membership_id,effective_role,scopes,status
) values
 ('ec500000-0000-4000-8000-000000000001','ec400000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000002','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000002','ec300000-0000-4000-8000-000000000002','ec300000-0000-4000-8000-000000000003','administrator',array['client_core','client_requests','reporting','sales','service_delivery']::public.managed_service_scope[],'active'),
 ('ec500000-0000-4000-8000-000000000002','ec400000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000002','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000003','ec300000-0000-4000-8000-000000000004','ec300000-0000-4000-8000-000000000005','administrator',array['client_core','client_requests','reporting','service_delivery']::public.managed_service_scope[],'active'),
 ('ec500000-0000-4000-8000-000000000003','ec400000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000002','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000004','ec300000-0000-4000-8000-000000000006','ec300000-0000-4000-8000-000000000007','administrator',array['client_core','client_requests','reporting','sales']::public.managed_service_scope[],'active'),
 ('ec500000-0000-4000-8000-000000000004','ec400000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000002','ec200000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000007','ec300000-0000-4000-8000-000000000010','ec300000-0000-4000-8000-000000000011','salesperson',array['client_core','client_requests','reporting','sales','service_delivery']::public.managed_service_scope[],'active');
update public.profiles set active_managed_service_assignment_id=case id
 when 'ec100000-0000-4000-8000-000000000002' then 'ec500000-0000-4000-8000-000000000001'::uuid
 when 'ec100000-0000-4000-8000-000000000003' then 'ec500000-0000-4000-8000-000000000002'::uuid
 when 'ec100000-0000-4000-8000-000000000004' then 'ec500000-0000-4000-8000-000000000003'::uuid
 when 'ec100000-0000-4000-8000-000000000007' then 'ec500000-0000-4000-8000-000000000004'::uuid end
where id in ('ec100000-0000-4000-8000-000000000002','ec100000-0000-4000-8000-000000000003','ec100000-0000-4000-8000-000000000004','ec100000-0000-4000-8000-000000000007');

create temporary table evidence_clock on commit drop as
select pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date today;
grant select on evidence_clock to authenticated;
insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
 ('ec600000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','Exact Evidence Client','exact evidence client','active','ec300000-0000-4000-8000-000000000001');
insert into public.service_definitions(id,organization_id,code,name,status) values
 ('ec700000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','evidence_care','Evidence Care','active');
insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on) values
 ('ec800000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','ec600000-0000-4000-8000-000000000001','ec700000-0000-4000-8000-000000000001','active','ec300000-0000-4000-8000-000000000001',(select today-20 from evidence_clock));
insert into public.client_service_events(id,organization_id,client_service_id,actor_membership_id,event_type,new_values,created_at) values
 ('ec810000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','ec800000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001','activated','{"status":"active"}',((select today-10 from evidence_clock)::timestamp at time zone 'America/New_York'));
insert into public.service_obligations(id,organization_id,client_service_id,code,title,status,schedule_type,anchor_on) values
 ('ec820000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','ec800000-0000-4000-8000-000000000001','evidence_once','Evidence Once','active','one_time',(select today-2 from evidence_clock));
insert into public.service_obligation_events(id,organization_id,service_obligation_id,actor_membership_id,event_type,new_values,created_at) values
 ('ec830000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','ec820000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001','activated','{"status":"active"}',((select today-8 from evidence_clock)::timestamp at time zone 'America/New_York'));
insert into public.service_obligation_occurrences(id,organization_id,service_obligation_id,client_service_id,scheduled_on,status,obligation_code_snapshot,obligation_title_snapshot,schedule_type_snapshot,anchor_on_snapshot,satisfied_at) values
 ('ec840000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','ec820000-0000-4000-8000-000000000001','ec800000-0000-4000-8000-000000000001',(select today-2 from evidence_clock),'satisfied','evidence_once','Evidence Once','one_time',(select today-2 from evidence_clock),((select today-1 from evidence_clock)::timestamp at time zone 'America/New_York'));

insert into public.managed_leads(id,organization_id,provider_organization_id,managed_relationship_id,created_by_assignment_id,assigned_assignment_id,business_name,contact_name,contact_email,source_label,stage,next_follow_up_on,version,created_at,updated_at) values
 ('ec900000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000002','ec400000-0000-4000-8000-000000000001','ec500000-0000-4000-8000-000000000001','ec500000-0000-4000-8000-000000000001','Exact Evidence Client','Exact Contact','exact@example.test','Referral','converted',null,2,((select today-6 from evidence_clock)::timestamp at time zone 'America/New_York'),((select today-5 from evidence_clock)::timestamp at time zone 'America/New_York'));
insert into public.managed_lead_contact_attempts(id,organization_id,managed_lead_id,actor_membership_id,actor_assignment_id,channel,outcome,summary,resulting_stage,next_follow_up_on,lead_version,attempted_at) values
 ('ec910000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','ec900000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000003','ec500000-0000-4000-8000-000000000001','email','connected','Completed exact contact.','qualified',(select today-4 from evidence_clock),2,((select today-5 from evidence_clock)::timestamp at time zone 'America/New_York'));
insert into public.general_sales_opportunities(id,organization_id,title,source_type,source_managed_lead_id,client_id,prospect_name,owner_membership_id,created_by_membership_id,stage,next_action,next_action_due_at,version,created_at,updated_at) values
 ('eca00000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','Exact Won','managed_lead','ec900000-0000-4000-8000-000000000001','ec600000-0000-4000-8000-000000000001',null,'ec300000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001','won',null,null,2,((select today-6 from evidence_clock)::timestamp at time zone 'America/New_York'),now()),
 ('eca00000-0000-4000-8000-000000000002','ec200000-0000-4000-8000-000000000001','Exact Qualified','manual',null,'ec600000-0000-4000-8000-000000000001',null,'ec300000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001','qualified','Prepare proposal',((select today-1 from evidence_clock)::timestamp at time zone 'America/New_York'),1,((select today-4 from evidence_clock)::timestamp at time zone 'America/New_York'),now()),
 ('eca00000-0000-4000-8000-000000000003','ec200000-0000-4000-8000-000000000001','Exact Evidence Client','manual',null,null,'Exact Evidence Client','ec300000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001','qualified','Decoy action',((select today-1 from evidence_clock)::timestamp at time zone 'America/New_York'),1,((select today-4 from evidence_clock)::timestamp at time zone 'America/New_York'),now());
insert into public.managed_lead_conversion_events(
 id,organization_id,managed_lead_id,opportunity_id,actor_user_id,
 actor_membership_id,actor_assignment_id,provider_organization_id,
 managed_relationship_id,resulting_lead_stage,resulting_lead_version,
 resulting_opportunity_stage,resulting_opportunity_version,occurred_at
) values (
 'ec920000-0000-4000-8000-000000000001',
 'ec200000-0000-4000-8000-000000000001',
 'ec900000-0000-4000-8000-000000000001',
 'eca00000-0000-4000-8000-000000000001',
 'ec100000-0000-4000-8000-000000000002',
 'ec300000-0000-4000-8000-000000000003',
 'ec500000-0000-4000-8000-000000000001',
 'ec200000-0000-4000-8000-000000000002',
 'ec400000-0000-4000-8000-000000000001','converted',2,'new',1,
 ((select today-5 from evidence_clock)::timestamp at time zone 'America/New_York')
);
insert into public.general_sales_opportunity_events(id,organization_id,opportunity_id,actor_user_id,actor_membership_id,event_type,resulting_stage,resulting_owner_name,opportunity_version,resulting_client_id,client_resolution,create_separate_confirmed,occurred_at) values
 ('ecb00000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','eca00000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001','won_client_linked','won','Evidence Owner',2,'ec600000-0000-4000-8000-000000000001','existing_client',false,((select today-3 from evidence_clock)::timestamp at time zone 'America/New_York'));
insert into public.general_sales_won_client_linkages(id,organization_id,opportunity_id,client_id,actor_user_id,actor_membership_id,resolution,duplicate_candidate_count,create_separate_confirmed,client_created,opportunity_event_id,created_at) values
 ('ecc00000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','eca00000-0000-4000-8000-000000000001','ec600000-0000-4000-8000-000000000001','ec100000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001','existing_client',0,false,false,'ecb00000-0000-4000-8000-000000000001',((select today-3 from evidence_clock)::timestamp at time zone 'America/New_York'));
insert into public.won_sale_onboarding_decisions(id,organization_id,opportunity_id,won_client_linkage_id,client_id,outcome,sold_service_count,won_opportunity_version,actor_user_id,actor_membership_id,recorded_at) values
 ('ecd00000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','eca00000-0000-4000-8000-000000000001','ecc00000-0000-4000-8000-000000000001','ec600000-0000-4000-8000-000000000001','services_confirmed',1,2,'ec100000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001',((select today-2 from evidence_clock)::timestamp at time zone 'America/New_York'));
insert into public.won_sale_onboarding_decision_services(organization_id,decision_id,opportunity_id,client_id,service_definition_id,service_code_snapshot,service_name_snapshot,was_suggested,confirmed_at) values
 ('ec200000-0000-4000-8000-000000000001','ecd00000-0000-4000-8000-000000000001','eca00000-0000-4000-8000-000000000001','ec600000-0000-4000-8000-000000000001','ec700000-0000-4000-8000-000000000001','evidence_care','Evidence Care',true,((select today-2 from evidence_clock)::timestamp at time zone 'America/New_York'));
insert into public.won_sale_existing_service_links(id,organization_id,opportunity_id,decision_id,service_definition_id,client_id,client_service_id,won_opportunity_version,linked_by_user_id,linked_by_membership_id,linked_at) values
 ('ece00000-0000-4000-8000-000000000001','ec200000-0000-4000-8000-000000000001','eca00000-0000-4000-8000-000000000001','ecd00000-0000-4000-8000-000000000001','ec700000-0000-4000-8000-000000000001','ec600000-0000-4000-8000-000000000001','ec800000-0000-4000-8000-000000000001',2,'ec100000-0000-4000-8000-000000000001','ec300000-0000-4000-8000-000000000001',((select today-1 from evidence_clock)::timestamp at time zone 'America/New_York'));

select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select pg_catalog.set_config('request.jwt.claim.sub','ec100000-0000-4000-8000-000000000002',true);
set local role authenticated;
create temporary table evidence_options on commit drop as select * from public.get_client_service_reporting_options('ec200000-0000-4000-8000-000000000001',100);
create temporary table evidence_preview on commit drop as select * from public.preview_client_service_report('ec200000-0000-4000-8000-000000000001',(select client_service_key from evidence_options where service_code='evidence_care'),(select today-7 from evidence_clock),(select today from evidence_clock),100);
select ok((select sales_source_applicable and sales_source_complete
 and lead_received_count=1 and first_contact_completed_count=1
 and lead_converted_count=1 and opportunity_created_count=2
 and opportunity_open_count=1 and opportunity_won_count=1
 and opportunity_overdue_next_action_count=1
 and opportunity_stage_distribution='{"new":0,"qualified":1,"proposal":0,"decision":0,"won":1,"lost":0}'::jsonb
 from evidence_preview),'Sales evidence uses exact Client and immutable source lineage, not the same-name decoy');
select ok((select onboarding_source_applicable and onboarding_source_complete
 and sold_service_confirmed_count=1 and existing_service_linked_count=1
 and service_handoff_pending_count=0 and service_handoff_completed_count=0
 from evidence_preview),'onboarding evidence includes exact immutable existing-Service resolution');
select ok((select not is_truncated and evaluation_complete from evidence_preview),
 'complete bounded Service, Sales, and onboarding sources permit finalization');
select ok((select lead_received_count=0 and opportunity_created_count=1
 and opportunity_stage_distribution='{"new":0,"qualified":1,"proposal":0,"decision":0,"won":0,"lost":0}'::jsonb
 from public.preview_client_service_report('ec200000-0000-4000-8000-000000000001',(select client_service_key from evidence_options where service_code='evidence_care'),(select today-5 from evidence_clock),(select today from evidence_clock),100)),
 'tenant-local lower window boundary excludes earlier Lead and Opportunity rows');
select ok((select is_truncated and not evaluation_complete from public.preview_client_service_report('ec200000-0000-4000-8000-000000000001',(select client_service_key from evidence_options where service_code='evidence_care'),(select today-7 from evidence_clock),(select today from evidence_clock),1)),
 'the shared source limit prevents partial Sales evidence from appearing complete');
create temporary table evidence_finalized on commit drop as select * from public.finalize_client_service_report('ec200000-0000-4000-8000-000000000001',(select client_service_key from evidence_options where service_code='evidence_care'),(select today-7 from evidence_clock),(select today from evidence_clock),100,'Evidence was reviewed.','Continue the documented work.',0,'ecf00000-0000-4000-8000-000000000001');
select ok((select not replayed and evaluation_complete from evidence_finalized),
 'complete additive evidence finalizes once');
select ok((select replayed from public.finalize_client_service_report('ec200000-0000-4000-8000-000000000001',(select client_service_key from evidence_options where service_code='evidence_care'),(select today-7 from evidence_clock),(select today from evidence_clock),100,'Evidence was reviewed.','Continue the documented work.',0,'ecf00000-0000-4000-8000-000000000001')),
 'exact replay returns before stale revision checks');
select ok((select sales_source_applicable and sales_source_complete
 and lead_received_count=1 and opportunity_created_count=2
 and onboarding_source_applicable and onboarding_source_complete
 and existing_service_linked_count=1
 from public.get_finalized_client_service_report_focus(
   'ec200000-0000-4000-8000-000000000001',
   (select report_snapshot_key from evidence_finalized)
 )), 'focused finalized projection returns the persisted evidence');
select throws_ok(pg_catalog.format($q$select * from public.finalize_client_service_report('ec200000-0000-4000-8000-000000000001',%L,(select today-7 from evidence_clock),(select today from evidence_clock),100,'Changed evidence.','Continue the documented work.',0,'ecf00000-0000-4000-8000-000000000001')$q$,(select client_service_key from evidence_options where service_code='evidence_care')),'55000','CLIENT_SERVICE_REPORT_OPERATION_CONFLICT','changed replay conflicts');
select throws_ok(pg_catalog.format($q$select * from public.finalize_client_service_report('ec200000-0000-4000-8000-000000000001',%L,(select today-7 from evidence_clock),(select today from evidence_clock),100,'Stale evidence.','Continue the documented work.',0,'ecf00000-0000-4000-8000-000000000002')$q$,(select client_service_key from evidence_options where service_code='evidence_care')),'40001','CLIENT_SERVICE_REPORT_STALE_REVISION','new stale operation is rejected');
reset role;

select ok((select sales_source_applicable and sales_source_complete
 and lead_received_count=1 and first_contact_completed_count=1
 and lead_converted_count=1 and opportunity_created_count=2
 and opportunity_open_count=1 and opportunity_won_count=1
 and opportunity_stage_distribution='{"new":0,"qualified":1,"proposal":0,"decision":0,"won":1,"lost":0}'::jsonb
 and onboarding_source_applicable and onboarding_source_complete
 and sold_service_confirmed_count=1 and existing_service_linked_count=1
 from public.client_service_report_snapshots
 where organization_id='ec200000-0000-4000-8000-000000000001'),
 'finalization persists the exact immutable Sales and onboarding evidence');
select ok((select result_snapshot @> jsonb_build_object(
 'sales_source_applicable',true,'sales_source_complete',true,
 'lead_received_count',1,'opportunity_created_count',2,
 'onboarding_source_applicable',true,'onboarding_source_complete',true,
 'existing_service_linked_count',1)
 from public.client_service_report_operations
 where organization_id='ec200000-0000-4000-8000-000000000001'
   and operation_id='ecf00000-0000-4000-8000-000000000001'),
 'operation replay evidence persists in the authoritative result snapshot');
select is((select count(*) from public.client_service_report_operations
 where operation_id='ecf00000-0000-4000-8000-000000000001'),1::bigint,
 'operation locking converges exact replay to one operation row');
select is((select count(*) from public.client_service_report_snapshots
 where organization_id='ec200000-0000-4000-8000-000000000001'),1::bigint,
 'operation locking converges exact replay to one immutable snapshot');
select ok(pg_catalog.pg_get_functiondef(
 'public.finalize_client_service_report(uuid,text,date,date,integer,text,text,bigint,uuid)'::regprocedure
) ~* 'FOR SHARE OF (lead|attempt|conversion|opportunity|linkage|decision|selected|handoff|link)',
 'finalization definition visibly locks evidence sources before re-evaluation');

select pg_catalog.set_config('request.jwt.claim.sub','ec100000-0000-4000-8000-000000000003',true);
set local role authenticated;
select ok((select not sales_source_applicable
 and lead_received_count is null and opportunity_created_count is null
 and opportunity_stage_distribution is null and evaluation_complete
 from public.preview_client_service_report('ec200000-0000-4000-8000-000000000001',(select client_service_key from public.get_client_service_reporting_options('ec200000-0000-4000-8000-000000000001',100) where service_code='evidence_care'),(select today-7 from evidence_clock),(select today from evidence_clock),100)),
 'missing Sales scope is non-applicable, null, and nonblocking rather than zero');
select ok((select expected_occurrence_count=1
 and operator_summary_text='Finalized report narrative is not available under the current delegated scope.'
 and operator_priorities_text='Finalized report priorities are not available under the current delegated scope.'
 from public.get_finalized_client_service_reports(
   'ec200000-0000-4000-8000-000000000001',50)),
 'missing Sales scope redacts finalized narrative but preserves delivery evidence');
reset role;

select pg_catalog.set_config('request.jwt.claim.sub','ec100000-0000-4000-8000-000000000004',true);
set local role authenticated;
create temporary table deliveryless_options on commit drop as select * from public.get_client_service_reporting_options('ec200000-0000-4000-8000-000000000001',100);
select ok((select onboarding_source_applicable and not onboarding_source_complete
 and onboarding_decision_required_count is null and existing_service_linked_count is null
 and request_lineage_available is null and expected_occurrence_count is null
 and materialized_occurrence_count is null and standard_request_count is null
 and not evaluation_complete
 from public.preview_client_service_report('ec200000-0000-4000-8000-000000000001',(select client_service_key from deliveryless_options where service_code='evidence_care'),(select today-7 from evidence_clock),(select today from evidence_clock),100)),
 'missing Service Delivery scope leaves onboarding applicable, incomplete, and null');
select throws_ok(pg_catalog.format($q$select * from public.finalize_client_service_report('ec200000-0000-4000-8000-000000000001',%L,(select today-7 from evidence_clock),(select today from evidence_clock),100,'Cannot finalize.','Missing source authority.',1,'ecf00000-0000-4000-8000-000000000003')$q$,(select client_service_key from deliveryless_options where service_code='evidence_care')),'55000','CLIENT_SERVICE_REPORT_INCOMPLETE','missing Service Delivery evidence blocks finalization');
select ok((select request_lineage_available is null
 and expected_occurrence_count is null and standard_request_count is null
 and priority_code='no_evidence'
 and summary_text='Finalized delivery evidence is not available under the current delegated scope.'
 and operator_summary_text='Finalized report narrative is not available under the current delegated scope.'
 from public.get_finalized_client_service_reports(
   'ec200000-0000-4000-8000-000000000001',50)),
 'missing Service Delivery scope redacts finalized delivery evidence and narrative');
reset role;

select pg_catalog.set_config('request.jwt.claim.sub','ec100000-0000-4000-8000-000000000001',true);
set local role authenticated;
select ok((select pg_catalog.bool_and(evaluation_complete
 and sales_source_applicable and sales_source_complete
 and onboarding_source_applicable and onboarding_source_complete)
 from public.get_finalized_client_service_reports('ec200000-0000-4000-8000-000000000001',50)),
 'direct Client Owner receives the immutable safe evidence snapshot');
select ok(not exists(select 1 from public.get_finalized_client_service_reports('ec200000-0000-4000-8000-000000000001',50) report where pg_catalog.row_to_json(report)::text ~* 'provider-only|assignment_id|membership_id|operation_id|ec[0-9a-f]{6}-[0-9a-f-]{27}'),
 'Client Owner output contains no provider actor, assignment, notes, operation, or raw IDs');
select pg_catalog.set_config('request.jwt.claim.sub','ec100000-0000-4000-8000-000000000005',true);
select is((select pg_catalog.count(*) from public.get_finalized_client_service_reports('ec200000-0000-4000-8000-000000000001',50)),1::bigint,
 'direct Client Administrator receives finalized client-visible evidence');
select pg_catalog.set_config('request.jwt.claim.sub','ec100000-0000-4000-8000-000000000006',true);
select throws_ok($$select * from public.get_finalized_client_service_reports('ec200000-0000-4000-8000-000000000001',50)$$,'42501','NOT_AUTHORIZED','wrong selected Organization is denied');
select pg_catalog.set_config('request.jwt.claim.sub','ec100000-0000-4000-8000-000000000007',true);
select is((select pg_catalog.count(*) from public.get_client_service_reporting_options(
  'ec200000-0000-4000-8000-000000000001',100)),1::bigint,
 'delegated Salesperson retains provider reporting authority with exact scopes');
reset role;

select throws_ok($$update public.client_service_report_snapshots set lead_received_count=99$$,
 '55000','CLIENT_SERVICE_REPORT_EVIDENCE_IMMUTABLE',
 'additive Sales and onboarding snapshot evidence remains immutable');
set local session_replication_role=replica;
update public.managed_service_relationships set status='revoked',version=version+1,revoked_at=now()
where id='ec400000-0000-4000-8000-000000000001';
set local session_replication_role=origin;
select pg_catalog.set_config('request.jwt.claim.sub','ec100000-0000-4000-8000-000000000002',true);
set local role authenticated;
select throws_ok($$select * from public.get_client_service_reporting_options('ec200000-0000-4000-8000-000000000001',100)$$,'42501','NOT_AUTHORIZED','relationship revocation immediately denies reporting');
reset role;

select * from finish();
rollback;

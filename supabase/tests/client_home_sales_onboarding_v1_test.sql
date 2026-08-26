begin;
create extension if not exists pgtap;
select no_plan();

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
  ('fd100000-0000-4000-8000-000000000001','client-home-sales-owner@test.invalid','x','{}',now(),now()),
  ('fd100000-0000-4000-8000-000000000002','client-home-sales-operator@test.invalid','x','{}',now(),now());

insert into public.organizations(id,name,default_currency,timezone,timezone_confirmed,status)
values
  ('fd200000-0000-4000-8000-000000000001','Client Home Sales Client','USD','America/Los_Angeles',true,'active'),
  ('fd200000-0000-4000-8000-000000000002','Client Home Sales Provider','USD','UTC',true,'active');

insert into public.organization_memberships(id,organization_id,user_id,role,status)
values
  ('fd300000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000001','fd100000-0000-4000-8000-000000000001','owner','active'),
  ('fd300000-0000-4000-8000-000000000002','fd200000-0000-4000-8000-000000000002','fd100000-0000-4000-8000-000000000002','administrator','active'),
  ('fd300000-0000-4000-8000-000000000003','fd200000-0000-4000-8000-000000000001','fd100000-0000-4000-8000-000000000002','administrator','archived');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
values
  ('fd100000-0000-4000-8000-000000000001','Client Home Sales Owner','client-home-sales-owner@test.invalid','fd200000-0000-4000-8000-000000000001','active'),
  ('fd100000-0000-4000-8000-000000000002','Client Home Sales Operator','client-home-sales-operator@test.invalid','fd200000-0000-4000-8000-000000000002','active');

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values (
  'fd400000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000002',
  'fd200000-0000-4000-8000-000000000001',
  array['sales','service_delivery']::public.managed_service_scope[],'active'
);
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values (
  'fd410000-0000-4000-8000-000000000001','fd400000-0000-4000-8000-000000000001',
  'fd200000-0000-4000-8000-000000000002','fd200000-0000-4000-8000-000000000001',
  'fd100000-0000-4000-8000-000000000002','fd300000-0000-4000-8000-000000000002',
  'fd300000-0000-4000-8000-000000000003','administrator',
  array['sales','service_delivery']::public.managed_service_scope[],'active'
);

insert into public.clients(id,organization_id,name,normalized_name,status)
values ('fd500000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000001',
  'Fictional Client Home Company','fictional client home company','active');
insert into public.service_definitions(id,organization_id,code,name,status)
values ('fd510000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000001',
  'growth_care','Growth Care','active');
insert into public.client_services(
  id,organization_id,client_id,service_definition_id,status,
  primary_owner_membership_id,started_on
) values ('fd520000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000001',
  'fd500000-0000-4000-8000-000000000001','fd510000-0000-4000-8000-000000000001',
  'active','fd300000-0000-4000-8000-000000000001',current_date - 10);
insert into public.service_obligations(
  id,organization_id,client_service_id,code,title,status,schedule_type,anchor_on
) values ('fd530000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000001',
  'fd520000-0000-4000-8000-000000000001','first_delivery','First delivery','active',
  'one_time',current_date + 2);
insert into public.service_obligation_occurrences(
  id,organization_id,service_obligation_id,client_service_id,scheduled_on,status,
  obligation_code_snapshot,obligation_title_snapshot,schedule_type_snapshot,
  anchor_on_snapshot
) values ('fd540000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000001',
  'fd530000-0000-4000-8000-000000000001','fd520000-0000-4000-8000-000000000001',
  current_date + 2,'open','first_delivery','First delivery','one_time',current_date + 2);

insert into public.managed_leads(
  id,organization_id,provider_organization_id,managed_relationship_id,
  created_by_assignment_id,assigned_assignment_id,business_name,contact_name,
  contact_email,source_label,context_note,stage,next_follow_up_on,created_at
) values
  ('fd600000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000001',
    'fd200000-0000-4000-8000-000000000002','fd400000-0000-4000-8000-000000000001',
    'fd410000-0000-4000-8000-000000000001','fd410000-0000-4000-8000-000000000001',
    'Private Lead Name','Private Contact','private-lead@test.invalid','Website',
    'Provider-only note must never appear.','follow_up',current_date + 2,
    pg_catalog.statement_timestamp()),
  ('fd600000-0000-4000-8000-000000000002','fd200000-0000-4000-8000-000000000001',
    'fd200000-0000-4000-8000-000000000002','fd400000-0000-4000-8000-000000000001',
    'fd410000-0000-4000-8000-000000000001','fd410000-0000-4000-8000-000000000001',
    'Old Private Lead','Old Contact','old-private@test.invalid','Referral',null,
    'closed_lost',null,pg_catalog.statement_timestamp() - interval '40 days');

insert into public.general_sales_opportunities(
  id,organization_id,title,source_type,client_id,owner_membership_id,
  created_by_membership_id,stage,next_action,next_action_due_at,version,updated_at
) values
  ('fd700000-0000-4000-8000-000000000001','fd200000-0000-4000-8000-000000000001',
    'Private Open Opportunity','manual','fd500000-0000-4000-8000-000000000001',
    'fd300000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001',
    'qualified','Provider-only next action',now() + interval '2 days',1,now()),
  ('fd700000-0000-4000-8000-000000000002','fd200000-0000-4000-8000-000000000001',
    'Awaiting Setup Opportunity','manual','fd500000-0000-4000-8000-000000000001',
    'fd300000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001',
    'won',null,null,2,now()),
  ('fd700000-0000-4000-8000-000000000003','fd200000-0000-4000-8000-000000000001',
    'Service Setup Opportunity','manual','fd500000-0000-4000-8000-000000000001',
    'fd300000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001',
    'won',null,null,2,now()),
  ('fd700000-0000-4000-8000-000000000004','fd200000-0000-4000-8000-000000000001',
    'Activated Service Opportunity','manual','fd500000-0000-4000-8000-000000000001',
    'fd300000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001',
    'won',null,null,2,now()),
  ('fd700000-0000-4000-8000-000000000005','fd200000-0000-4000-8000-000000000001',
    'Old Lost Opportunity','manual','fd500000-0000-4000-8000-000000000001',
    'fd300000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001',
    'lost',null,null,2,now());

insert into public.general_sales_opportunity_events(
  id,organization_id,opportunity_id,actor_user_id,actor_membership_id,event_type,
  resulting_stage,resulting_owner_name,opportunity_version,resulting_client_id,
  client_resolution,create_separate_confirmed,occurred_at
) values
  ('fd710000-0000-4000-8000-000000000002','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000002','fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001','won_client_linked','won','Client Home Sales Owner',2,'fd500000-0000-4000-8000-000000000001','existing_client',false,now()),
  ('fd710000-0000-4000-8000-000000000003','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000003','fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001','won_client_linked','won','Client Home Sales Owner',2,'fd500000-0000-4000-8000-000000000001','existing_client',false,now()),
  ('fd710000-0000-4000-8000-000000000004','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000004','fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001','won_client_linked','won','Client Home Sales Owner',2,'fd500000-0000-4000-8000-000000000001','existing_client',false,now()),
  ('fd710000-0000-4000-8000-000000000005','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000005','fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001','updated','lost','Client Home Sales Owner',2,null,null,null,now() - interval '40 days');

insert into public.general_sales_won_client_linkages(
  id,organization_id,opportunity_id,client_id,actor_user_id,actor_membership_id,
  resolution,duplicate_candidate_count,create_separate_confirmed,client_created,
  opportunity_event_id
) values
  ('fd720000-0000-4000-8000-000000000002','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000002','fd500000-0000-4000-8000-000000000001','fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001','existing_client',0,false,false,'fd710000-0000-4000-8000-000000000002'),
  ('fd720000-0000-4000-8000-000000000003','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000003','fd500000-0000-4000-8000-000000000001','fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001','existing_client',0,false,false,'fd710000-0000-4000-8000-000000000003'),
  ('fd720000-0000-4000-8000-000000000004','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000004','fd500000-0000-4000-8000-000000000001','fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001','existing_client',0,false,false,'fd710000-0000-4000-8000-000000000004');

insert into public.won_sale_onboarding_decisions(
  id,organization_id,opportunity_id,won_client_linkage_id,client_id,outcome,
  sold_service_count,won_opportunity_version,actor_user_id,actor_membership_id
) values
  ('fd730000-0000-4000-8000-000000000003','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000003','fd720000-0000-4000-8000-000000000003','fd500000-0000-4000-8000-000000000001','services_confirmed',1,2,'fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001'),
  ('fd730000-0000-4000-8000-000000000004','fd200000-0000-4000-8000-000000000001','fd700000-0000-4000-8000-000000000004','fd720000-0000-4000-8000-000000000004','fd500000-0000-4000-8000-000000000001','services_confirmed',1,2,'fd100000-0000-4000-8000-000000000001','fd300000-0000-4000-8000-000000000001');
insert into public.won_sale_onboarding_decision_services(
  organization_id,decision_id,opportunity_id,client_id,service_definition_id,
  service_code_snapshot,service_name_snapshot,was_suggested
) values
  ('fd200000-0000-4000-8000-000000000001','fd730000-0000-4000-8000-000000000003','fd700000-0000-4000-8000-000000000003','fd500000-0000-4000-8000-000000000001','fd510000-0000-4000-8000-000000000001','growth_care','Growth Care',true),
  ('fd200000-0000-4000-8000-000000000001','fd730000-0000-4000-8000-000000000004','fd700000-0000-4000-8000-000000000004','fd500000-0000-4000-8000-000000000001','fd510000-0000-4000-8000-000000000001','growth_care','Growth Care',true);
insert into public.won_sale_existing_service_links(
  id,organization_id,opportunity_id,decision_id,service_definition_id,client_id,
  client_service_id,won_opportunity_version,linked_by_user_id,linked_by_membership_id
) values ('fd740000-0000-4000-8000-000000000004','fd200000-0000-4000-8000-000000000001',
  'fd700000-0000-4000-8000-000000000004','fd730000-0000-4000-8000-000000000004',
  'fd510000-0000-4000-8000-000000000001','fd500000-0000-4000-8000-000000000001',
  'fd520000-0000-4000-8000-000000000001',2,'fd100000-0000-4000-8000-000000000001',
  'fd300000-0000-4000-8000-000000000001');

select pg_catalog.set_config('request.jwt.claim.sub','fd100000-0000-4000-8000-000000000001',true);
set local role authenticated;

select results_eq($$
  select reason_code,detail_text from public.get_client_home(
    'fd200000-0000-4000-8000-000000000001',40
  ) where section_code='new_business' order by reason_code
$$, $$values
  ('lead_follow_up'::text,'304 is following up with 1 new Lead.'::text),
  ('new_lead_received'::text,'304 received 1 new Lead in the last 30 days.'::text),
  ('open_opportunity'::text,'1 General Opportunity is currently in progress.'::text),
  ('won_opportunity'::text,'3 Opportunities reached WON in the last 30 days.'::text)
$$, 'Client Home exposes bounded Sales aggregates without private records');

select results_eq($$
  select reason_code,detail_text from public.get_client_home(
    'fd200000-0000-4000-8000-000000000001',40
  ) where section_code='new_services' order by reason_code
$$, $$values
  ('onboarding_awaiting_setup'::text,'304 is confirming which Services should be prepared.'::text),
  ('service_activated'::text,'First delivery work has begun.'::text),
  ('service_setup'::text,'304 is preparing your new Service.'::text)
$$, 'Client Home exposes exact accepted onboarding progression');

select ok((select pg_catalog.bool_and(
  destination_kind is null and destination_key is null
) from public.get_client_home('fd200000-0000-4000-8000-000000000001',40)
  where section_code in ('new_business','new_services')),
  'Sales and onboarding evidence has no decorative or private destination');
select ok(not exists(select 1 from public.get_client_home(
  'fd200000-0000-4000-8000-000000000001',40
) as home where pg_catalog.row_to_json(home)::text ~* 'Private Lead|Private Open|Provider-only|fd[0-9a-f-]{34}'),
  'Client Home omits private names, notes, actions, and raw identifiers');
select ok((select pg_catalog.bool_and(
  evaluation_complete and sales_evaluation_state='complete'
  and onboarding_evaluation_state='complete' and request_evaluation_state='complete'
  and delivery_evaluation_state='complete' and report_evaluation_state='complete'
) from public.get_client_home('fd200000-0000-4000-8000-000000000001',40)),
  'source-specific complete and non-applicable states support a truthful all-clear');
select ok((select pg_catalog.bool_and(
  not evaluation_complete and is_truncated
  and sales_evaluation_state='truncated'
  and onboarding_evaluation_state='truncated'
  and request_evaluation_state='truncated'
  and delivery_evaluation_state='truncated'
  and report_evaluation_state='truncated'
) from public.get_client_home('fd200000-0000-4000-8000-000000000001',1)),
  'bounded truncation converts only evaluated complete sources to limited states');

reset role;
update public.organizations set timezone_confirmed=false
where id='fd200000-0000-4000-8000-000000000001';
set local role authenticated;
select ok((select not evaluation_complete and organization_timezone is null
  and sales_evaluation_state='unavailable'
  and onboarding_evaluation_state='unavailable'
  and request_evaluation_state='unavailable'
  and delivery_evaluation_state='unavailable'
  and report_evaluation_state='complete'
  from public.get_client_home('fd200000-0000-4000-8000-000000000001',40) limit 1),
  'unconfirmed timezone makes every time-sensitive applicable source unavailable');

select * from finish();
rollback;

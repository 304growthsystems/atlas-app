begin;
select plan(41);

select is(
  pg_catalog.char_length(public.service_delivery_playbook_fingerprint(
    pg_catalog.jsonb_build_array('atlas.service-playbook-command.v1', 29)
  )),
  64,
  'operation fingerprints retain the established 64-character contract'
);
select ok(
  public.service_delivery_playbook_fingerprint(
    pg_catalog.jsonb_build_array('atlas.playbook-request.v1', 29)
  ) !~ '[0-9]{9}',
  'internal Playbook Request references cannot contain sensitive-looking numeric runs'
);

select has_table('public', 'won_sale_onboarding_decisions',
  'immutable onboarding decision evidence exists');
select has_table('public', 'won_sale_onboarding_decision_services',
  'explicitly sold Service evidence exists');
select has_table('public', 'won_sale_service_handoffs',
  'exact Sales-to-Service handoff evidence exists');
select has_function('public', 'record_won_sale_onboarding_decision',
  array['uuid','text','uuid','bigint','text','text[]'],
  'decision command exists');
select has_function('public', 'complete_won_sale_service_handoff',
  array['uuid','text','text','uuid','bigint','text','bigint','text','date'],
  'handoff command exists');
select is((select pg_catalog.count(*)
  from information_schema.table_privileges
  where table_schema = 'public'
    and table_name like 'won_sale_%'
    and grantee in ('anon','authenticated','service_role')), 0::bigint,
  'application roles have no raw evidence-table privileges');

insert into auth.users(
  id,email,encrypted_password,raw_user_meta_data,created_at,updated_at
) values
  ('f1100000-0000-4000-8000-000000000001','handoff-owner@test.invalid','x','{}',now(),now()),
  ('f1100000-0000-4000-8000-000000000002','handoff-sales@test.invalid','x','{}',now(),now()),
  ('f1100000-0000-4000-8000-000000000003','handoff-foreign@test.invalid','x','{}',now(),now()),
  ('f1100000-0000-4000-8000-000000000004','handoff-managed@test.invalid','x','{}',now(),now());

insert into public.organizations(
  id,name,default_currency,timezone,timezone_confirmed,status
) values
  ('f1200000-0000-4000-8000-000000000001','Won Handoff Test Client','USD','America/New_York',true,'active'),
  ('f1200000-0000-4000-8000-000000000002','Won Handoff Foreign','USD','America/New_York',true,'active'),
  ('f1200000-0000-4000-8000-000000000003','Won Handoff Provider','USD','America/New_York',true,'active');

insert into public.organization_memberships(
  id,organization_id,user_id,role,status
) values
  ('f1300000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001','f1100000-0000-4000-8000-000000000001','owner','active'),
  ('f1300000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001','f1100000-0000-4000-8000-000000000002','salesperson','active'),
  ('f1300000-0000-4000-8000-000000000003','f1200000-0000-4000-8000-000000000002','f1100000-0000-4000-8000-000000000003','owner','active'),
  ('f1300000-0000-4000-8000-000000000004','f1200000-0000-4000-8000-000000000003','f1100000-0000-4000-8000-000000000004','owner','active'),
  ('f1310000-0000-4000-8000-000000000004','f1200000-0000-4000-8000-000000000001','f1100000-0000-4000-8000-000000000004','administrator','archived');

insert into public.profiles(
  id,display_name,normalized_email,active_organization_id,status
) values
  ('f1100000-0000-4000-8000-000000000001','Handoff Owner','handoff-owner@test.invalid','f1200000-0000-4000-8000-000000000001','active'),
  ('f1100000-0000-4000-8000-000000000002','Handoff Sales','handoff-sales@test.invalid','f1200000-0000-4000-8000-000000000001','active'),
  ('f1100000-0000-4000-8000-000000000003','Handoff Foreign','handoff-foreign@test.invalid','f1200000-0000-4000-8000-000000000002','active'),
  ('f1100000-0000-4000-8000-000000000004','Handoff Managed','handoff-managed@test.invalid','f1200000-0000-4000-8000-000000000001','active');

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values (
  'f1400000-0000-4000-8000-000000000001',
  'f1200000-0000-4000-8000-000000000003',
  'f1200000-0000-4000-8000-000000000001',
  array['client_core','sales','service_delivery']::public.managed_service_scope[],
  'active'
);
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values (
  'f1500000-0000-4000-8000-000000000001',
  'f1400000-0000-4000-8000-000000000001',
  'f1200000-0000-4000-8000-000000000003',
  'f1200000-0000-4000-8000-000000000001',
  'f1100000-0000-4000-8000-000000000004',
  'f1300000-0000-4000-8000-000000000004',
  'f1310000-0000-4000-8000-000000000004',
  'administrator',
  array['client_core','sales','service_delivery']::public.managed_service_scope[],
  'active'
);
update public.profiles
set active_managed_service_assignment_id = 'f1500000-0000-4000-8000-000000000001'
where id = 'f1100000-0000-4000-8000-000000000004';

insert into public.clients(id,organization_id,name,normalized_name,status)
values
  ('f1600000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001','Handoff Account','handoff account','active'),
  ('f1600000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001','Managed Handoff Account','managed handoff account','active'),
  ('f1600000-0000-4000-8000-000000000003','f1200000-0000-4000-8000-000000000002','Foreign Handoff Account','foreign handoff account','active');

insert into public.service_definitions(id,organization_id,code,name,status)
values
  ('f1700000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001','sold_strategy','Sold Strategy','active'),
  ('f1700000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001','sold_reporting','Sold Reporting','active'),
  ('f1700000-0000-4000-8000-000000000003','f1200000-0000-4000-8000-000000000001','retired_offer','Retired Offer','retired');

insert into public.general_sales_opportunities(
  id,organization_id,title,source_type,client_id,prospect_name,
  owner_membership_id,owner_assignment_id,owner_relationship_id,
  owner_provider_organization_id,created_by_membership_id,
  created_by_assignment_id,created_by_relationship_id,
  created_by_provider_organization_id,stage,next_action,next_action_due_at
) values
  ('f1900000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001','No Onboarding Sale','manual','f1600000-0000-4000-8000-000000000001',null,'f1300000-0000-4000-8000-000000000001',null,null,null,'f1300000-0000-4000-8000-000000000001',null,null,null,'decision','Choose customer',now()),
  ('f1900000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001','Sold Services Sale','manual','f1600000-0000-4000-8000-000000000001',null,'f1300000-0000-4000-8000-000000000001',null,null,null,'f1300000-0000-4000-8000-000000000001',null,null,null,'decision','Choose customer',now()),
  ('f1900000-0000-4000-8000-000000000003','f1200000-0000-4000-8000-000000000001','Stale Decision Sale','manual','f1600000-0000-4000-8000-000000000001',null,'f1300000-0000-4000-8000-000000000001',null,null,null,'f1300000-0000-4000-8000-000000000001',null,null,null,'decision','Choose customer',now()),
  ('f1900000-0000-4000-8000-000000000004','f1200000-0000-4000-8000-000000000001','Other Owner Sale','manual','f1600000-0000-4000-8000-000000000001',null,'f1300000-0000-4000-8000-000000000001',null,null,null,'f1300000-0000-4000-8000-000000000001',null,null,null,'decision','Choose customer',now()),
  ('f1900000-0000-4000-8000-000000000005','f1200000-0000-4000-8000-000000000001','Managed Sold Sale','manual','f1600000-0000-4000-8000-000000000002',null,null,'f1500000-0000-4000-8000-000000000001','f1400000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000003','f1310000-0000-4000-8000-000000000004','f1500000-0000-4000-8000-000000000001','f1400000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000003','decision','Choose customer',now());

insert into public.general_sales_opportunity_service_interests(
  organization_id,opportunity_id,service_definition_id,is_primary
) values
  ('f1200000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000002','f1700000-0000-4000-8000-000000000001',true),
  ('f1200000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000005','f1700000-0000-4000-8000-000000000002',true);

select pg_catalog.set_config('atlas.win1_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.win2_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.win3_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000003','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.win4_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000004','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.direct_client_key',
  public.general_sales_client_key('f1100000-0000-4000-8000-000000000001','f1600000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('request.jwt.claim.sub','f1100000-0000-4000-8000-000000000001',true);
set local role authenticated;
select * from public.win_general_sales_opportunity(
  'f1200000-0000-4000-8000-000000000001',
  current_setting('atlas.win1_key'),
  'f1a00000-0000-4000-8000-000000000001',1,'existing_client',
  current_setting('atlas.direct_client_key'),null,false);
select * from public.win_general_sales_opportunity(
  'f1200000-0000-4000-8000-000000000001',
  current_setting('atlas.win2_key'),
  'f1a00000-0000-4000-8000-000000000002',1,'existing_client',
  current_setting('atlas.direct_client_key'),null,false);
select * from public.win_general_sales_opportunity(
  'f1200000-0000-4000-8000-000000000001',
  current_setting('atlas.win3_key'),
  'f1a00000-0000-4000-8000-000000000003',1,'existing_client',
  current_setting('atlas.direct_client_key'),null,false);
select * from public.win_general_sales_opportunity(
  'f1200000-0000-4000-8000-000000000001',
  current_setting('atlas.win4_key'),
  'f1a00000-0000-4000-8000-000000000004',1,'existing_client',
  current_setting('atlas.direct_client_key'),null,false);
reset role;

select pg_catalog.set_config('atlas.managed_win_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000004','f1900000-0000-4000-8000-000000000005','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.managed_client_key',
  public.general_sales_client_key('f1100000-0000-4000-8000-000000000004','f1600000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('request.jwt.claim.sub','f1100000-0000-4000-8000-000000000004',true);
set local role authenticated;
select * from public.win_general_sales_opportunity(
  'f1200000-0000-4000-8000-000000000001',
  current_setting('atlas.managed_win_key'),
  'f1a00000-0000-4000-8000-000000000005',1,'existing_client',
  current_setting('atlas.managed_client_key'),null,false);
reset role;

insert into public.service_delivery_playbooks(
  id,organization_id,service_definition_id,created_by_membership_id
) values
  ('f1b00000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001','f1700000-0000-4000-8000-000000000001','f1300000-0000-4000-8000-000000000001'),
  ('f1b00000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001','f1700000-0000-4000-8000-000000000002','f1300000-0000-4000-8000-000000000001');
insert into public.service_delivery_playbook_versions(
  id,organization_id,playbook_id,version_number,state,revision,name,
  created_by_membership_id,activated_by_membership_id,activated_at
) values
  ('f1c00000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001','f1b00000-0000-4000-8000-000000000001',1,'draft',2,'Sold Strategy Launch','f1300000-0000-4000-8000-000000000001',null,null),
  ('f1c00000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001','f1b00000-0000-4000-8000-000000000002',1,'draft',2,'Sold Reporting Launch','f1300000-0000-4000-8000-000000000001',null,null);
select pg_catalog.set_config('atlas.service_playbook_mutation','allowed',true);
insert into public.service_delivery_playbook_obligation_templates(
  id,organization_id,playbook_version_id,family_code,title,instructions,
  schedule_type,first_due_offset_days,completion_evidence_required,
  responsible_role,display_order
) values (
  'f1d00000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001','f1c00000-0000-4000-8000-000000000001','kickoff','Complete kickoff',null,'one_time',0,true,'owner',1
);
update public.service_delivery_playbook_versions
set state='active',revision=3,
  activated_by_membership_id='f1300000-0000-4000-8000-000000000001',
  activated_at=pg_catalog.clock_timestamp(),
  updated_at=pg_catalog.clock_timestamp()+interval '1 second'
where id in (
  'f1c00000-0000-4000-8000-000000000001',
  'f1c00000-0000-4000-8000-000000000002'
);
select pg_catalog.set_config('atlas.service_playbook_mutation','',true);

select pg_catalog.set_config('atlas.no_onboarding_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.services_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.stale_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000001','f1900000-0000-4000-8000-000000000003','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.other_owner_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000002','f1900000-0000-4000-8000-000000000004','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.strategy_key',
  public.general_sales_service_key('f1100000-0000-4000-8000-000000000001','f1700000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.reporting_key',
  public.general_sales_service_key('f1100000-0000-4000-8000-000000000001','f1700000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.playbook_key',
  public.service_delivery_playbook_key('f1100000-0000-4000-8000-000000000001','f1c00000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.owner_key',
  public.service_delivery_playbook_owner_key('f1100000-0000-4000-8000-000000000001','f1300000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.playbook_client_key',
  public.service_delivery_playbook_client_key('f1100000-0000-4000-8000-000000000001','f1600000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.first_due_on',
  public.client_service_effective_date(
    'f1200000-0000-4000-8000-000000000001',now())::text,true);

select pg_catalog.set_config('request.jwt.claim.sub','f1100000-0000-4000-8000-000000000001',true);
set local role authenticated;
select results_eq(pg_catalog.format($q$select outcome::text,sold_service_count,replayed
  from public.record_won_sale_onboarding_decision(
    'f1200000-0000-4000-8000-000000000001',%L,
    'f1e00000-0000-4000-8000-000000000001',2,'no_onboarding',array[]::text[])$q$,
  current_setting('atlas.no_onboarding_key')),
  $$values ('no_onboarding'::text,0,false)$$,
  'explicit no-onboarding decision succeeds');
select results_eq(pg_catalog.format($q$select outcome::text,sold_service_count,replayed
  from public.record_won_sale_onboarding_decision(
    'f1200000-0000-4000-8000-000000000001',%L,
    'f1e00000-0000-4000-8000-000000000001',2,'no_onboarding',array[]::text[])$q$,
  current_setting('atlas.no_onboarding_key')),
  $$values ('no_onboarding'::text,0,true)$$,
  'exact decision replay succeeds before terminal checks');
select throws_ok(pg_catalog.format($q$select *
  from public.record_won_sale_onboarding_decision(
    'f1200000-0000-4000-8000-000000000001',%L,
    'f1e00000-0000-4000-8000-000000000001',2,'services_confirmed',array[%L])$q$,
  current_setting('atlas.no_onboarding_key'),current_setting('atlas.strategy_key')),
  '23505','WON_SALE_ONBOARDING_OPERATION_CONFLICT',
  'changed decision replay conflicts');
select throws_ok(pg_catalog.format($q$select *
  from public.record_won_sale_onboarding_decision(
    'f1200000-0000-4000-8000-000000000001',%L,
    'f1e00000-0000-4000-8000-000000000009',2,'services_confirmed',array[]::text[])$q$,
  current_setting('atlas.services_key')),
  '22023','WON_SALE_ONBOARDING_INVALID_INPUT',
  'services outcome requires a nonempty explicit selection');
select results_eq(pg_catalog.format($q$select outcome::text,sold_service_count,replayed
  from public.record_won_sale_onboarding_decision(
    'f1200000-0000-4000-8000-000000000001',%L,
    'f1e00000-0000-4000-8000-000000000002',2,'services_confirmed',array[%L,%L])$q$,
  current_setting('atlas.services_key'),current_setting('atlas.strategy_key'),
  current_setting('atlas.reporting_key')),
  $$values ('services_confirmed'::text,2,false)$$,
  'explicit sold Services decision succeeds');
reset role;

select is((select count(*) from public.won_sale_onboarding_decision_services
  where opportunity_id='f1900000-0000-4000-8000-000000000002'),2::bigint,
  'only the two explicitly confirmed Services are persisted');
select results_eq($$select service_code_snapshot,was_suggested
  from public.won_sale_onboarding_decision_services
  where opportunity_id='f1900000-0000-4000-8000-000000000002'
  order by service_code_snapshot$$,
  $$values ('sold_reporting'::text,false),('sold_strategy'::text,true)$$,
  'Service interests remain suggestion evidence rather than sold proof');
select is((select count(*) from public.client_services
  where organization_id='f1200000-0000-4000-8000-000000000001'),0::bigint,
  'decision creates no Client Service');
select is((select count(*) from public.service_obligations
  where organization_id='f1200000-0000-4000-8000-000000000001'),0::bigint,
  'decision creates no obligation');
select is((select count(*) from public.client_requests
  where organization_id='f1200000-0000-4000-8000-000000000001'),0::bigint,
  'decision creates no Client Request');

set local role authenticated;
select throws_ok(pg_catalog.format($q$select *
  from public.record_won_sale_onboarding_decision(
    'f1200000-0000-4000-8000-000000000001',%L,
    'f1e00000-0000-4000-8000-000000000003',99,'no_onboarding',array[]::text[])$q$,
  current_setting('atlas.stale_key')),
  '40001','WON_SALE_ONBOARDING_STALE_VERSION',
  'new stale decision fails without consuming operation identity');
select results_eq(pg_catalog.format($q$select service_code,blocker_code,
    pg_catalog.jsonb_array_length(eligible_owners)
  from public.get_won_sale_service_handoff_options(
    'f1200000-0000-4000-8000-000000000001',%L,%L,100)$q$,
  current_setting('atlas.services_key'),current_setting('atlas.strategy_key')),
  $$values ('sold_strategy'::text,null::text,1)$$,
  'handoff options expose only the active selected Playbook and eligible owner');
select results_eq(pg_catalog.format($q$select service_code,client_service_status,
    obligation_count,request_count,replayed
  from public.complete_won_sale_service_handoff(
    'f1200000-0000-4000-8000-000000000001',%L,%L,
    'f1f00000-0000-4000-8000-000000000001',2,%L,3,%L,
    current_setting('atlas.first_due_on')::date)$q$,
  current_setting('atlas.services_key'),current_setting('atlas.strategy_key'),
  current_setting('atlas.playbook_key'),current_setting('atlas.owner_key')),
  $$values ('sold_strategy'::text,'active'::text,1,0,false)$$,
  'explicit handoff atomically reuses the Playbook launch');
select results_eq(pg_catalog.format($q$select service_code,client_service_status,
    obligation_count,request_count,replayed
  from public.complete_won_sale_service_handoff(
    'f1200000-0000-4000-8000-000000000001',%L,%L,
    'f1f00000-0000-4000-8000-000000000001',2,%L,3,%L,
    current_setting('atlas.first_due_on')::date)$q$,
  current_setting('atlas.services_key'),current_setting('atlas.strategy_key'),
  current_setting('atlas.playbook_key'),current_setting('atlas.owner_key')),
  $$values ('sold_strategy'::text,'active'::text,1,0,true)$$,
  'exact handoff replay returns immutable result');
select throws_ok(pg_catalog.format($q$select *
  from public.complete_won_sale_service_handoff(
    'f1200000-0000-4000-8000-000000000001',%L,%L,
    'f1f00000-0000-4000-8000-000000000001',2,%L,3,%L,
    current_setting('atlas.first_due_on')::date+1)$q$,
  current_setting('atlas.services_key'),current_setting('atlas.strategy_key'),
  current_setting('atlas.playbook_key'),current_setting('atlas.owner_key')),
  '23505','WON_SALE_ONBOARDING_OPERATION_CONFLICT',
  'changed handoff replay conflicts before completed-state checks');
reset role;

select is((select count(*) from public.won_sale_service_handoffs
  where opportunity_id='f1900000-0000-4000-8000-000000000002'),1::bigint,
  'one immutable handoff exists for the Opportunity and Service');
select is((select count(*) from public.service_delivery_playbook_applications
  where organization_id='f1200000-0000-4000-8000-000000000001'),1::bigint,
  'one exact Playbook application exists');
select is((select count(*) from public.client_services
  where client_id='f1600000-0000-4000-8000-000000000001'),1::bigint,
  'one exact Client Service exists');
select is((select count(*) from public.service_obligations
  where organization_id='f1200000-0000-4000-8000-000000000001'),1::bigint,
  'one exact obligation exists');
select is((select count(*) from public.client_requests
  where organization_id='f1200000-0000-4000-8000-000000000001'),0::bigint,
  'no Request exists when the selected Playbook has no Request template');
set local role authenticated;
select is(coalesce((select pg_catalog.bool_or(
    pg_catalog.row_to_json(status)::text ~*
      '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')
  from public.get_won_sale_onboarding_status(
    'f1200000-0000-4000-8000-000000000001',
    current_setting('atlas.services_key')) status),false),false,
  'onboarding status projection contains no raw UUID');
select is(coalesce((select pg_catalog.bool_or(
    pg_catalog.row_to_json(portfolio)::text ~*
      '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')
  from public.get_managed_won_sale_onboarding_portfolio(
    'f1200000-0000-4000-8000-000000000001',100) portfolio),false),false,
  'post-Won portfolio projection contains no raw UUID');
select is(coalesce((select pg_catalog.bool_or(
    pg_catalog.row_to_json(lineage)::text ~*
      '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')
  from public.get_client_sales_service_lineage(
    'f1200000-0000-4000-8000-000000000001',
    current_setting('atlas.playbook_client_key'),100) lineage),false),false,
  'Client Sales-to-Service lineage projection contains no raw UUID');
reset role;
select throws_ok($$delete from public.won_sale_service_handoffs$$,
  '55000','WON_SALE_ONBOARDING_EVIDENCE_IMMUTABLE',
  'handoff evidence rejects deletion');

select pg_catalog.set_config('request.jwt.claim.sub','f1100000-0000-4000-8000-000000000002',true);
set local role authenticated;
select throws_ok(pg_catalog.format($q$select *
  from public.get_won_sale_onboarding_status(
    'f1200000-0000-4000-8000-000000000001',%L)$q$,
  current_setting('atlas.other_owner_key')),
  '42501','NOT_AUTHORIZED',
  'Salesperson cannot read another owner''s Won decision');
reset role;

select pg_catalog.set_config('request.jwt.claim.sub','f1100000-0000-4000-8000-000000000003',true);
set local role authenticated;
select throws_ok(pg_catalog.format($q$select *
  from public.get_won_sale_onboarding_status(
    'f1200000-0000-4000-8000-000000000001',%L)$q$,
  current_setting('atlas.services_key')),
  '42501','NOT_AUTHORIZED','wrong selected Organization fails closed');
reset role;

select pg_catalog.set_config('request.jwt.claim.sub','f1100000-0000-4000-8000-000000000004',true);
select pg_catalog.set_config('atlas.managed_opportunity_key',
  public.general_sales_opportunity_key('f1100000-0000-4000-8000-000000000004','f1900000-0000-4000-8000-000000000005','f1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.managed_reporting_key',
  public.general_sales_service_key('f1100000-0000-4000-8000-000000000004','f1700000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001'),true);
set local role authenticated;
select results_eq(pg_catalog.format($q$select outcome::text,sold_service_count
  from public.record_won_sale_onboarding_decision(
    'f1200000-0000-4000-8000-000000000001',%L,
    'f1e00000-0000-4000-8000-000000000004',2,'services_confirmed',array[%L])$q$,
  current_setting('atlas.managed_opportunity_key'),
  current_setting('atlas.managed_reporting_key')),
  $$values ('services_confirmed'::text,1)$$,
  'delegated Sales authority records an explicit decision');
reset role;
select is((select count(*) from public.managed_service_events
  where assignment_id='f1500000-0000-4000-8000-000000000001'
    and action='record_won_sale_onboarding_decision'),1::bigint,
  'delegated decision records immutable managed evidence');

update public.managed_service_operator_assignments
set status='revoked',version=version+1,revoked_at=pg_catalog.clock_timestamp()
where id='f1500000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select *
  from public.get_won_sale_service_handoff_options(
    'f1200000-0000-4000-8000-000000000001',%L,%L,100)$q$,
  current_setting('atlas.managed_opportunity_key'),
  current_setting('atlas.managed_reporting_key')),
  '42501','NOT_AUTHORIZED',
  'delegated assignment revocation immediately blocks handoff');
reset role;

select is((select count(*) from public.opportunities
  where organization_id='f1200000-0000-4000-8000-000000000001'),0::bigint,
  'workflow creates no Direct Mail Opportunity');
select is((select count(*) from public.campaigns
  where organization_id='f1200000-0000-4000-8000-000000000001'),0::bigint,
  'workflow creates no Direct Mail Campaign');
select is((select count(*) from public.artwork_packages
  where organization_id='f1200000-0000-4000-8000-000000000001'),0::bigint,
  'workflow creates no Artwork state');
select isnt((select result_snapshot::text
  from public.won_sale_onboarding_operations
  where operation_id='f1f00000-0000-4000-8000-000000000001') ~*
    '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',true,
  'browser-facing operation snapshot contains no raw UUID');

select * from finish();
rollback;

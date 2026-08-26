begin;
select no_plan();

select has_table('public','won_sale_existing_service_links','existing-Service linkage evidence exists');
select has_function('public','link_won_sale_to_existing_client_service',
  array['uuid','text','text','text','uuid','bigint'],'explicit linkage command exists');
select has_function('public','get_client_sales_service_lineage_v2',
  array['uuid','text','integer'],'safe Client 360 lineage V2 exists');
select is((select pg_catalog.count(*) from information_schema.table_privileges
  where table_schema='public' and table_name='won_sale_existing_service_links'
    and grantee in ('anon','authenticated','service_role')),0::bigint,
  'application roles have no raw linkage-table privileges');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
  ('e2100000-0000-4000-8000-000000000001','visibility-owner@test.invalid','x','{}',now(),now()),
  ('e2100000-0000-4000-8000-000000000002','visibility-sales@test.invalid','x','{}',now(),now()),
  ('e2100000-0000-4000-8000-000000000003','visibility-foreign@test.invalid','x','{}',now(),now());
insert into public.organizations(id,name,default_currency,timezone,timezone_confirmed,status) values
  ('e2200000-0000-4000-8000-000000000001','Visibility Client','USD','America/New_York',true,'active'),
  ('e2200000-0000-4000-8000-000000000002','Visibility Foreign','USD','America/New_York',true,'active');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('e2300000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000001','owner','active'),
  ('e2300000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000002','salesperson','active'),
  ('e2300000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000002','e2100000-0000-4000-8000-000000000003','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
  ('e2100000-0000-4000-8000-000000000001','Visibility Owner','visibility-owner@test.invalid','e2200000-0000-4000-8000-000000000001','active'),
  ('e2100000-0000-4000-8000-000000000002','Visibility Sales','visibility-sales@test.invalid','e2200000-0000-4000-8000-000000000001','active'),
  ('e2100000-0000-4000-8000-000000000003','Visibility Foreign','visibility-foreign@test.invalid','e2200000-0000-4000-8000-000000000002','active');

insert into public.clients(id,organization_id,name,normalized_name,status) values
  ('e2400000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','Existing Service Client','existing service client','active'),
  ('e2400000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000002','Foreign Visibility Client','foreign visibility client','active');
insert into public.service_definitions(id,organization_id,code,name,status) values
  ('e2500000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','existing_strategy','Existing Strategy','active');
insert into public.general_sales_opportunities(
  id,organization_id,title,source_type,client_id,owner_membership_id,
  created_by_membership_id,stage,version
) values (
  'e2600000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001',
  'Won Existing Strategy','manual','e2400000-0000-4000-8000-000000000001',
  'e2300000-0000-4000-8000-000000000001','e2300000-0000-4000-8000-000000000001','won',2
);
insert into public.general_sales_opportunity_events(
  id,organization_id,opportunity_id,actor_user_id,actor_membership_id,event_type,
  resulting_stage,resulting_owner_name,opportunity_version,resulting_client_id,
  client_resolution,create_separate_confirmed
) values (
  'e2700000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001',
  'e2600000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000001',
  'e2300000-0000-4000-8000-000000000001','won_client_linked','won','Visibility Owner',2,
  'e2400000-0000-4000-8000-000000000001','existing_client',false
);
insert into public.general_sales_won_client_linkages(
  id,organization_id,opportunity_id,client_id,actor_user_id,actor_membership_id,
  resolution,duplicate_candidate_count,create_separate_confirmed,client_created,
  opportunity_event_id
) values (
  'e2800000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001',
  'e2600000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001',
  'e2100000-0000-4000-8000-000000000001','e2300000-0000-4000-8000-000000000001',
  'existing_client',0,false,false,'e2700000-0000-4000-8000-000000000001'
);
insert into public.won_sale_onboarding_decisions(
  id,organization_id,opportunity_id,won_client_linkage_id,client_id,outcome,
  sold_service_count,won_opportunity_version,actor_user_id,actor_membership_id
) values (
  'e2900000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001',
  'e2600000-0000-4000-8000-000000000001','e2800000-0000-4000-8000-000000000001',
  'e2400000-0000-4000-8000-000000000001','services_confirmed',1,2,
  'e2100000-0000-4000-8000-000000000001','e2300000-0000-4000-8000-000000000001'
);
insert into public.won_sale_onboarding_decision_services(
  organization_id,decision_id,opportunity_id,client_id,service_definition_id,
  service_code_snapshot,service_name_snapshot,was_suggested
) values (
  'e2200000-0000-4000-8000-000000000001','e2900000-0000-4000-8000-000000000001',
  'e2600000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001',
  'e2500000-0000-4000-8000-000000000001','existing_strategy','Existing Strategy',true
);
insert into public.client_services(
  id,organization_id,client_id,service_definition_id,status,
  primary_owner_membership_id,started_on,created_at,updated_at
) values (
  'e2a00000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001',
  'e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001',
  'active','e2300000-0000-4000-8000-000000000001','2026-01-15',
  '2026-01-15 12:00:00+00','2026-01-15 12:00:00+00'
);

select pg_catalog.set_config('atlas.opportunity_key',public.general_sales_opportunity_key(
  'e2100000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.service_key',public.general_sales_service_key(
  'e2100000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.client_service_key',public.won_sale_existing_client_service_key(
  'e2100000-0000-4000-8000-000000000001','e2a00000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.client_key',public.service_delivery_playbook_client_key(
  'e2100000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001'),true);

select pg_catalog.set_config('request.jwt.claim.sub','e2100000-0000-4000-8000-000000000001',true);
set local role authenticated;
select results_eq(pg_catalog.format($q$select service_code,client_service_status,blocker_code
  from public.get_won_sale_existing_service_link_option(
    'e2200000-0000-4000-8000-000000000001',%L,%L)$q$,
  current_setting('atlas.opportunity_key'),current_setting('atlas.service_key')),
  $$values ('existing_strategy'::text,'active'::text,null::text)$$,
  'exact active Client Service is offered without internal identity');
select results_eq(pg_catalog.format($q$select service_code,client_service_status,replayed
  from public.link_won_sale_to_existing_client_service(
    'e2200000-0000-4000-8000-000000000001',%L,%L,%L,
    'e2b00000-0000-4000-8000-000000000001',2)$q$,
  current_setting('atlas.opportunity_key'),current_setting('atlas.service_key'),
  current_setting('atlas.client_service_key')),
  $$values ('existing_strategy'::text,'active'::text,false)$$,
  'explicit existing-Service linkage succeeds');
select results_eq(pg_catalog.format($q$select service_code,replayed
  from public.link_won_sale_to_existing_client_service(
    'e2200000-0000-4000-8000-000000000001',%L,%L,%L,
    'e2b00000-0000-4000-8000-000000000001',2)$q$,
  current_setting('atlas.opportunity_key'),current_setting('atlas.service_key'),
  current_setting('atlas.client_service_key')),
  $$values ('existing_strategy'::text,true)$$,
  'exact replay succeeds before resolved-state checks');
select throws_ok(pg_catalog.format($q$select * from public.link_won_sale_to_existing_client_service(
  'e2200000-0000-4000-8000-000000000001',%L,%L,%L,
  'e2b00000-0000-4000-8000-000000000001',3)$q$,
  current_setting('atlas.opportunity_key'),current_setting('atlas.service_key'),
  current_setting('atlas.client_service_key')),
  '23505','WON_SALE_ONBOARDING_OPERATION_CONFLICT','changed replay conflicts before terminal checks');
select throws_ok(pg_catalog.format($q$select * from public.link_won_sale_to_existing_client_service(
  'e2200000-0000-4000-8000-000000000001',%L,%L,%L,
  'e2b00000-0000-4000-8000-000000000002',99)$q$,
  current_setting('atlas.opportunity_key'),current_setting('atlas.service_key'),
  current_setting('atlas.client_service_key')),
  '40001','WON_SALE_ONBOARDING_STALE_VERSION','new stale command fails before resolved-state checks');
select results_eq(pg_catalog.format($q$select handoff_count,evaluation_complete
  from public.get_won_sale_onboarding_status('e2200000-0000-4000-8000-000000000001',%L)$q$,
  current_setting('atlas.opportunity_key')),$$values (1,true)$$,
  'status counts explicit existing-Service resolution');
select results_eq($$select evaluated_count,evaluation_complete from public.get_managed_won_sale_onboarding_portfolio(
  'e2200000-0000-4000-8000-000000000001',100)$$,$$values (0,true)$$,
  'resolved sale clears onboarding attention with a complete empty window');
select results_eq(pg_catalog.format($q$select onboarding_status,client_service_status
  from public.get_client_sales_service_lineage_v2(
    'e2200000-0000-4000-8000-000000000001',%L,100)$q$,current_setting('atlas.client_key')),
  $$values ('existing_service_linked'::text,'active'::text)$$,
  'Client 360 lineage distinguishes explicit existing-Service resolution');
select results_eq($$select onboarding_status,client_service_status
  from public.get_client_sales_service_lineage_v2(
    'e2200000-0000-4000-8000-000000000001',
    'e2400000-0000-4000-8000-000000000001',100)$$,
  $$values ('existing_service_linked'::text,'active'::text)$$,
  'authorized canonical Client UUID resolves the exact active same-Organization Client');
select throws_ok($$select * from public.get_client_sales_service_lineage_v2(
    'e2200000-0000-4000-8000-000000000001',
    'e2400000-0000-4000-8000-000000000002',100)$$,
  '42501','NOT_AUTHORIZED',
  'foreign canonical Client UUID fails closed without existence leakage');
select is(coalesce((select pg_catalog.bool_or(pg_catalog.row_to_json(lineage)::text ~*
  '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')
  from public.get_client_sales_service_lineage_v2(
    'e2200000-0000-4000-8000-000000000001',
    'e2400000-0000-4000-8000-000000000001',100) lineage),false),false,
  'canonical Client UUID input does not appear in Client 360 V2 output');
reset role;

select is((select status from public.client_services where id='e2a00000-0000-4000-8000-000000000001'),'active','link changes no Client Service state');
select is((select updated_at from public.client_services where id='e2a00000-0000-4000-8000-000000000001'),'2026-01-15 12:00:00+00'::timestamptz,'link changes no Client Service timestamps');
select is((select pg_catalog.count(*) from public.service_delivery_playbook_applications where organization_id='e2200000-0000-4000-8000-000000000001'),0::bigint,'link creates no Playbook application');
select is((select pg_catalog.count(*) from public.service_obligations where organization_id='e2200000-0000-4000-8000-000000000001'),0::bigint,'link creates no obligation');
select is((select pg_catalog.count(*) from public.client_requests where organization_id='e2200000-0000-4000-8000-000000000001'),0::bigint,'link creates no Client Request');
select throws_ok($$delete from public.won_sale_existing_service_links$$,'55000',
  'WON_SALE_ONBOARDING_EVIDENCE_IMMUTABLE','linkage evidence is immutable');
select isnt((select result_snapshot::text from public.won_sale_onboarding_operations
  where operation_id='e2b00000-0000-4000-8000-000000000001') ~*
  '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',true,
  'operation result contains no raw UUID');

select pg_catalog.set_config('request.jwt.claim.sub','e2100000-0000-4000-8000-000000000002',true);
select pg_catalog.set_config('atlas.sales_opportunity_key',public.general_sales_opportunity_key(
  'e2100000-0000-4000-8000-000000000002','e2600000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.sales_service_key',public.general_sales_service_key(
  'e2100000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001'),true);
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.get_won_sale_existing_service_link_option(
  'e2200000-0000-4000-8000-000000000001',%L,%L)$q$,
  current_setting('atlas.sales_opportunity_key'),current_setting('atlas.sales_service_key')),
  '42501','NOT_AUTHORIZED','unauthorized role fails closed');
reset role;

select pg_catalog.set_config('request.jwt.claim.sub','e2100000-0000-4000-8000-000000000003',true);
set local role authenticated;
select throws_ok($$select * from public.get_client_sales_service_lineage_v2(
    'e2200000-0000-4000-8000-000000000001',
    'e2400000-0000-4000-8000-000000000001',100)$$,
  '42501','NOT_AUTHORIZED',
  'canonical Client UUID fails closed when the selected Organization is wrong');
select throws_ok(pg_catalog.format($q$select * from public.get_won_sale_existing_service_link_option(
  'e2200000-0000-4000-8000-000000000001',%L,%L)$q$,
  current_setting('atlas.opportunity_key'),current_setting('atlas.service_key')),
  '42501','NOT_AUTHORIZED','wrong selected Organization fails closed');
reset role;

select has_function('public','get_provider_won_sale_onboarding_portfolio',
  array['integer'],'provider-root Won onboarding projection exists');
select has_function('public','enter_provider_won_sale_onboarding_portfolio_item',
  array['text'],'provider-root Won onboarding focused entry exists');
select function_privs_are('public','get_provider_won_sale_onboarding_portfolio',
  array['integer'],'authenticated',array['EXECUTE'],
  'provider-root projection is an authenticated RPC');
select function_privs_are('public','enter_provider_won_sale_onboarding_portfolio_item',
  array['text'],'authenticated',array['EXECUTE'],
  'provider-root focused entry is an authenticated RPC');
select ok(pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_function_result(
  'public.get_provider_won_sale_onboarding_portfolio(integer)'::regprocedure
)), '_id')=0,'provider-root result signature exposes no raw identity columns');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
  ('f3100000-0000-4000-8000-000000000001','provider-dual@test.invalid','x','{}',now(),now()),
  ('f3100000-0000-4000-8000-000000000002','provider-sales@test.invalid','x','{}',now(),now()),
  ('f3100000-0000-4000-8000-000000000003','provider-rep@test.invalid','x','{}',now(),now()),
  ('f3100000-0000-4000-8000-000000000004','provider-service@test.invalid','x','{}',now(),now());
insert into public.organizations(id,name,default_currency,timezone,timezone_confirmed,status) values
  ('f3200000-0000-4000-8000-000000000001','304 Visibility Provider','USD','UTC',true,'active');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('f3300000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000001','owner','active'),
  ('f3300000-0000-4000-8000-000000000002','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000002','owner','active'),
  ('f3300000-0000-4000-8000-000000000003','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000003','salesperson','active'),
  ('f3300000-0000-4000-8000-000000000004','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000004','administrator','active'),
  ('f3310000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000001','administrator','archived'),
  ('f3310000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000002','administrator','archived'),
  ('f3310000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000003','salesperson','archived'),
  ('f3310000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000004','administrator','archived');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
  ('f3100000-0000-4000-8000-000000000001','Provider Dual','provider-dual@test.invalid','f3200000-0000-4000-8000-000000000001','active'),
  ('f3100000-0000-4000-8000-000000000002','Provider Sales','provider-sales@test.invalid','f3200000-0000-4000-8000-000000000001','active'),
  ('f3100000-0000-4000-8000-000000000003','Provider Rep','provider-rep@test.invalid','f3200000-0000-4000-8000-000000000001','active'),
  ('f3100000-0000-4000-8000-000000000004','Provider Service','provider-service@test.invalid','f3200000-0000-4000-8000-000000000001','active');
insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values ('f3400000-0000-4000-8000-000000000001',
  'f3200000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001',
  array['sales','service_delivery']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values
  ('f3500000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000001','f3300000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','administrator',array['sales','service_delivery']::public.managed_service_scope[],'active'),
  ('f3500000-0000-4000-8000-000000000002','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000002','f3300000-0000-4000-8000-000000000002','f3310000-0000-4000-8000-000000000002','administrator',array['sales']::public.managed_service_scope[],'active'),
  ('f3500000-0000-4000-8000-000000000003','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000003','f3300000-0000-4000-8000-000000000003','f3310000-0000-4000-8000-000000000003','salesperson',array['sales']::public.managed_service_scope[],'active'),
  ('f3500000-0000-4000-8000-000000000004','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000004','f3300000-0000-4000-8000-000000000004','f3310000-0000-4000-8000-000000000004','administrator',array['service_delivery']::public.managed_service_scope[],'active');

insert into public.general_sales_opportunities(
  id,organization_id,title,source_type,client_id,owner_membership_id,
  owner_assignment_id,owner_relationship_id,owner_provider_organization_id,
  created_by_membership_id,created_by_assignment_id,
  created_by_relationship_id,created_by_provider_organization_id,stage,version
) values
  ('f3600000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','Provider Handoff Required','manual','e2400000-0000-4000-8000-000000000001',null,'f3500000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','won',2),
  ('f3600000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','Provider Decision Required','manual','e2400000-0000-4000-8000-000000000001',null,'f3500000-0000-4000-8000-000000000003','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','won',2),
  ('f3600000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','Provider No Onboarding','manual','e2400000-0000-4000-8000-000000000001',null,'f3500000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','won',2),
  ('f3600000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000001','Direct Sales Coarse','manual','e2400000-0000-4000-8000-000000000001','e2300000-0000-4000-8000-000000000002',null,null,null,'e2300000-0000-4000-8000-000000000001',null,null,null,'won',2);
insert into public.general_sales_opportunity_events(
  id,organization_id,opportunity_id,actor_user_id,actor_membership_id,
  actor_assignment_id,event_type,resulting_stage,resulting_owner_name,
  opportunity_version,resulting_client_id,client_resolution,create_separate_confirmed
) values
  ('f3700000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','won_client_linked','won','Provider Dual',2,'e2400000-0000-4000-8000-000000000001','existing_client',false),
  ('f3700000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000002','f3100000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','won_client_linked','won','Provider Rep',2,'e2400000-0000-4000-8000-000000000001','existing_client',false),
  ('f3700000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000003','f3100000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','won_client_linked','won','Provider Dual',2,'e2400000-0000-4000-8000-000000000001','existing_client',false),
  ('f3700000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000004','e2100000-0000-4000-8000-000000000001','e2300000-0000-4000-8000-000000000001',null,'won_client_linked','won','Visibility Sales',2,'e2400000-0000-4000-8000-000000000001','existing_client',false);
insert into public.general_sales_won_client_linkages(
  id,organization_id,opportunity_id,client_id,actor_user_id,actor_membership_id,
  actor_assignment_id,resolution,duplicate_candidate_count,
  create_separate_confirmed,client_created,opportunity_event_id
) values
  ('f3800000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','existing_client',0,false,false,'f3700000-0000-4000-8000-000000000001'),
  ('f3800000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000002','e2400000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','existing_client',0,false,false,'f3700000-0000-4000-8000-000000000002'),
  ('f3800000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000003','e2400000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','existing_client',0,false,false,'f3700000-0000-4000-8000-000000000003'),
  ('f3800000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000004','e2400000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000001','e2300000-0000-4000-8000-000000000001',null,'existing_client',0,false,false,'f3700000-0000-4000-8000-000000000004');
insert into public.won_sale_onboarding_decisions(
  id,organization_id,opportunity_id,won_client_linkage_id,client_id,outcome,
  sold_service_count,won_opportunity_version,actor_user_id,actor_membership_id,
  actor_assignment_id,actor_relationship_id,actor_provider_organization_id
) values
  ('f3900000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','f3800000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','services_confirmed',1,2,'f3100000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001'),
  ('f3900000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000003','f3800000-0000-4000-8000-000000000003','e2400000-0000-4000-8000-000000000001','no_onboarding',0,2,'f3100000-0000-4000-8000-000000000001','f3310000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001'),
  ('f3900000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000004','f3800000-0000-4000-8000-000000000004','e2400000-0000-4000-8000-000000000001','services_confirmed',1,2,'e2100000-0000-4000-8000-000000000001','e2300000-0000-4000-8000-000000000001',null,null,null);
insert into public.won_sale_onboarding_decision_services(
  organization_id,decision_id,opportunity_id,client_id,service_definition_id,
  service_code_snapshot,service_name_snapshot,was_suggested
) values
  ('e2200000-0000-4000-8000-000000000001','f3900000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','existing_strategy','Existing Strategy',true),
  ('e2200000-0000-4000-8000-000000000001','f3900000-0000-4000-8000-000000000004','f3600000-0000-4000-8000-000000000004','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','existing_strategy','Existing Strategy',false);

select pg_catalog.set_config('atlas.provider_dual_decision_key',
  public.general_sales_opportunity_key('f3100000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001'),true);

set local request.jwt.claim.sub='f3100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select pg_catalog.count(*) from public.get_provider_won_sale_onboarding_portfolio(100) where item_key is not null),3::bigint,'provider administrator sees only active Won onboarding attention');
select results_eq($$select evaluated_relationship_count,evaluated_opportunity_count,is_applicable,evaluation_complete from public.get_provider_won_sale_onboarding_portfolio(100) limit 1$$,$$values (1,5,true,true)$$,'provider metadata proves a complete five-Opportunity window');
select results_eq($$select attention_code,operational_details_available,sold_service_count,resolved_service_count from public.get_provider_won_sale_onboarding_portfolio(100) where opportunity_title='Provider Handoff Required'$$,$$values ('service_handoff_required'::text,true,1,0)$$,'dual scope exposes exact unresolved counts');
select is_empty($$select 1 from public.get_provider_won_sale_onboarding_portfolio(100) where opportunity_title in ('Provider No Onboarding','Won Existing Strategy')$$,'terminal no-onboarding and completed sale produce no provider attention');
select is(coalesce((select pg_catalog.bool_or(pg_catalog.row_to_json(portfolio)::text ~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}') from public.get_provider_won_sale_onboarding_portfolio(100) portfolio),false),false,'provider projection contains no raw UUID');
select results_eq($$select is_truncated,evaluation_complete from public.get_provider_won_sale_onboarding_portfolio(1) limit 1$$,$$values (true,false)$$,'bounded provider attention reports truncation and incompleteness');
select results_eq(pg_catalog.format($q$select destination_kind from public.enter_provider_won_sale_onboarding_portfolio_item(%L)$q$,current_setting('atlas.provider_dual_decision_key')),$$values ('general_sales_opportunity'::text)$$,'focused provider entry activates an exact visible onboarding Opportunity');
reset role;
select results_eq($$select active_organization_id,active_managed_service_assignment_id from public.profiles where id='f3100000-0000-4000-8000-000000000001'$$,$$values ('e2200000-0000-4000-8000-000000000001'::uuid,'f3500000-0000-4000-8000-000000000001'::uuid)$$,'focused entry selects only the exact managed assignment');
set local role authenticated;
select ok((select pg_catalog.bool_and(operational_details_available
    and handoff_count is not null)
  from public.get_managed_won_sale_onboarding_portfolio(
    'e2200000-0000-4000-8000-000000000001',100)
  where opportunity_key is not null),
  'focused managed dual-scope Client context receives authorized handoff counts');
reset role;
update public.profiles set active_organization_id='f3200000-0000-4000-8000-000000000001',active_managed_service_assignment_id=null where id='f3100000-0000-4000-8000-000000000001';

set local request.jwt.claim.sub='f3100000-0000-4000-8000-000000000002';
set local role authenticated;
select results_eq($$select attention_code,operational_details_available,sold_service_count,resolved_service_count from public.get_provider_won_sale_onboarding_portfolio(100) where opportunity_title='Provider Handoff Required'$$,$$values ('service_delivery_scope_required'::text,false,null::integer,null::integer)$$,'Sales-only provider receives a coarse blocker and no Service Delivery counts');
select is((select evaluation_complete from public.get_provider_won_sale_onboarding_portfolio(100) limit 1),true,'intentional Sales-only redaction does not make an otherwise complete window false');
reset role;

set local request.jwt.claim.sub='f3100000-0000-4000-8000-000000000003';
set local role authenticated;
select results_eq($$select opportunity_title,attention_code from public.get_provider_won_sale_onboarding_portfolio(100) where item_key is not null$$,$$values ('Provider Decision Required'::text,'decision_required'::text)$$,'provider Salesperson sees only their assigned Won attention');
reset role;

set local request.jwt.claim.sub='f3100000-0000-4000-8000-000000000004';
set local role authenticated;
select ok((select item_key is null and not is_applicable
    and evaluated_relationship_count=0 and evaluated_opportunity_count=0
    and evaluation_complete
  from public.get_provider_won_sale_onboarding_portfolio(100) limit 1),
  'provider operator without Sales scope receives a non-applicable sentinel');
reset role;

set local request.jwt.claim.sub='e2100000-0000-4000-8000-000000000002';
set local role authenticated;
select results_eq($$select opportunity_title,attention_code,operational_details_available,handoff_count,evaluation_complete from public.get_managed_won_sale_onboarding_portfolio('e2200000-0000-4000-8000-000000000001',100) where opportunity_key is not null$$,$$values ('Direct Sales Coarse'::text,'service_handoff_required'::text,false,null::integer,false)$$,'client-context Sales-only caller receives coarse incomplete attention without handoff counts');
reset role;

update public.organization_client_operations_entitlements set enabled=false
where organization_id='e2200000-0000-4000-8000-000000000001';
set local request.jwt.claim.sub='e2100000-0000-4000-8000-000000000001';
set local role authenticated;
select ok((select pg_catalog.bool_and(not operational_details_available
    and handoff_count is null and not evaluation_complete)
  from public.get_managed_won_sale_onboarding_portfolio(
    'e2200000-0000-4000-8000-000000000001',100)
  where opportunity_key is not null),
  'disabled Client Ops keeps direct Owner attention coarse and incomplete');
reset role;
update public.organization_client_operations_entitlements set enabled=true
where organization_id='e2200000-0000-4000-8000-000000000001';

update public.managed_service_operator_assignments set status='revoked',version=version+1,revoked_at=now() where id='f3500000-0000-4000-8000-000000000001';
set local request.jwt.claim.sub='f3100000-0000-4000-8000-000000000002';
set local role authenticated;
select is((select evaluation_complete from public.get_provider_won_sale_onboarding_portfolio(100) limit 1),false,'revoked Opportunity owner makes the provider evaluation incomplete');
select is_empty($$select 1 from public.get_provider_won_sale_onboarding_portfolio(100) where opportunity_title='Provider Handoff Required'$$,'stale owner attention is skipped rather than projected');
reset role;
set local request.jwt.claim.sub='f3100000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok($$select * from public.get_provider_won_sale_onboarding_portfolio(100)$$,'42501','NOT_AUTHORIZED','revoked provider assignment immediately denies its operator');
select throws_ok(pg_catalog.format($q$select * from public.enter_provider_won_sale_onboarding_portfolio_item(%L)$q$,current_setting('atlas.provider_dual_decision_key')),'42501','WON_SALE_ONBOARDING_ITEM_UNAVAILABLE','exact focused destination fails closed after assignment revocation');
reset role;

update public.managed_service_relationships set status='revoked',version=version+1,revoked_at=now() where id='f3400000-0000-4000-8000-000000000001';
set local request.jwt.claim.sub='f3100000-0000-4000-8000-000000000002';
set local role authenticated;
select throws_ok($$select * from public.get_provider_won_sale_onboarding_portfolio(100)$$,'42501','NOT_AUTHORIZED','revoked relationship immediately denies provider-root onboarding');
select throws_ok($$select * from public.enter_provider_won_sale_onboarding_portfolio_item('msp1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')$$,'42501','WON_SALE_ONBOARDING_ITEM_UNAVAILABLE','revoked or forged focused provider destination fails closed');
reset role;

set local request.jwt.claim.sub='e2100000-0000-4000-8000-000000000003';
set local role authenticated;
select throws_ok($$select * from public.get_provider_won_sale_onboarding_portfolio(100)$$,'42501','NOT_AUTHORIZED','wrong selected Organization cannot inspect provider applicability');
reset role;

select * from finish();
rollback;

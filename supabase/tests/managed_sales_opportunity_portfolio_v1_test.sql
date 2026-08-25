begin;
create extension if not exists pgtap;
select no_plan();

select has_function(
  'public', 'get_managed_sales_opportunity_portfolio', array['integer'],
  'bounded managed Sales Opportunity projection exists'
);
select has_function(
  'public', 'enter_managed_sales_opportunity_portfolio_item', array['text'],
  'opaque managed Sales Opportunity entry exists'
);
select function_privs_are(
  'public', 'get_managed_sales_opportunity_portfolio', array['integer'],
  'authenticated', array['EXECUTE'],
  'portfolio projection is an authenticated RPC'
);
select function_privs_are(
  'public', 'enter_managed_sales_opportunity_portfolio_item', array['text'],
  'authenticated', array['EXECUTE'],
  'focused entry is an authenticated RPC'
);
select has_function('public', 'get_general_sales_opportunity_detail',
  array['uuid','text'], 'strict focused Opportunity detail exists');
select has_function('public', 'update_general_sales_opportunity_detail',
  array['uuid','text','uuid','bigint','text','text','timestamp with time zone',
    'text','text[]','text','text'],
  'same-stage focused Opportunity update exists');
select has_function('public', 'get_general_sales_client_opportunities',
  array['uuid','uuid','integer'], 'exact-Client Opportunity projection exists');
select function_privs_are('public', 'update_general_sales_opportunity_detail',
  array['uuid','text','uuid','bigint','text','text','timestamp with time zone',
    'text','text[]','text','text'],
  'authenticated', array['EXECUTE'],
  'focused detail update is an authenticated RPC');
select function_privs_are('public', 'get_general_sales_client_opportunities',
  array['uuid','uuid','integer'], 'authenticated', array['EXECUTE'],
  'Client 360 projection is an authenticated RPC');
select ok(pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_function_result(
  'public.get_general_sales_opportunity_detail(uuid,text)'::regprocedure
)), '_id') = 0,
  'focused detail signature exposes no raw identity columns');
select ok(pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_function_result(
  'public.get_general_sales_client_opportunities(uuid,uuid,integer)'::regprocedure
)), '_id') = 0,
  'Client 360 signature exposes no raw identity columns');
select ok(
  pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_function_result(
    'public.get_managed_sales_opportunity_portfolio(integer)'::regprocedure
  )), '_id') = 0,
  'portfolio result exposes no raw identity columns'
);
select ok(
  pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_function_result(
    'public.get_managed_sales_opportunity_portfolio(integer)'::regprocedure
  )), 'value') = 0
  and pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_function_result(
    'public.get_managed_sales_opportunity_portfolio(integer)'::regprocedure
  )), 'currency') = 0,
  'cross-client portfolio result exposes no commercial values'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('b1100000-0000-4000-8000-000000000001','opportunity-admin@test.invalid','x','{}',now(),now()),
  ('b1100000-0000-4000-8000-000000000002','opportunity-sales@test.invalid','x','{}',now(),now()),
  ('b1100000-0000-4000-8000-000000000003','opportunity-service@test.invalid','x','{}',now(),now()),
  ('b1100000-0000-4000-8000-000000000004','opportunity-client@test.invalid','x','{}',now(),now());

insert into public.organizations(
  id, name, timezone, timezone_confirmed, default_currency, status
) values
  ('b1200000-0000-4000-8000-000000000001','304 Sales Provider','UTC',true,'USD','active'),
  ('b1200000-0000-4000-8000-000000000011','Managed Sales North','UTC',true,'USD','active'),
  ('b1200000-0000-4000-8000-000000000012','Managed Sales Pending','UTC',false,'USD','active'),
  ('b1200000-0000-4000-8000-000000000013','Managed Service Only','UTC',true,'USD','active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('b1300000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000001','owner','active'),
  ('b1300000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000002','salesperson','active'),
  ('b1300000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000003','administrator','active'),
  ('b1300000-0000-4000-8000-000000000004','b1200000-0000-4000-8000-000000000011','b1100000-0000-4000-8000-000000000004','owner','active'),
  ('b1310000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000011','b1100000-0000-4000-8000-000000000001','administrator','archived'),
  ('b1310000-0000-4000-8000-000000000012','b1200000-0000-4000-8000-000000000012','b1100000-0000-4000-8000-000000000001','administrator','archived'),
  ('b1310000-0000-4000-8000-000000000013','b1200000-0000-4000-8000-000000000011','b1100000-0000-4000-8000-000000000002','salesperson','archived'),
  ('b1310000-0000-4000-8000-000000000014','b1200000-0000-4000-8000-000000000013','b1100000-0000-4000-8000-000000000003','administrator','archived');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values
  ('b1100000-0000-4000-8000-000000000001','Opportunity Admin','opportunity-admin@test.invalid','b1200000-0000-4000-8000-000000000001','active'),
  ('b1100000-0000-4000-8000-000000000002','Opportunity Sales','opportunity-sales@test.invalid','b1200000-0000-4000-8000-000000000001','active'),
  ('b1100000-0000-4000-8000-000000000003','Service Operator','opportunity-service@test.invalid','b1200000-0000-4000-8000-000000000001','active'),
  ('b1100000-0000-4000-8000-000000000004','Client Owner','opportunity-client@test.invalid','b1200000-0000-4000-8000-000000000011','active');

insert into public.managed_service_relationships(
  id, provider_organization_id, client_organization_id, scopes, status
) values
  ('b1400000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000011',array['sales']::public.managed_service_scope[],'active'),
  ('b1400000-0000-4000-8000-000000000012','b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000012',array['sales']::public.managed_service_scope[],'active'),
  ('b1400000-0000-4000-8000-000000000013','b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000013',array['service_delivery']::public.managed_service_scope[],'active');

insert into public.managed_service_operator_assignments(
  id, relationship_id, provider_organization_id, client_organization_id,
  operator_user_id, provider_membership_id, execution_membership_id,
  effective_role, scopes, status
) values
  ('b1500000-0000-4000-8000-000000000011','b1400000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000011','b1100000-0000-4000-8000-000000000001','b1300000-0000-4000-8000-000000000001','b1310000-0000-4000-8000-000000000011','administrator',array['sales']::public.managed_service_scope[],'active'),
  ('b1500000-0000-4000-8000-000000000012','b1400000-0000-4000-8000-000000000012','b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000012','b1100000-0000-4000-8000-000000000001','b1300000-0000-4000-8000-000000000001','b1310000-0000-4000-8000-000000000012','administrator',array['sales']::public.managed_service_scope[],'active'),
  ('b1500000-0000-4000-8000-000000000013','b1400000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000011','b1100000-0000-4000-8000-000000000002','b1300000-0000-4000-8000-000000000002','b1310000-0000-4000-8000-000000000013','salesperson',array['sales']::public.managed_service_scope[],'active'),
  ('b1500000-0000-4000-8000-000000000014','b1400000-0000-4000-8000-000000000013','b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000013','b1100000-0000-4000-8000-000000000003','b1300000-0000-4000-8000-000000000003','b1310000-0000-4000-8000-000000000014','administrator',array['service_delivery']::public.managed_service_scope[],'active');

insert into public.clients(id, organization_id, name, normalized_name, status)
values
  ('b1600000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000011','North Dental','north dental','active'),
  ('b1600000-0000-4000-8000-000000000012','b1200000-0000-4000-8000-000000000011','North Dental Group','north dental group','active'),
  ('b1600000-0000-4000-8000-000000000013','b1200000-0000-4000-8000-000000000012','Pending Client','pending client','active'),
  ('b1600000-0000-4000-8000-000000000014','b1200000-0000-4000-8000-000000000013','Service Client','service client','active');
insert into public.service_definitions(id, organization_id, code, name, status)
values
  ('b1700000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000011','growth','Growth Service','active'),
  ('b1700000-0000-4000-8000-000000000012','b1200000-0000-4000-8000-000000000011','search','Search Service','active');

insert into public.managed_leads(
  id, organization_id, provider_organization_id, managed_relationship_id,
  created_by_assignment_id, assigned_assignment_id, business_name,
  contact_name, contact_email, source_label, stage, next_follow_up_on
) values (
  'b1800000-0000-4000-8000-000000000011',
  'b1200000-0000-4000-8000-000000000011',
  'b1200000-0000-4000-8000-000000000001',
  'b1400000-0000-4000-8000-000000000011',
  'b1500000-0000-4000-8000-000000000011',
  'b1500000-0000-4000-8000-000000000013',
  'Converted Dental', 'Private Contact', 'private@test.invalid',
  'Referral', 'converted', null
);

insert into public.general_sales_opportunities(
  id, organization_id, title, source_type, source_managed_lead_id,
  client_id, prospect_name, owner_membership_id, owner_assignment_id,
  owner_relationship_id, owner_provider_organization_id,
  created_by_membership_id, created_by_assignment_id,
  created_by_relationship_id, created_by_provider_organization_id,
  stage, next_action, next_action_due_at, estimated_value_cents, currency
) values
  ('b1900000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000011','Converted Growth','managed_lead','b1800000-0000-4000-8000-000000000011',null,'Converted Dental',null,'b1500000-0000-4000-8000-000000000013','b1400000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000001','b1310000-0000-4000-8000-000000000011','b1500000-0000-4000-8000-000000000011','b1400000-0000-4000-8000-000000000011','b1200000-0000-4000-8000-000000000001','new','Schedule discovery',now() - interval '1 day',990000,'USD'),
  ('b1900000-0000-4000-8000-000000000012','b1200000-0000-4000-8000-000000000011','North Proposal','manual',null,'b1600000-0000-4000-8000-000000000011',null,'b1300000-0000-4000-8000-000000000004',null,null,null,'b1300000-0000-4000-8000-000000000004',null,null,null,'proposal','Review proposal',now() + interval '1 day',250000,'USD'),
  ('b1900000-0000-4000-8000-000000000013','b1200000-0000-4000-8000-000000000011','Closed History','manual',null,'b1600000-0000-4000-8000-000000000011',null,'b1300000-0000-4000-8000-000000000004',null,null,null,'b1300000-0000-4000-8000-000000000004',null,null,null,'lost',null,null,null,null),
  ('b1900000-0000-4000-8000-000000000014','b1200000-0000-4000-8000-000000000012','Pending Decision','manual',null,null,'Pending Prospect',null,'b1500000-0000-4000-8000-000000000012','b1400000-0000-4000-8000-000000000012','b1200000-0000-4000-8000-000000000001','b1310000-0000-4000-8000-000000000012','b1500000-0000-4000-8000-000000000012','b1400000-0000-4000-8000-000000000012','b1200000-0000-4000-8000-000000000001','decision','Confirm decision',now(),null,null);

insert into public.general_sales_opportunity_service_interests(
  organization_id, opportunity_id, service_definition_id, is_primary
) values (
  'b1200000-0000-4000-8000-000000000011',
  'b1900000-0000-4000-8000-000000000011',
  'b1700000-0000-4000-8000-000000000011', true
);

select pg_catalog.set_config(
  'atlas.test.admin_opportunity_key',
  public.general_sales_opportunity_key(
    'b1100000-0000-4000-8000-000000000001',
    'b1900000-0000-4000-8000-000000000011',
    'b1200000-0000-4000-8000-000000000011'
  ), true
);
select pg_catalog.set_config(
  'atlas.test.admin_proposal_key',
  public.general_sales_opportunity_key(
    'b1100000-0000-4000-8000-000000000001',
    'b1900000-0000-4000-8000-000000000012',
    'b1200000-0000-4000-8000-000000000011'
  ), true
);

set local request.jwt.claim.role = 'authenticated';
set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000001';
set local role authenticated;

select is((select pg_catalog.count(*)
  from public.get_managed_sales_opportunity_portfolio(100)
  where item_key is not null), 2::bigint,
  'manager receives active Opportunity attention only from evaluable Clients');
select is((select evaluated_relationship_count
  from public.get_managed_sales_opportunity_portfolio(100) limit 1), 2,
  'all current delegated Sales relationships are evaluated');
select is((select evaluated_opportunity_count
  from public.get_managed_sales_opportunity_portfolio(100) limit 1), 3,
  'all role-visible active Opportunities are counted, including invalid timezone work');
select is((select is_applicable
  from public.get_managed_sales_opportunity_portfolio(100) limit 1), true,
  'current delegated Sales authority makes the queue applicable');
select is((select evaluation_complete
  from public.get_managed_sales_opportunity_portfolio(100) limit 1), false,
  'an unconfirmed Client timezone prevents a complete claim');
select is((select correlation_code
  from public.get_managed_sales_opportunity_portfolio(100)
  where opportunity_title = 'Converted Growth'), 'converted_lead'::text,
  'exact conversion lineage is projected without exposing its identifier');
select is((select queue_code
  from public.get_managed_sales_opportunity_portfolio(100)
  where opportunity_title = 'Converted Growth'), 'human_action_required'::text,
  'New Opportunity next action is human attention');
select is((select queue_code
  from public.get_managed_sales_opportunity_portfolio(100)
  where opportunity_title = 'North Proposal'), 'sales_action_required'::text,
  'Proposal next action is Sales attention');
select is((select primary_service_name
  from public.get_managed_sales_opportunity_portfolio(100)
  where opportunity_title = 'Converted Growth'), 'Growth Service'::text,
  'safe primary Service context is projected');
select is_empty($$select 1 from public.get_managed_sales_opportunity_portfolio(100)
  where opportunity_title in ('Closed History','Pending Decision')$$,
  'terminal history and invalid-timezone work do not become active cards');
select ok((select pg_catalog.bool_and(item_key ~ '^msp1_[0-9a-f]{64}$')
  from public.get_managed_sales_opportunity_portfolio(100)
  where item_key is not null), 'every destination is opaque');
select is((select pg_catalog.count(*)
  from public.get_managed_lead_portfolio(100)
  where item_key is not null and business_name = 'Converted Dental')
  + (select pg_catalog.count(*)
  from public.get_managed_sales_opportunity_portfolio(100)
  where item_key is not null and correlation_code = 'converted_lead'), 1::bigint,
  'converted Lead and exact Opportunity produce one attention item');
select ok((select pg_catalog.bool_and(
    pg_catalog.row_to_json(portfolio)::text not like '%990000%'
    and pg_catalog.row_to_json(portfolio)::text not like '%b1900000%'
  ) from public.get_managed_sales_opportunity_portfolio(100) as portfolio),
  'portfolio rows contain neither estimated value nor raw record identifiers');
select is((select is_truncated
  from public.get_managed_sales_opportunity_portfolio(1) limit 1), true,
  'bounded Opportunity attention reports truncation');
select is((select evaluation_complete
  from public.get_managed_sales_opportunity_portfolio(1) limit 1), false,
  'truncated Opportunity attention is never complete');
select throws_ok(
  $$select * from public.get_managed_sales_opportunity_portfolio(0)$$,
  '22023', 'MANAGED_SALES_PORTFOLIO_INVALID_INPUT',
  'invalid bounds fail safely'
);
select throws_ok(
  $$select * from public.enter_managed_sales_opportunity_portfolio_item('msp1_forged')$$,
  '42501', 'MANAGED_SALES_OPPORTUNITY_ITEM_UNAVAILABLE',
  'forged focused destination fails closed'
);
reset role;

set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000002';
set local role authenticated;
select is((select pg_catalog.count(*)
  from public.get_managed_sales_opportunity_portfolio(100)
  where item_key is not null), 1::bigint,
  'Salesperson sees only the Opportunity assigned to their delegation');
select is((select opportunity_title
  from public.get_managed_sales_opportunity_portfolio(100)
  where item_key is not null), 'Converted Growth'::text,
  'Salesperson cannot infer another owner Opportunity');
select is((select evaluation_complete
  from public.get_managed_sales_opportunity_portfolio(100) limit 1), true,
  'Salesperson own complete Client window is healthy');
select isnt((select item_key
  from public.get_managed_sales_opportunity_portfolio(100)
  where item_key is not null),
  pg_catalog.current_setting('atlas.test.admin_opportunity_key'),
  'the same Opportunity has a different actor-bound destination');
select throws_ok(pg_catalog.format(
  $sql$select * from public.enter_managed_sales_opportunity_portfolio_item(%L)$sql$,
  pg_catalog.current_setting('atlas.test.admin_opportunity_key')
), '42501', 'MANAGED_SALES_OPPORTUNITY_ITEM_UNAVAILABLE',
  'another actor cannot reuse an opaque destination');
reset role;
select is((select active_organization_id from public.profiles
  where id = 'b1100000-0000-4000-8000-000000000002'),
  'b1200000-0000-4000-8000-000000000001'::uuid,
  'failed actor-bound entry does not switch selected Organization');

set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000003';
set local role authenticated;
select ok((select item_key is null
    and not is_applicable
    and evaluated_relationship_count = 0
    and evaluated_opportunity_count = 0
    and not is_truncated
    and evaluation_complete
  from public.get_managed_sales_opportunity_portfolio(100) limit 1),
  'operator without Sales scope receives an explicit non-applicable sentinel');
select is((select pg_catalog.row_to_json(portfolio)::text
  from public.get_managed_sales_opportunity_portfolio(100) as portfolio limit 1)
  like '%990000%', false,
  'non-applicable result cannot leak commercial value');
reset role;

update public.profiles
set active_organization_id = 'b1200000-0000-4000-8000-000000000013',
    active_managed_service_assignment_id = 'b1500000-0000-4000-8000-000000000014'
where id = 'b1100000-0000-4000-8000-000000000003';
set local role authenticated;
select throws_ok($$select * from public.get_general_sales_client_opportunities(
  'b1200000-0000-4000-8000-000000000013',
  'b1600000-0000-4000-8000-000000000014', 100)$$,
  '42501', 'NOT_AUTHORIZED',
  'current managed assignment without Sales scope is denied Client Opportunities');
reset role;
update public.profiles
set active_organization_id = 'b1200000-0000-4000-8000-000000000001',
    active_managed_service_assignment_id = null
where id = 'b1100000-0000-4000-8000-000000000003';

set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000004';
set local role authenticated;
select throws_ok(
  $$select * from public.get_managed_sales_opportunity_portfolio(100)$$,
  '42501', 'NOT_AUTHORIZED',
  'direct Client actor cannot inspect provider portfolio applicability'
);
select is((select pg_catalog.count(*)
  from public.get_general_sales_client_opportunities(
    'b1200000-0000-4000-8000-000000000011',
    'b1600000-0000-4000-8000-000000000011', 100)
  where opportunity_key is not null), 2::bigint,
  'direct Client Owner sees exact-Client active and terminal Opportunities');
select is((select estimated_value_cents
  from public.get_general_sales_client_opportunities(
    'b1200000-0000-4000-8000-000000000011',
    'b1600000-0000-4000-8000-000000000011', 100)
  where title = 'North Proposal'), '250000'::text,
  'direct Client Owner receives authorized estimated value');
select is((select can_view_value
  from public.get_general_sales_client_opportunities(
    'b1200000-0000-4000-8000-000000000011',
    'b1600000-0000-4000-8000-000000000011', 100) limit 1), true,
  'direct Owner value capability is explicit');
select ok((select opportunity_key is null
    and evaluated_opportunity_count = 0 and evaluation_complete
  from public.get_general_sales_client_opportunities(
    'b1200000-0000-4000-8000-000000000011',
    'b1600000-0000-4000-8000-000000000012', 100) limit 1),
  'exact same-Organization Client with no Opportunities returns a complete sentinel');
select throws_ok($$select * from public.get_general_sales_client_opportunities(
  'b1200000-0000-4000-8000-000000000011',
  'b1600000-0000-4000-8000-000000000013', 100)$$,
  '42501', 'NOT_AUTHORIZED',
  'foreign-Organization Client identity cannot be used for name-like matching');
reset role;

set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000001';
set local role authenticated;
select results_eq(pg_catalog.format(
  $sql$select item_key, destination_kind
    from public.enter_managed_sales_opportunity_portfolio_item(%L)$sql$,
  pg_catalog.current_setting('atlas.test.admin_opportunity_key')
), pg_catalog.format(
  $sql$select %L::text, 'general_sales_opportunity'::text$sql$,
  pg_catalog.current_setting('atlas.test.admin_opportunity_key')
), 'current opaque attention selects its focused Opportunity destination');
reset role;
select is((select active_organization_id from public.profiles
  where id = 'b1100000-0000-4000-8000-000000000001'),
  'b1200000-0000-4000-8000-000000000011'::uuid,
  'focused entry selects the exact managed Client');
select is((select active_managed_service_assignment_id from public.profiles
  where id = 'b1100000-0000-4000-8000-000000000001'),
  'b1500000-0000-4000-8000-000000000011'::uuid,
  'focused entry preserves the exact delegated assignment');

select pg_catalog.set_config(
  'atlas.test.admin_owner_key',
  public.general_sales_owner_key(
    'b1100000-0000-4000-8000-000000000001',
    'b1500000-0000-4000-8000-000000000013',
    'b1400000-0000-4000-8000-000000000011', true
  ), true
);
select pg_catalog.set_config(
  'atlas.test.admin_primary_service_key',
  public.general_sales_service_key(
    'b1100000-0000-4000-8000-000000000001',
    'b1700000-0000-4000-8000-000000000011',
    'b1200000-0000-4000-8000-000000000011'
  ), true
);
select pg_catalog.set_config(
  'atlas.test.admin_additional_service_key',
  public.general_sales_service_key(
    'b1100000-0000-4000-8000-000000000001',
    'b1700000-0000-4000-8000-000000000012',
    'b1200000-0000-4000-8000-000000000011'
  ), true
);

set local role authenticated;
select is((select pg_catalog.count(*)
  from public.get_general_sales_client_opportunities(
    'b1200000-0000-4000-8000-000000000011',
    'b1600000-0000-4000-8000-000000000011', 100)
  where opportunity_key is not null), 2::bigint,
  'current delegated Sales Administrator sees exact Client Opportunities');
select is((select estimated_value_cents
  from public.get_general_sales_client_opportunities(
    'b1200000-0000-4000-8000-000000000011',
    'b1600000-0000-4000-8000-000000000011', 100)
  where title = 'North Proposal'), '250000'::text,
  'delegated Sales Manager-class authority receives projected estimated value');
select ok((select party_kind = 'prospect'
    and owner_key ~ '^msp1_[0-9a-f]{64}$'
    and primary_service_key ~ '^msp1_[0-9a-f]{64}$'
    and source_lead_key ~ '^msp1_[0-9a-f]{64}$'
    and source_lead_label = 'Converted Dental'
    and valid_transitions = array['qualified','lost']::text[]
    and can_view_value
    and estimated_value_cents = '990000'
  from public.get_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011',
    pg_catalog.current_setting('atlas.test.admin_opportunity_key')
  ) limit 1),
  'focused detail returns safe opaque owner, Service, and converted Lead context');
select ok((select local_due_on is not null and urgency_code = 'overdue'
    and blockers = array[]::text[] and evaluation_complete
  from public.get_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011',
    pg_catalog.current_setting('atlas.test.admin_opportunity_key')
  ) limit 1),
  'focused detail reports complete local due and blocker context');
select is((select opportunity_version
  from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011',
    pg_catalog.current_setting('atlas.test.admin_opportunity_key'),
    'b1a00000-0000-4000-8000-000000000001', 1,
    pg_catalog.current_setting('atlas.test.admin_owner_key'),
    'Prepare discovery brief', now() + interval '2 days',
    pg_catalog.current_setting('atlas.test.admin_primary_service_key'),
    array[pg_catalog.current_setting('atlas.test.admin_additional_service_key')],
    '1000000', 'usd'
  )), 2::bigint,
  'same-stage detail update advances only the Opportunity version');
select is((select replayed
  from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011',
    pg_catalog.current_setting('atlas.test.admin_opportunity_key'),
    'b1a00000-0000-4000-8000-000000000001', 1,
    pg_catalog.current_setting('atlas.test.admin_owner_key'),
    'Prepare discovery brief', now() + interval '2 days',
    pg_catalog.current_setting('atlas.test.admin_primary_service_key'),
    array[pg_catalog.current_setting('atlas.test.admin_additional_service_key')],
    '1000000', 'USD'
  )), true,
  'exact normalized detail update replay returns established evidence');
select throws_ok(pg_catalog.format($sql$
  select * from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011', %L,
    'b1a00000-0000-4000-8000-000000000001', 1, %L,
    'Changed action', now() + interval '2 days', %L, array[%L],
    '1000000', 'USD')$sql$,
  pg_catalog.current_setting('atlas.test.admin_opportunity_key'),
  pg_catalog.current_setting('atlas.test.admin_owner_key'),
  pg_catalog.current_setting('atlas.test.admin_primary_service_key'),
  pg_catalog.current_setting('atlas.test.admin_additional_service_key')),
  '23505', 'GENERAL_SALES_OPERATION_CONFLICT',
  'changed detail replay conflicts without residue');
select throws_ok(pg_catalog.format($sql$
  select * from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011', %L,
    'b1a00000-0000-4000-8000-000000000002', 1, %L,
    'Stale action', now() + interval '2 days', %L, array[]::text[],
    '1000000', 'USD')$sql$,
  pg_catalog.current_setting('atlas.test.admin_opportunity_key'),
  pg_catalog.current_setting('atlas.test.admin_owner_key'),
  pg_catalog.current_setting('atlas.test.admin_primary_service_key')),
  '40001', 'GENERAL_SALES_STALE_VERSION',
  'new detail operation with stale version is rejected');
select throws_ok(pg_catalog.format($sql$
  select * from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011', %L,
    'b1a00000-0000-4000-8000-000000000003', 2, %L,
    'Invalid service', now() + interval '2 days',
    'msp1_0000000000000000000000000000000000000000000000000000000000000000',
    array[]::text[], '1000000', 'USD')$sql$,
  pg_catalog.current_setting('atlas.test.admin_opportunity_key'),
  pg_catalog.current_setting('atlas.test.admin_owner_key')),
  '42501', 'NOT_AUTHORIZED',
  'forged Service key fails closed before detail mutation');
select ok((select stage = 'new'
    and next_action = 'Prepare discovery brief'
    and additional_service_keys = array[
      pg_catalog.current_setting('atlas.test.admin_additional_service_key')
    ]::text[]
    and estimated_value_cents = '1000000'
    and event_owner_key ~ '^msp1_[0-9a-f]{64}$'
    and event_primary_service_key ~ '^msp1_[0-9a-f]{64}$'
    and pg_catalog.cardinality(event_service_keys) = 2
    and event_estimated_value_cents = '1000000'
    and history_count = 1
  from public.get_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011',
    pg_catalog.current_setting('atlas.test.admin_opportunity_key')
  ) limit 1),
  'focused detail and immutable history expose the exact safe update snapshot');
reset role;
select is((select pg_catalog.count(*)
  from public.general_sales_opportunity_events
  where opportunity_id = 'b1900000-0000-4000-8000-000000000011'), 1::bigint,
  'replay, conflict, stale, and invalid Service attempts append one event total');
select is((select pg_catalog.count(*)
  from public.general_sales_opportunity_service_interests
  where opportunity_id = 'b1900000-0000-4000-8000-000000000011'), 2::bigint,
  'detail update atomically replaces the exact Service interest set');

insert into public.general_sales_opportunities(
  id, organization_id, title, source_type, client_id, prospect_name,
  owner_membership_id, owner_assignment_id, owner_relationship_id,
  owner_provider_organization_id, created_by_membership_id,
  created_by_assignment_id, created_by_relationship_id,
  created_by_provider_organization_id, stage, next_action,
  next_action_due_at, estimated_value_cents, currency
) values (
  'b1900000-0000-4000-8000-000000000015',
  'b1200000-0000-4000-8000-000000000011',
  'Assigned Client Opportunity', 'manual',
  'b1600000-0000-4000-8000-000000000011', null,
  null, 'b1500000-0000-4000-8000-000000000013',
  'b1400000-0000-4000-8000-000000000011',
  'b1200000-0000-4000-8000-000000000001',
  'b1310000-0000-4000-8000-000000000011',
  'b1500000-0000-4000-8000-000000000011',
  'b1400000-0000-4000-8000-000000000011',
  'b1200000-0000-4000-8000-000000000001',
  'qualified', 'Prepare assigned proposal', now() + interval '4 days',
  777000, 'USD'
);

select pg_catalog.set_config(
  'atlas.test.sales_opportunity_key',
  public.general_sales_opportunity_key(
    'b1100000-0000-4000-8000-000000000002',
    'b1900000-0000-4000-8000-000000000011',
    'b1200000-0000-4000-8000-000000000011'
  ), true
);
select pg_catalog.set_config(
  'atlas.test.sales_owner_key',
  public.general_sales_owner_key(
    'b1100000-0000-4000-8000-000000000002',
    'b1500000-0000-4000-8000-000000000013',
    'b1400000-0000-4000-8000-000000000011', true
  ), true
);
select pg_catalog.set_config(
  'atlas.test.sales_primary_service_key',
  public.general_sales_service_key(
    'b1100000-0000-4000-8000-000000000002',
    'b1700000-0000-4000-8000-000000000011',
    'b1200000-0000-4000-8000-000000000011'
  ), true
);
update public.profiles
set active_organization_id = 'b1200000-0000-4000-8000-000000000011',
    active_managed_service_assignment_id = 'b1500000-0000-4000-8000-000000000013'
where id = 'b1100000-0000-4000-8000-000000000002';
set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000002';
set local role authenticated;
select ok((select pg_catalog.count(*) = 1
    and pg_catalog.bool_and(not can_view_value)
    and pg_catalog.bool_and(estimated_value_cents is null and currency is null)
  from public.get_general_sales_client_opportunities(
    'b1200000-0000-4000-8000-000000000011',
    'b1600000-0000-4000-8000-000000000011', 100)
  where opportunity_key is not null),
  'delegated Salesperson sees only assigned exact-Client work with value redacted');
select ok((select not can_view_value
    and estimated_value_cents is null and currency is null
    and event_estimated_value_cents is null and event_currency is null
  from public.get_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011',
    pg_catalog.current_setting('atlas.test.sales_opportunity_key')
  ) limit 1),
  'delegated Salesperson focused detail redacts current and historical value');
select throws_ok(pg_catalog.format($sql$
  select * from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011', %L,
    'b1a00000-0000-4000-8000-000000000004', 2, %L,
    'Attempt value change', now() + interval '3 days', %L,
    array[]::text[], '2000000', 'USD')$sql$,
  pg_catalog.current_setting('atlas.test.sales_opportunity_key'),
  pg_catalog.current_setting('atlas.test.sales_owner_key'),
  pg_catalog.current_setting('atlas.test.sales_primary_service_key')),
  '42501', 'NOT_AUTHORIZED',
  'Salesperson cannot supply estimated value through focused update');
select is((select opportunity_version
  from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011',
    pg_catalog.current_setting('atlas.test.sales_opportunity_key'),
    'b1a00000-0000-4000-8000-000000000005', 2,
    pg_catalog.current_setting('atlas.test.sales_owner_key'),
    'Confirm discovery date', now() + interval '3 days',
    pg_catalog.current_setting('atlas.test.sales_primary_service_key'),
    array[]::text[], null, null
  )), 3::bigint,
  'Salesperson may update assigned action and Services without value access');
reset role;
select is((select estimated_value_cents
  from public.general_sales_opportunities
  where id = 'b1900000-0000-4000-8000-000000000011'), 1000000::bigint,
  'Salesperson detail update preserves hidden estimated value exactly');
update public.profiles
set active_organization_id = 'b1200000-0000-4000-8000-000000000001',
    active_managed_service_assignment_id = null
where id = 'b1100000-0000-4000-8000-000000000002';
set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000001';

update public.profiles
set active_organization_id = 'b1200000-0000-4000-8000-000000000001',
    active_managed_service_assignment_id = null
where id = 'b1100000-0000-4000-8000-000000000001';
select pg_catalog.set_config('atlas.general_sales_mutation', 'allowed', true);
update public.general_sales_opportunities
set stage = 'lost', next_action = null, next_action_due_at = null,
    version = version + 1, updated_at = pg_catalog.transaction_timestamp()
where id = 'b1900000-0000-4000-8000-000000000012';
select pg_catalog.set_config('atlas.general_sales_mutation', '', true);

select pg_catalog.set_config(
  'atlas.test.client_terminal_key',
  public.general_sales_opportunity_key(
    'b1100000-0000-4000-8000-000000000004',
    'b1900000-0000-4000-8000-000000000012',
    'b1200000-0000-4000-8000-000000000011'
  ), true
);
select pg_catalog.set_config(
  'atlas.test.client_owner_key',
  public.general_sales_owner_key(
    'b1100000-0000-4000-8000-000000000004',
    'b1300000-0000-4000-8000-000000000004',
    'b1200000-0000-4000-8000-000000000011', false
  ), true
);
set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000004';
set local role authenticated;
select ok((select valid_transitions = array[]::text[]
    and blockers @> array['terminal']::text[]
  from public.get_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011',
    pg_catalog.current_setting('atlas.test.client_terminal_key')
  ) limit 1),
  'terminal focused detail exposes no valid transition and an explicit blocker');
select throws_ok(pg_catalog.format($sql$
  select * from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011', %L,
    'b1a00000-0000-4000-8000-000000000006', 2, %L,
    'Cannot reopen', now(), null, array[]::text[], null, null)$sql$,
  pg_catalog.current_setting('atlas.test.client_terminal_key'),
  pg_catalog.current_setting('atlas.test.client_owner_key')),
  '55000', 'GENERAL_SALES_INVALID_TRANSITION',
  'terminal Opportunity rejects same-stage detail mutation');
reset role;

set local request.jwt.claim.sub = 'b1100000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok(pg_catalog.format(
  $sql$select * from public.enter_managed_sales_opportunity_portfolio_item(%L)$sql$,
  pg_catalog.current_setting('atlas.test.admin_proposal_key')
), '42501', 'MANAGED_SALES_OPPORTUNITY_ITEM_UNAVAILABLE',
  'terminalized Opportunity makes its former action destination stale');
reset role;
select is((select active_organization_id from public.profiles
  where id = 'b1100000-0000-4000-8000-000000000001'),
  'b1200000-0000-4000-8000-000000000001'::uuid,
  'stale action denial leaves provider context unchanged');

update public.managed_service_operator_assignments
set status = 'revoked', revoked_at = pg_catalog.transaction_timestamp(),
    version = version + 1
where id = 'b1500000-0000-4000-8000-000000000013';
set local role authenticated;
select is((select evaluated_opportunity_count
  from public.get_managed_sales_opportunity_portfolio(100) limit 1), 3,
  'stranded active Opportunity remains in the evaluated count');
select is((select evaluation_complete
  from public.get_managed_sales_opportunity_portfolio(100) limit 1), false,
  'revoked current owner prevents a complete Opportunity claim');
select is_empty($$select 1
  from public.get_managed_sales_opportunity_portfolio(100)
  where opportunity_title = 'Converted Growth'$$,
  'revoked owner is never projected as current work');
select throws_ok(pg_catalog.format(
  $sql$select * from public.enter_managed_sales_opportunity_portfolio_item(%L)$sql$,
  pg_catalog.current_setting('atlas.test.admin_opportunity_key')
), '42501', 'MANAGED_SALES_OPPORTUNITY_ITEM_UNAVAILABLE',
  'revoked owner makes focused Opportunity entry unavailable');
reset role;

update public.profiles
set active_organization_id = 'b1200000-0000-4000-8000-000000000011',
    active_managed_service_assignment_id = 'b1500000-0000-4000-8000-000000000011'
where id = 'b1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select evaluation_complete
  from public.get_general_sales_client_opportunities(
    'b1200000-0000-4000-8000-000000000011',
    'b1600000-0000-4000-8000-000000000011', 100) limit 1), false,
  'Client 360 completeness fails closed when an active owner is revoked');
reset role;
update public.managed_service_operator_assignments
set status = 'revoked', revoked_at = pg_catalog.transaction_timestamp(),
    version = version + 1
where id = 'b1500000-0000-4000-8000-000000000011';
set local role authenticated;
select throws_ok($$select * from public.get_general_sales_client_opportunities(
  'b1200000-0000-4000-8000-000000000011',
  'b1600000-0000-4000-8000-000000000011', 100)$$,
  '42501', 'NOT_AUTHORIZED',
  'revoked delegated Sales assignment immediately denies Client Opportunities');
select throws_ok(pg_catalog.format($sql$
  select * from public.update_general_sales_opportunity_detail(
    'b1200000-0000-4000-8000-000000000011', %L,
    'b1a00000-0000-4000-8000-000000000007', 3, %L,
    'Revoked update', now(), null, array[]::text[], null, null)$sql$,
  pg_catalog.current_setting('atlas.test.admin_opportunity_key'),
  pg_catalog.current_setting('atlas.test.admin_owner_key')),
  '42501', 'NOT_AUTHORIZED',
  'revoked delegated Sales authority denies focused detail mutation');
reset role;

select * from finish();
rollback;

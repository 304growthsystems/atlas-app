begin;
select plan(41);

select has_table('public', 'general_sales_won_client_linkages',
  'Won Client linkage evidence exists');
select has_function('public', 'get_general_sales_won_client_review',
  array['uuid', 'text', 'integer'], 'review RPC exists');
select has_function('public', 'win_general_sales_opportunity',
  array['uuid', 'text', 'uuid', 'bigint', 'text', 'text', 'text', 'boolean'],
  'atomic Won RPC exists');
select has_trigger('public', 'general_sales_won_client_linkages',
  'general_sales_won_linkages_reject_mutation', 'linkage evidence is immutable');
select is((
  select pg_catalog.count(*)
  from information_schema.table_privileges
  where table_schema = 'public'
    and table_name = 'general_sales_won_client_linkages'
    and grantee in ('anon', 'authenticated', 'service_role')
), 0::bigint, 'application roles have no raw linkage-table privileges');

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('d1100000-0000-4000-8000-000000000001','won-owner@test.invalid','x','{}',now(),now()),
  ('d1100000-0000-4000-8000-000000000002','won-salesperson@test.invalid','x','{}',now(),now()),
  ('d1100000-0000-4000-8000-000000000003','won-foreign@test.invalid','x','{}',now(),now()),
  ('d1100000-0000-4000-8000-000000000004','won-managed@test.invalid','x','{}',now(),now()),
  ('d1100000-0000-4000-8000-000000000005','won-managed-noscope@test.invalid','x','{}',now(),now()),
  ('d1100000-0000-4000-8000-000000000006','won-stale-owner@test.invalid','x','{}',now(),now());

insert into public.organizations(
  id, name, default_currency, timezone, timezone_confirmed, status
) values
  ('d1200000-0000-4000-8000-000000000001','Won Client Organization','USD','America/New_York',true,'active'),
  ('d1200000-0000-4000-8000-000000000002','Won Foreign Organization','CAD','America/Toronto',true,'active'),
  ('d1200000-0000-4000-8000-000000000003','Won Managed Provider','USD','America/New_York',true,'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('d1300000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000001','owner','active'),
  ('d1300000-0000-4000-8000-000000000002','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000002','salesperson','active'),
  ('d1300000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000002','d1100000-0000-4000-8000-000000000003','owner','active'),
  ('d1300000-0000-4000-8000-000000000004','d1200000-0000-4000-8000-000000000003','d1100000-0000-4000-8000-000000000004','owner','active'),
  ('d1300000-0000-4000-8000-000000000005','d1200000-0000-4000-8000-000000000003','d1100000-0000-4000-8000-000000000005','owner','active'),
  ('d1300000-0000-4000-8000-000000000006','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000006','salesperson','active'),
  ('d1310000-0000-4000-8000-000000000004','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000004','administrator','archived'),
  ('d1310000-0000-4000-8000-000000000005','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000005','administrator','archived');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) select id, split_part(email, '@', 1), email,
  case when id = 'd1100000-0000-4000-8000-000000000003'::uuid
    then 'd1200000-0000-4000-8000-000000000002'::uuid
    else 'd1200000-0000-4000-8000-000000000001'::uuid end,
  'active'
from auth.users where id::text like 'd1100000-%';

insert into public.managed_service_relationships(
  id, provider_organization_id, client_organization_id, scopes, status
) values (
  'd1400000-0000-4000-8000-000000000001',
  'd1200000-0000-4000-8000-000000000003',
  'd1200000-0000-4000-8000-000000000001',
  array['client_core','sales']::public.managed_service_scope[], 'active'
);
insert into public.managed_service_operator_assignments(
  id, relationship_id, provider_organization_id, client_organization_id,
  operator_user_id, provider_membership_id, execution_membership_id,
  effective_role, scopes, status
) values
  ('d1500000-0000-4000-8000-000000000004','d1400000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000004','d1300000-0000-4000-8000-000000000004','d1310000-0000-4000-8000-000000000004','administrator',array['client_core','sales']::public.managed_service_scope[],'active'),
  ('d1500000-0000-4000-8000-000000000005','d1400000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000005','d1300000-0000-4000-8000-000000000005','d1310000-0000-4000-8000-000000000005','administrator',array['sales']::public.managed_service_scope[],'active');
update public.profiles set active_managed_service_assignment_id = case id
  when 'd1100000-0000-4000-8000-000000000004'::uuid then 'd1500000-0000-4000-8000-000000000004'::uuid
  when 'd1100000-0000-4000-8000-000000000005'::uuid then 'd1500000-0000-4000-8000-000000000005'::uuid end
where id in ('d1100000-0000-4000-8000-000000000004','d1100000-0000-4000-8000-000000000005');

insert into public.clients(id, organization_id, name, normalized_name, status) values
  ('d1600000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001','Exact Prospect','exact prospect','active'),
  ('d1600000-0000-4000-8000-000000000002','d1200000-0000-4000-8000-000000000001','Contact Candidate','contact candidate','active'),
  ('d1600000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000001','Inactive Candidate','inactive candidate','archived'),
  ('d1600000-0000-4000-8000-000000000004','d1200000-0000-4000-8000-000000000002','Foreign Candidate','foreign candidate','active');
insert into public.advertiser_contacts(
  id, organization_id, client_id, advertiser_id, name, email, phone,
  is_primary, status
) values (
  'd1610000-0000-4000-8000-000000000002',
  'd1200000-0000-4000-8000-000000000001',
  'd1600000-0000-4000-8000-000000000002', null,
  'Existing Contact', 'shared@test.invalid', '+1 (304) 555-0199', true, 'active'
);
insert into public.service_definitions(
  id, organization_id, code, name, status
) values
  ('d1700000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001','active_service','Active Service','active'),
  ('d1700000-0000-4000-8000-000000000002','d1200000-0000-4000-8000-000000000001','retired_service','Retired Service','retired');

insert into public.managed_leads(
  id, organization_id, provider_organization_id, managed_relationship_id,
  created_by_assignment_id, assigned_assignment_id, business_name,
  contact_name, contact_email, contact_phone, source_label, stage,
  next_follow_up_on
) values (
  'd1800000-0000-4000-8000-000000000001',
  'd1200000-0000-4000-8000-000000000001',
  'd1200000-0000-4000-8000-000000000003',
  'd1400000-0000-4000-8000-000000000001',
  'd1500000-0000-4000-8000-000000000004',
  'd1500000-0000-4000-8000-000000000004',
  'Managed Prospect', 'Managed Contact', 'shared@test.invalid',
  '+1 304 555 0199', 'Referral', 'converted', null
);

insert into public.general_sales_opportunities(
  id, organization_id, title, source_type, source_managed_lead_id,
  client_id, prospect_name, owner_membership_id, owner_assignment_id,
  owner_relationship_id, owner_provider_organization_id,
  created_by_membership_id, created_by_assignment_id,
  created_by_relationship_id, created_by_provider_organization_id,
  stage, next_action, next_action_due_at, estimated_value_cents, currency
) values
  ('d1900000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001','Exact Existing Sale','manual',null,'d1600000-0000-4000-8000-000000000001',null,'d1300000-0000-4000-8000-000000000001',null,null,null,'d1300000-0000-4000-8000-000000000001',null,null,null,'decision','Choose customer',now(),100000,'USD'),
  ('d1900000-0000-4000-8000-000000000002','d1200000-0000-4000-8000-000000000001','No Match Sale','manual',null,null,'No Match Prospect','d1300000-0000-4000-8000-000000000001',null,null,null,'d1300000-0000-4000-8000-000000000001',null,null,null,'decision','Choose customer',now(),null,null),
  ('d1900000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000001','Managed New Sale','managed_lead','d1800000-0000-4000-8000-000000000001',null,'Managed Prospect',null,'d1500000-0000-4000-8000-000000000004','d1400000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000003','d1310000-0000-4000-8000-000000000004','d1500000-0000-4000-8000-000000000004','d1400000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000003','decision','Choose customer',now(),200000,'USD'),
  ('d1900000-0000-4000-8000-000000000004','d1200000-0000-4000-8000-000000000001','Stale Owner Sale','manual',null,null,'Stale Owner Prospect','d1300000-0000-4000-8000-000000000006',null,null,null,'d1300000-0000-4000-8000-000000000001',null,null,null,'decision','Choose customer',now(),null,null),
  ('d1900000-0000-4000-8000-000000000005','d1200000-0000-4000-8000-000000000001','Stale Service Sale','manual',null,null,'Stale Service Prospect','d1300000-0000-4000-8000-000000000001',null,null,null,'d1300000-0000-4000-8000-000000000001',null,null,null,'decision','Choose customer',now(),null,null),
  ('d1900000-0000-4000-8000-000000000006','d1200000-0000-4000-8000-000000000001','Salesperson Sale','manual',null,null,'Salesperson Prospect','d1300000-0000-4000-8000-000000000002',null,null,null,'d1300000-0000-4000-8000-000000000002',null,null,null,'decision','Choose customer',now(),null,null),
  ('d1900000-0000-4000-8000-000000000007','d1200000-0000-4000-8000-000000000001','Managed No Core Sale','manual',null,null,'Managed No Core Prospect',null,'d1500000-0000-4000-8000-000000000005','d1400000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000003','d1310000-0000-4000-8000-000000000005','d1500000-0000-4000-8000-000000000005','d1400000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000003','decision','Choose customer',now(),null,null);
insert into public.general_sales_opportunity_service_interests(
  organization_id, opportunity_id, service_definition_id, is_primary
) values (
  'd1200000-0000-4000-8000-000000000001',
  'd1900000-0000-4000-8000-000000000005',
  'd1700000-0000-4000-8000-000000000002', true
);

select pg_catalog.set_config('atlas.exact_opportunity_key',
  public.general_sales_opportunity_key('d1100000-0000-4000-8000-000000000001','d1900000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.no_match_opportunity_key',
  public.general_sales_opportunity_key('d1100000-0000-4000-8000-000000000001','d1900000-0000-4000-8000-000000000002','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.exact_client_key',
  public.general_sales_client_key('d1100000-0000-4000-8000-000000000001','d1600000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.foreign_client_key',
  public.general_sales_client_key('d1100000-0000-4000-8000-000000000001','d1600000-0000-4000-8000-000000000004','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.inactive_client_key',
  public.general_sales_client_key('d1100000-0000-4000-8000-000000000001','d1600000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.owner_key',
  public.general_sales_owner_key('d1100000-0000-4000-8000-000000000001','d1300000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001',false), true);
select pg_catalog.set_config('atlas.stale_owner_opportunity_key',
  public.general_sales_opportunity_key('d1100000-0000-4000-8000-000000000001','d1900000-0000-4000-8000-000000000004','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.stale_service_opportunity_key',
  public.general_sales_opportunity_key('d1100000-0000-4000-8000-000000000001','d1900000-0000-4000-8000-000000000005','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.salesperson_opportunity_key',
  public.general_sales_opportunity_key('d1100000-0000-4000-8000-000000000002','d1900000-0000-4000-8000-000000000006','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.wrong_org_opportunity_key',
  public.general_sales_opportunity_key('d1100000-0000-4000-8000-000000000003','d1900000-0000-4000-8000-000000000002','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.managed_no_core_opportunity_key',
  public.general_sales_opportunity_key('d1100000-0000-4000-8000-000000000005','d1900000-0000-4000-8000-000000000007','d1200000-0000-4000-8000-000000000001'), true);
select pg_catalog.set_config('atlas.managed_opportunity_key',
  public.general_sales_opportunity_key('d1100000-0000-4000-8000-000000000004','d1900000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000001'), true);

set local request.jwt.claim.sub = 'd1100000-0000-4000-8000-000000000001';
set local role authenticated;
select results_eq(
  $$select client_name, is_exact_name_match, candidate_count,
      exact_match_count, is_truncated, evaluation_complete
    from public.get_general_sales_won_client_review(
      'd1200000-0000-4000-8000-000000000001',
      current_setting('atlas.exact_opportunity_key'), 200)$$,
  $$values ('Exact Prospect'::text, true, 1, 1, false, true)$$,
  'review returns one exact authorized Client warning');
select results_eq(
  $$select client_key, client_name, is_exact_name_match, candidate_count,
      exact_match_count, is_truncated, evaluation_complete
    from public.get_general_sales_won_client_review(
      'd1200000-0000-4000-8000-000000000001',
      current_setting('atlas.no_match_opportunity_key'), 200)$$,
  $$values (null::text, null::text, null::boolean, 0, 0, false, true)$$,
  'review emits one complete sentinel row when no candidates exist');
select throws_ok(pg_catalog.format($q$select * from public.update_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000001', 1, 'won', null, null, %L)$q$,
  current_setting('atlas.exact_opportunity_key'), current_setting('atlas.owner_key')),
  '55000', 'GENERAL_SALES_EXPLICIT_CLIENT_LINK_REQUIRED',
  'generic stage command cannot bypass explicit Client linkage');
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000002', 1, 'existing_client', %L,
  null, false)$q$, current_setting('atlas.exact_opportunity_key'),
  current_setting('atlas.foreign_client_key')),
  '42501', 'NOT_AUTHORIZED', 'foreign Client locator fails closed');
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000003', 1, 'existing_client', %L,
  null, false)$q$, current_setting('atlas.exact_opportunity_key'),
  current_setting('atlas.inactive_client_key')),
  '42501', 'NOT_AUTHORIZED', 'inactive Client locator fails closed');
select results_eq(pg_catalog.format($q$select opportunity_stage::text,
    opportunity_version, replayed
  from public.win_general_sales_opportunity(
    'd1200000-0000-4000-8000-000000000001', %L,
    'd1a00000-0000-4000-8000-000000000004', 1,
    'existing_client', %L, null, false)$q$,
  current_setting('atlas.exact_opportunity_key'), current_setting('atlas.exact_client_key')),
  $$values ('won'::text, 2::bigint, false)$$,
  'explicit existing Client choice atomically closes Won');
reset role;
select is((select client_id from public.general_sales_opportunities
  where id = 'd1900000-0000-4000-8000-000000000001'),
  'd1600000-0000-4000-8000-000000000001'::uuid,
  'Won Opportunity stores the exact selected Client');
set local role authenticated;
select results_eq(pg_catalog.format($q$select opportunity_stage::text,
    opportunity_version, replayed
  from public.win_general_sales_opportunity(
    'd1200000-0000-4000-8000-000000000001', %L,
    'd1a00000-0000-4000-8000-000000000004', 1,
    'existing_client', %L, null, false)$q$,
  current_setting('atlas.exact_opportunity_key'), current_setting('atlas.exact_client_key')),
  $$values ('won'::text, 2::bigint, true)$$,
  'terminal exact replay returns the established standard result');
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000004', 1, 'new_client', null,
  'Changed Replay', false)$q$, current_setting('atlas.exact_opportunity_key')),
  '23505', 'GENERAL_SALES_WON_LINKAGE_OPERATION_CONFLICT',
  'changed replay payload conflicts');
reset role;
select is((select count(*) from public.general_sales_won_client_linkages
  where opportunity_id = 'd1900000-0000-4000-8000-000000000001'), 1::bigint,
  'first success writes one immutable linkage row');
select is((select count(*) from public.general_sales_opportunity_events
  where opportunity_id = 'd1900000-0000-4000-8000-000000000001'
    and event_type = 'won_client_linked'), 1::bigint,
  'first success writes one immutable Won event');
select is((select count(*) from public.general_sales_opportunity_operations
  where opportunity_id = 'd1900000-0000-4000-8000-000000000001'
    and operation_type = 'win_client_linkage'), 1::bigint,
  'first success writes one immutable Won operation');
select throws_ok($$delete from public.general_sales_won_client_linkages$$,
  '55000', 'GENERAL_SALES_WON_LINKAGE_INVARIANT_FAILURE',
  'linkage evidence rejects deletion');
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000005', 2, 'new_client', null,
  'Too Late', false)$q$, current_setting('atlas.exact_opportunity_key')),
  '55000', 'GENERAL_SALES_WON_LINKAGE_INVALID_TRANSITION',
  'a different operation cannot mutate terminal Won history');
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000006', 99, 'new_client', null,
  'Stale Version Client', false)$q$, current_setting('atlas.no_match_opportunity_key')),
  '40001', 'GENERAL_SALES_WON_LINKAGE_STALE_VERSION',
  'new operation with stale Opportunity revision fails');
reset role;
select is((select count(*) from public.clients
  where name = 'Stale Version Client'), 0::bigint,
  'stale failure creates no orphan Client');

update public.organization_memberships set status = 'archived'
where id = 'd1300000-0000-4000-8000-000000000006';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000007', 1, 'new_client', null,
  'Stale Owner Client', false)$q$,
  current_setting('atlas.stale_owner_opportunity_key')),
  '42501', 'NOT_AUTHORIZED', 'stale Opportunity owner fails closed');
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000008', 1, 'new_client', null,
  'Stale Service Client', false)$q$,
  current_setting('atlas.stale_service_opportunity_key')),
  '55000', 'GENERAL_SALES_WON_LINKAGE_SERVICE_UNAVAILABLE',
  'inactive Service interest blocks Won in PostgreSQL');
reset role;

set local request.jwt.claim.sub = 'd1100000-0000-4000-8000-000000000002';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000009', 1, 'new_client', null,
  'Salesperson New Client', false)$q$,
  current_setting('atlas.salesperson_opportunity_key')),
  '42501', 'NOT_AUTHORIZED', 'Salesperson cannot create a new Client');
reset role;

set local request.jwt.claim.sub = 'd1100000-0000-4000-8000-000000000003';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select *
  from public.get_general_sales_won_client_review(
    'd1200000-0000-4000-8000-000000000001', %L, 200)$q$,
  current_setting('atlas.wrong_org_opportunity_key')),
  '42501', 'NOT_AUTHORIZED', 'wrong selected Organization is denied');
reset role;

set local request.jwt.claim.sub = 'd1100000-0000-4000-8000-000000000005';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000010', 1, 'new_client', null,
  'No Client Core', false)$q$,
  current_setting('atlas.managed_no_core_opportunity_key')),
  '42501', 'NOT_AUTHORIZED',
  'managed new-Client creation requires Client Core as well as Sales');
reset role;

set local request.jwt.claim.sub = 'd1100000-0000-4000-8000-000000000004';
set local role authenticated;
select results_eq(pg_catalog.format($q$select client_name,
      is_exact_name_match, candidate_count, exact_match_count,
      is_truncated, evaluation_complete
    from public.get_general_sales_won_client_review(
      'd1200000-0000-4000-8000-000000000001', %L, 200)$q$,
  current_setting('atlas.managed_opportunity_key')),
  $$values ('Contact Candidate'::text, false, 1, 0, false, true)$$,
  'authorized exact contact evidence produces a bounded warning');
select throws_ok(pg_catalog.format($q$select * from public.win_general_sales_opportunity(
  'd1200000-0000-4000-8000-000000000001', %L,
  'd1a00000-0000-4000-8000-000000000011', 1, 'new_client', null,
  'Managed Prospect Separate', false)$q$,
  current_setting('atlas.managed_opportunity_key')),
  '40001', 'GENERAL_SALES_WON_LINKAGE_DUPLICATE_REVIEW_STALE',
  'current duplicate warning must be explicitly confirmed');
reset role;
select is((select count(*) from public.clients
  where name = 'Managed Prospect Separate'), 0::bigint,
  'unconfirmed warning failure leaves no Client residue');
set local role authenticated;
select results_eq(pg_catalog.format($q$select opportunity_stage::text,
      opportunity_version, replayed
    from public.win_general_sales_opportunity(
      'd1200000-0000-4000-8000-000000000001', %L,
      'd1a00000-0000-4000-8000-000000000012', 1, 'new_client', null,
      'Managed Prospect Separate', true)$q$,
  current_setting('atlas.managed_opportunity_key')),
  $$values ('won'::text, 2::bigint, false)$$,
  'explicit separate-Client confirmation creates and closes atomically');
reset role;
select is((select count(*) from public.clients
  where name = 'Managed Prospect Separate'), 1::bigint,
  'new resolution creates exactly one Client');
select is((select count(*) from public.advertiser_contacts as contact
  join public.clients as client on client.id = contact.client_id
  where client.name = 'Managed Prospect Separate'
    and contact.name = 'Managed Contact'
    and contact.email = 'shared@test.invalid'), 1::bigint,
  'new Client carries only supported source contact context');
select results_eq($$select linkage.resolution, linkage.client_created,
      linkage.duplicate_candidate_count, linkage.create_separate_confirmed,
      linkage.source_managed_lead_id is not null,
      linkage.client_event_id is not null
    from public.general_sales_won_client_linkages as linkage
    where linkage.opportunity_id = 'd1900000-0000-4000-8000-000000000003'$$,
  $$values ('new_client'::text, true, 1, true, true, true)$$,
  'immutable linkage captures Lead, Client creation, and warning decision evidence');
select is((select count(*) from public.client_operations as operation
  join public.clients as client on client.id = operation.client_id
  where client.name = 'Managed Prospect Separate'
    and operation.operation_type = 'create_client'), 1::bigint,
  'new Client has one canonical Client operation');
select is((select count(*) from public.managed_service_events
  where actor_user_id = 'd1100000-0000-4000-8000-000000000004'
    and action in ('create_client', 'create_contact',
      'win_general_sales_opportunity')), 3::bigint,
  'delegated evidence records Client Core and Sales mutations separately');
set local role authenticated;
select results_eq(pg_catalog.format($q$select opportunity_stage::text,
      opportunity_version, replayed
    from public.win_general_sales_opportunity(
      'd1200000-0000-4000-8000-000000000001', %L,
      'd1a00000-0000-4000-8000-000000000012', 1, 'new_client', null,
      'Managed Prospect Separate', true)$q$,
  current_setting('atlas.managed_opportunity_key')),
  $$values ('won'::text, 2::bigint, true)$$,
  'new-Client exact replay returns one established terminal result');
reset role;
select is((select count(*) from public.clients
  where name = 'Managed Prospect Separate'), 1::bigint,
  'new-Client exact replay does not duplicate the Client');

update public.managed_service_relationships
set status = 'revoked', revoked_at = now(), version = version + 1
where id = 'd1400000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select *
  from public.get_general_sales_won_client_review(
    'd1200000-0000-4000-8000-000000000001', %L, 200)$q$,
  current_setting('atlas.managed_opportunity_key')),
  '42501', 'NOT_AUTHORIZED', 'revoked provider relationship immediately denies review');
reset role;

select is((select count(*) from public.general_sales_won_client_linkages),
  2::bigint, 'all failed attempts leave only the two successful linkages');
select is((select count(*) from public.clients
  where organization_id = 'd1200000-0000-4000-8000-000000000001'),
  4::bigint, 'all failed attempts leave zero orphan Client residue');
select is((select count(*) from public.general_sales_opportunities
  where stage = 'won'), 2::bigint,
  'only explicitly linked successful Opportunities are Won');

select * from finish();
rollback;

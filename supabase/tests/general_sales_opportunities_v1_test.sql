begin;
create extension if not exists pgtap;
select no_plan();

select enum_has_labels('public','general_sales_opportunity_stage',
  array['new','qualified','proposal','decision','won','lost'],
  'general Sales lifecycle is closed and ordered');
select enum_has_labels('public','general_sales_opportunity_source_type',
  array['manual','referral','inbound','outbound','managed_lead','website'],
  'source taxonomy is constrained');
select has_table('public','general_sales_opportunities','general aggregate exists');
select has_table('public','general_sales_opportunity_service_interests','service interests exist');
select has_table('public','general_sales_opportunity_events','event evidence exists');
select has_table('public','general_sales_opportunity_operations','operation evidence exists');
select is_empty($$
  select column_name from information_schema.columns
  where table_schema='public' and table_name='general_sales_opportunities'
    and column_name in ('advertiser_id','campaign_id','placement_id')
$$,'general Sales persistence has no Direct Mail lineage columns');
select table_privs_are('public',private_table,application_role,array[]::text[],
  application_role || ' has no direct access to ' || private_table)
from (values ('general_sales_opportunities'),
  ('general_sales_opportunity_service_interests'),
  ('general_sales_opportunity_events'),
  ('general_sales_opportunity_operations')) private_tables(private_table)
cross join (values ('anon'),('authenticated'),('service_role'))
  application_roles(application_role);
select policies_are('public',private_table,array[]::text[],
  private_table || ' has no permissive policy')
from (values ('general_sales_opportunities'),
  ('general_sales_opportunity_service_interests'),
  ('general_sales_opportunity_events'),
  ('general_sales_opportunity_operations')) private_tables(private_table);
select has_trigger('public','general_sales_opportunities',
  'general_sales_opportunities_guard_mutation','aggregate is command-guarded');
select has_trigger('public','general_sales_opportunity_service_interests',
  'general_sales_service_interests_reject_mutation','service evidence is immutable');
select has_trigger('public','general_sales_opportunity_events',
  'general_sales_events_reject_mutation','events are immutable');
select has_trigger('public','general_sales_opportunity_operations',
  'general_sales_operations_reject_mutation','operations are immutable');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
 ('a1100000-0000-4000-8000-000000000001','sales-owner@test.invalid','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000002','sales-person@test.invalid','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000003','other-sales@test.invalid','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000004','designer@test.invalid','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000005','foreign@test.invalid','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000006','managed-admin@test.invalid','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000007','managed-sales@test.invalid','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000008','managed-noscope@test.invalid','x','{}',now(),now());

insert into public.organizations(id,name,default_currency,status) values
 ('a1200000-0000-4000-8000-000000000001','General Sales Client','USD','active'),
 ('a1200000-0000-4000-8000-000000000002','Foreign Sales Client','CAD','active'),
 ('a1200000-0000-4000-8000-000000000003','Managed Provider','USD','active');
insert into public.organization_direct_mail_entitlements(organization_id,enabled)
values ('a1200000-0000-4000-8000-000000000001',false);

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('a1300000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000001','owner','active'),
 ('a1300000-0000-4000-8000-000000000002','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000002','salesperson','active'),
 ('a1300000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000003','salesperson','active'),
 ('a1300000-0000-4000-8000-000000000004','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000004','designer','active'),
 ('a1300000-0000-4000-8000-000000000005','a1200000-0000-4000-8000-000000000002','a1100000-0000-4000-8000-000000000005','owner','active'),
 ('a1300000-0000-4000-8000-000000000006','a1200000-0000-4000-8000-000000000003','a1100000-0000-4000-8000-000000000006','owner','active'),
 ('a1300000-0000-4000-8000-000000000007','a1200000-0000-4000-8000-000000000003','a1100000-0000-4000-8000-000000000007','salesperson','active'),
 ('a1300000-0000-4000-8000-000000000008','a1200000-0000-4000-8000-000000000003','a1100000-0000-4000-8000-000000000008','designer','active'),
 ('a1310000-0000-4000-8000-000000000006','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000006','administrator','archived'),
 ('a1310000-0000-4000-8000-000000000007','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000007','salesperson','archived'),
 ('a1310000-0000-4000-8000-000000000008','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000008','designer','archived');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
select id,split_part(email,'@',1),email,
  case when id='a1100000-0000-4000-8000-000000000005'::uuid
    then 'a1200000-0000-4000-8000-000000000002'::uuid
    else 'a1200000-0000-4000-8000-000000000001'::uuid end,'active'
from auth.users where id::text like 'a1100000-%';

insert into public.managed_service_relationships(
 id,provider_organization_id,client_organization_id,scopes,status)
values ('a1400000-0000-4000-8000-000000000001',
 'a1200000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000001',
 array['sales','service_delivery']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
 id,relationship_id,provider_organization_id,client_organization_id,
 operator_user_id,provider_membership_id,execution_membership_id,effective_role,scopes,status)
values
 ('a1500000-0000-4000-8000-000000000006','a1400000-0000-4000-8000-000000000001',
  'a1200000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000001',
  'a1100000-0000-4000-8000-000000000006','a1300000-0000-4000-8000-000000000006',
  'a1310000-0000-4000-8000-000000000006','administrator',
  array['sales']::public.managed_service_scope[],'active'),
 ('a1500000-0000-4000-8000-000000000007','a1400000-0000-4000-8000-000000000001',
  'a1200000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000001',
  'a1100000-0000-4000-8000-000000000007','a1300000-0000-4000-8000-000000000007',
  'a1310000-0000-4000-8000-000000000007','salesperson',
  array['sales']::public.managed_service_scope[],'active'),
 ('a1500000-0000-4000-8000-000000000008','a1400000-0000-4000-8000-000000000001',
  'a1200000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000001',
  'a1100000-0000-4000-8000-000000000008','a1300000-0000-4000-8000-000000000008',
  'a1310000-0000-4000-8000-000000000008','designer',
  array['service_delivery']::public.managed_service_scope[],'active');
update public.profiles set active_managed_service_assignment_id=case id
 when 'a1100000-0000-4000-8000-000000000006'::uuid then 'a1500000-0000-4000-8000-000000000006'::uuid
 when 'a1100000-0000-4000-8000-000000000007'::uuid then 'a1500000-0000-4000-8000-000000000007'::uuid
 when 'a1100000-0000-4000-8000-000000000008'::uuid then 'a1500000-0000-4000-8000-000000000008'::uuid end
where id in ('a1100000-0000-4000-8000-000000000006',
 'a1100000-0000-4000-8000-000000000007','a1100000-0000-4000-8000-000000000008');

insert into public.clients(id,organization_id,name,normalized_name,status) values
 ('a1600000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','Atlas Dental','atlas dental','active'),
 ('a1600000-0000-4000-8000-000000000002','a1200000-0000-4000-8000-000000000002','Foreign Client','foreign client','active');
insert into public.service_definitions(id,organization_id,code,name,status) values
 ('a1700000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','website','Website Growth','active'),
 ('a1700000-0000-4000-8000-000000000002','a1200000-0000-4000-8000-000000000001','seo','Search Growth','active'),
 ('a1700000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000001','retired','Retired Service','retired'),
 ('a1700000-0000-4000-8000-000000000004','a1200000-0000-4000-8000-000000000002','foreign','Foreign Service','active');

select pg_catalog.set_config('atlas.owner_key',public.general_sales_owner_key(
 'a1100000-0000-4000-8000-000000000001','a1300000-0000-4000-8000-000000000002',
 'a1200000-0000-4000-8000-000000000001',false),true);
select pg_catalog.set_config('atlas.client_key',public.general_sales_client_key(
 'a1100000-0000-4000-8000-000000000001','a1600000-0000-4000-8000-000000000001',
 'a1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.primary_key',public.general_sales_service_key(
 'a1100000-0000-4000-8000-000000000001','a1700000-0000-4000-8000-000000000001',
 'a1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.additional_key',public.general_sales_service_key(
 'a1100000-0000-4000-8000-000000000001','a1700000-0000-4000-8000-000000000002',
 'a1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.other_owner_key',public.general_sales_owner_key(
 'a1100000-0000-4000-8000-000000000001','a1300000-0000-4000-8000-000000000003',
 'a1200000-0000-4000-8000-000000000001',false),true);

set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select pg_catalog.count(*) from public.get_general_sales_opportunity_owners(
 'a1200000-0000-4000-8000-000000000001')),3::bigint,
 'direct Owner sees only eligible Sales owners');
select ok((select bool_and(owner_key ~ '^msp1_[0-9a-f]{64}$')
 from public.get_general_sales_opportunity_owners('a1200000-0000-4000-8000-000000000001')),
 'owner options expose only opaque keys');
select pg_catalog.set_config('atlas.opportunity_key',(select opportunity_key
 from public.create_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001','a1800000-0000-4000-8000-000000000001',
 '  Website Expansion  ','manual',pg_catalog.current_setting('atlas.client_key'),null,
 pg_catalog.current_setting('atlas.owner_key'),' Send proposal ','2026-08-24 10:00:00+00',
 '12500','usd',pg_catalog.current_setting('atlas.primary_key'),
 array[pg_catalog.current_setting('atlas.additional_key')])),true);
select is((select replayed from public.create_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001','a1800000-0000-4000-8000-000000000001',
 'Website Expansion','manual',pg_catalog.current_setting('atlas.client_key'),null,
 pg_catalog.current_setting('atlas.owner_key'),'Send proposal','2026-08-24 10:00:00+00',
 '12500','USD',pg_catalog.current_setting('atlas.primary_key'),
 array[pg_catalog.current_setting('atlas.additional_key')])),true,
 'exact normalized create replay returns the established result');
select throws_ok(pg_catalog.format($q$select * from public.create_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001','a1800000-0000-4000-8000-000000000001',
 'Changed','manual',%L,null,%L,'Send proposal',now(),'12500','USD',%L,array[]::text[])$q$,
 current_setting('atlas.client_key'),current_setting('atlas.owner_key'),current_setting('atlas.primary_key')),
 '23505','GENERAL_SALES_OPERATION_CONFLICT','changed replay conflicts');
select is((select urgency_code from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)),'overdue',
 'absolute due evidence drives urgency');
select is((select estimated_value_cents from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)),'12500',
 'authorized Sales projection returns cents as text');
select is((select additional_service_count from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)),1,
 'primary and additional interests are projected');
reset role;

select is((select count(*) from public.general_sales_opportunity_events),1::bigint,
 'create appends one immutable event');
select is((select count(*) from public.general_sales_opportunity_operations),1::bigint,
 'create appends one operation record');

select pg_catalog.set_config('atlas.sales_opportunity_key',
 public.general_sales_opportunity_key('a1100000-0000-4000-8000-000000000002',
 (select id from public.general_sales_opportunities),
 'a1200000-0000-4000-8000-000000000001'),true);
select pg_catalog.set_config('atlas.sales_owner_key',public.general_sales_owner_key(
 'a1100000-0000-4000-8000-000000000002','a1300000-0000-4000-8000-000000000002',
 'a1200000-0000-4000-8000-000000000001',false),true);
set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000002';
set local role authenticated;
select is((select opportunity_stage::text from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.sales_opportunity_key'),
 'a1800000-0000-4000-8000-000000000002',1,'qualified','  Prepare proposal  ','2026-08-25 10:00:00+00',
 current_setting('atlas.sales_owner_key'))),'qualified','assigned Salesperson advances own Opportunity');
select is((select replayed from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.sales_opportunity_key'),
 'a1800000-0000-4000-8000-000000000002',1,'qualified','Prepare proposal','2026-08-25 10:00:00+00',
 current_setting('atlas.sales_owner_key'))),true,'exact update replay precedes stale state');
select throws_ok(pg_catalog.format($q$select * from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',%L,
 'a1800000-0000-4000-8000-000000000003',1,'qualified','Stale',now(),%L)$q$,
 current_setting('atlas.sales_opportunity_key'),current_setting('atlas.sales_owner_key')),
 '40001','GENERAL_SALES_STALE_VERSION','new stale operation fails safely');
reset role;

set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000003';
set local role authenticated;
select is((select opportunity_key from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)),null,
 'unassigned Salesperson receives the one empty sentinel');
select is((select can_view_value from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)),null::boolean,
 'empty sentinel has no financial-view capability');
reset role;

set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select opportunity_version from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.opportunity_key'),
 'a1800000-0000-4000-8000-000000000006',2,'qualified','Prepare proposal',
 '2026-08-25 10:00:00+00',current_setting('atlas.other_owner_key'))),3::bigint,
 'manager reassigns the Opportunity under lock');
reset role;

set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000002';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',%L,
 'a1800000-0000-4000-8000-000000000002',1,'qualified','Prepare proposal',
 '2026-08-25 10:00:00+00',%L)$q$,
 current_setting('atlas.sales_opportunity_key'),current_setting('atlas.sales_owner_key')),
 '42501','NOT_AUTHORIZED',
 'current ownership is revalidated before exact replay');
reset role;

update public.profiles set status='archived'
where id='a1100000-0000-4000-8000-000000000003';
set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select evaluation_complete from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)),false,
 'inactive direct owner profile makes active evaluation incomplete');
reset role;
update public.profiles set status='active'
where id='a1100000-0000-4000-8000-000000000003';

set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select opportunity_stage::text from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.opportunity_key'),
 'a1800000-0000-4000-8000-000000000007',3,'proposal','Review proposal',
 '2026-08-26 10:00:00+00',current_setting('atlas.other_owner_key'))),'proposal',
 'qualified advances to proposal');
select is((select opportunity_stage::text from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.opportunity_key'),
 'a1800000-0000-4000-8000-000000000008',4,'decision','Confirm decision',
 '2026-08-27 10:00:00+00',current_setting('atlas.other_owner_key'))),'decision',
 'proposal advances to decision');
select is((select opportunity_stage::text from public.win_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.opportunity_key'),
 'a1800000-0000-4000-8000-000000000009',5,'existing_client',
 current_setting('atlas.client_key'),null,false)),'won',
 'Client-linked decision closes Won through the explicit linkage command');
select is((select urgency_code from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)),'terminal',
 'terminal list urgency matches the application contract');
select is((select urgency_code from public.get_general_sales_opportunity_detail(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.opportunity_key'))
 limit 1),'terminal','terminal detail urgency matches the application contract');
reset role;

set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000004';
set local role authenticated;
select throws_ok($$select * from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)$$,'42501','NOT_AUTHORIZED',
 'non-Sales direct role is denied');
reset role;
set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok($$select * from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000002',100)$$,'42501','NOT_AUTHORIZED',
 'wrong selected Organization is denied');
select throws_ok(pg_catalog.format($q$select * from public.create_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001','a1800000-0000-4000-8000-000000000004',
 'Bad currency','manual',null,'Prospect',%L,'Call',now(),'100','CAD',null,array[]::text[])$q$,
 current_setting('atlas.owner_key')),'22023','GENERAL_SALES_INVALID_INPUT',
 'value currency must exactly match Organization default');
reset role;

select pg_catalog.set_config('atlas.managed_owner_key',public.general_sales_owner_key(
 'a1100000-0000-4000-8000-000000000006','a1500000-0000-4000-8000-000000000007',
 'a1400000-0000-4000-8000-000000000001',true),true);
set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000006';
set local role authenticated;
select is((select count(*) from public.get_general_sales_opportunity_owners(
 'a1200000-0000-4000-8000-000000000001')),2::bigint,
 'managed Administrator sees current eligible Sales assignments');
select pg_catalog.set_config('atlas.managed_opportunity_key',
 (select opportunity_key from public.create_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001','a1800000-0000-4000-8000-000000000005',
 'Managed Prospect','outbound',null,'Prospect Company',
 current_setting('atlas.managed_owner_key'),'Call prospect',now()+interval '2 days',
 null,null,null,array[]::text[])),true);
select is((select opportunity_stage::text from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)
 where opportunity_key=current_setting('atlas.managed_opportunity_key')),'new',
 'managed Sales authority creates a prospect Opportunity');
select is((select opportunity_stage::text from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.managed_opportunity_key'),
 'a1800000-0000-4000-8000-000000000010',1,'qualified','Prepare proposal',
 '2026-08-25 10:00:00+00',current_setting('atlas.managed_owner_key'))),'qualified',
 'prospect advances to qualified');
select is((select opportunity_stage::text from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.managed_opportunity_key'),
 'a1800000-0000-4000-8000-000000000011',2,'proposal','Review proposal',
 '2026-08-26 10:00:00+00',current_setting('atlas.managed_owner_key'))),'proposal',
 'prospect advances to proposal');
select is((select opportunity_stage::text from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',current_setting('atlas.managed_opportunity_key'),
 'a1800000-0000-4000-8000-000000000012',3,'decision','Confirm decision',
 '2026-08-27 10:00:00+00',current_setting('atlas.managed_owner_key'))),'decision',
 'prospect advances to decision');
select throws_ok(pg_catalog.format($q$select * from public.update_general_sales_opportunity(
 'a1200000-0000-4000-8000-000000000001',%L,
 'a1800000-0000-4000-8000-000000000013',4,'won',null,null,%L)$q$,
 current_setting('atlas.managed_opportunity_key'),current_setting('atlas.managed_owner_key')),
 '55000','GENERAL_SALES_INVALID_TRANSITION',
 'prospect-only Opportunity cannot close Won without explicit Client linkage');
reset role;

update public.organization_memberships set status='archived'
where id='a1300000-0000-4000-8000-000000000007';
set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select evaluation_complete from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100) limit 1),false,
 'inactive managed provider membership makes active evaluation incomplete');
reset role;
update public.organization_memberships set status='active'
where id='a1300000-0000-4000-8000-000000000007';

set local request.jwt.claim.sub='a1100000-0000-4000-8000-000000000008';
set local role authenticated;
select throws_ok($$select * from public.get_general_sales_opportunities(
 'a1200000-0000-4000-8000-000000000001',100)$$,'42501','NOT_AUTHORIZED',
 'managed operator missing Sales scope is denied');
reset role;

select throws_ok($$delete from public.general_sales_opportunity_events$$,
 '55000','GENERAL_SALES_INVARIANT_FAILURE','event evidence cannot be deleted');
select throws_ok($$delete from public.general_sales_opportunity_operations$$,
 '55000','GENERAL_SALES_INVARIANT_FAILURE','operation evidence cannot be deleted');
select throws_ok($$delete from public.general_sales_opportunity_service_interests$$,
 '55000','GENERAL_SALES_INVARIANT_FAILURE','service interests cannot be deleted');
select * from finish();
rollback;

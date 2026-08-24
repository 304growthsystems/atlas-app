begin;
create extension if not exists pgtap;
select no_plan();

select enum_has_labels('public', 'managed_lead_stage',
  array['new','follow_up','qualified','closed_won','closed_lost','converted'],
  'converted is a terminal managed Lead stage');
select has_column('public', 'general_sales_opportunities',
  'source_managed_lead_id', 'Opportunity stores private managed Lead lineage');
select has_table('public', 'managed_lead_conversion_events',
  'immutable conversion events exist');
select has_table('public', 'managed_lead_conversion_operations',
  'immutable conversion replay operations exist');
select has_trigger('public', 'managed_lead_conversion_events',
  'managed_lead_conversion_events_reject_mutation',
  'conversion events reject mutation');
select has_trigger('public', 'managed_lead_conversion_operations',
  'managed_lead_conversion_operations_reject_mutation',
  'conversion operations reject mutation');
select table_privs_are('public', private_table, application_role, array[]::text[],
  application_role || ' has no direct ' || private_table || ' privileges')
from (values ('managed_lead_conversion_events'),
  ('managed_lead_conversion_operations')) private_tables(private_table)
cross join (values ('anon'), ('authenticated'), ('service_role'))
  application_roles(application_role);
select policies_are('public', private_table, array[]::text[],
  private_table || ' has no permissive RLS policy')
from (values ('managed_lead_conversion_events'),
  ('managed_lead_conversion_operations')) private_tables(private_table);
select function_privs_are('public',
  'convert_managed_lead_to_general_sales_opportunity',
  array['uuid','text','uuid','bigint','text','text','timestamp with time zone',
    'text','text','text','text[]']::text[],
  'authenticated', array['EXECUTE'], 'conversion is an authenticated RPC boundary');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
 ('b1100000-0000-4000-8000-000000000001','conversion-admin@test.invalid','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000002','conversion-sales@test.invalid','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000003','conversion-finance@test.invalid','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000004','conversion-stale@test.invalid','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000005','conversion-client@test.invalid','x','{}',now(),now());

insert into public.organizations(id,name,timezone,timezone_confirmed,default_currency,status)
values
 ('b1200000-0000-4000-8000-000000000001','Conversion Provider','America/New_York',true,'USD','active'),
 ('b1200000-0000-4000-8000-000000000002','Conversion Client','America/New_York',true,'USD','active'),
 ('b1200000-0000-4000-8000-000000000003','Other Client','America/Chicago',true,'USD','active');

insert into public.organization_memberships(id,organization_id,user_id,role,status)
values
 ('b1300000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000001','owner','active'),
 ('b1300000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000002','salesperson','active'),
 ('b1300000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000003','finance','active'),
 ('b1300000-0000-4000-8000-000000000004','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000004','salesperson','active'),
 ('b1310000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000002','b1100000-0000-4000-8000-000000000001','administrator','archived'),
 ('b1310000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000002','b1100000-0000-4000-8000-000000000002','salesperson','archived'),
 ('b1310000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000002','b1100000-0000-4000-8000-000000000003','finance','archived'),
 ('b1310000-0000-4000-8000-000000000004','b1200000-0000-4000-8000-000000000002','b1100000-0000-4000-8000-000000000004','salesperson','archived'),
 ('b1310000-0000-4000-8000-000000000005','b1200000-0000-4000-8000-000000000002','b1100000-0000-4000-8000-000000000005','owner','active');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
values
 ('b1100000-0000-4000-8000-000000000001','Conversion Administrator','conversion-admin@test.invalid','b1200000-0000-4000-8000-000000000002','active'),
 ('b1100000-0000-4000-8000-000000000002','Conversion Salesperson','conversion-sales@test.invalid','b1200000-0000-4000-8000-000000000002','active'),
 ('b1100000-0000-4000-8000-000000000003','Conversion Finance','conversion-finance@test.invalid','b1200000-0000-4000-8000-000000000002','active'),
 ('b1100000-0000-4000-8000-000000000004','Revoked Owner','conversion-stale@test.invalid','b1200000-0000-4000-8000-000000000002','active'),
 ('b1100000-0000-4000-8000-000000000005','Client Owner','conversion-client@test.invalid','b1200000-0000-4000-8000-000000000002','active');

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values ('b1400000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000002',
  array['sales']::public.managed_service_scope[],'active');

insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values
 ('b1500000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000002',
  'b1100000-0000-4000-8000-000000000001','b1300000-0000-4000-8000-000000000001',
  'b1310000-0000-4000-8000-000000000001','administrator',array['sales']::public.managed_service_scope[],'active'),
 ('b1500000-0000-4000-8000-000000000002','b1400000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000002',
  'b1100000-0000-4000-8000-000000000002','b1300000-0000-4000-8000-000000000002',
  'b1310000-0000-4000-8000-000000000002','salesperson',array['sales']::public.managed_service_scope[],'active'),
 ('b1500000-0000-4000-8000-000000000003','b1400000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000002',
  'b1100000-0000-4000-8000-000000000003','b1300000-0000-4000-8000-000000000003',
  'b1310000-0000-4000-8000-000000000003','finance',array['sales']::public.managed_service_scope[],'active'),
 ('b1500000-0000-4000-8000-000000000004','b1400000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000002',
  'b1100000-0000-4000-8000-000000000004','b1300000-0000-4000-8000-000000000004',
  'b1310000-0000-4000-8000-000000000004','salesperson',array['sales']::public.managed_service_scope[],'active');

update public.profiles set active_managed_service_assignment_id = case id
  when 'b1100000-0000-4000-8000-000000000001'::uuid then 'b1500000-0000-4000-8000-000000000001'::uuid
  when 'b1100000-0000-4000-8000-000000000002'::uuid then 'b1500000-0000-4000-8000-000000000002'::uuid
  when 'b1100000-0000-4000-8000-000000000003'::uuid then 'b1500000-0000-4000-8000-000000000003'::uuid
  when 'b1100000-0000-4000-8000-000000000004'::uuid then 'b1500000-0000-4000-8000-000000000004'::uuid
end where id between 'b1100000-0000-4000-8000-000000000001'::uuid
  and 'b1100000-0000-4000-8000-000000000004'::uuid;

set local session_replication_role=replica;
update public.managed_service_operator_assignments
set status='revoked', revoked_at=now()
where id='b1500000-0000-4000-8000-000000000004';
set local session_replication_role=origin;

insert into public.service_definitions(id,organization_id,code,name,status) values
 ('b1600000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000002','web','Website Growth','active'),
 ('b1600000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000002','seo','Search Growth','active'),
 ('b1600000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000002','old','Retired Service','retired'),
 ('b1600000-0000-4000-8000-000000000004','b1200000-0000-4000-8000-000000000003','foreign','Foreign Service','active');

insert into public.managed_leads(
  id,organization_id,provider_organization_id,managed_relationship_id,
  created_by_assignment_id,assigned_assignment_id,business_name,contact_name,
  contact_email,source_label,context_note,stage,next_follow_up_on,version
) values
 ('b1700000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002','Atlas Dental','Morgan Lee','morgan@example.com','Referral','Provider-only secret note','qualified',current_date + 1,2),
 ('b1700000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002','New Lead','Casey Lee','casey@example.com','Inbound',null,'new',current_date + 1,1),
 ('b1700000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002','Stale Lead','Taylor Lee','taylor@example.com','Inbound',null,'qualified',current_date + 1,3),
 ('b1700000-0000-4000-8000-000000000004','b1200000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002','Service Lead','Riley Lee','riley@example.com','Inbound',null,'qualified',current_date + 1,1),
 ('b1700000-0000-4000-8000-000000000005','b1200000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','Admin Lead','Jordan Lee','jordan@example.com','Inbound',null,'qualified',current_date + 1,1),
 ('b1700000-0000-4000-8000-000000000006','b1200000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002','Scope Lead','Avery Lee','avery@example.com','Inbound',null,'qualified',current_date + 1,1),
 ('b1700000-0000-4000-8000-000000000007','b1200000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002','Owner Lead','Jamie Lee','jamie@example.com','Inbound',null,'qualified',current_date + 1,1);

insert into public.managed_lead_contact_attempts(
  id,organization_id,managed_lead_id,actor_membership_id,actor_assignment_id,
  channel,outcome,summary,resulting_stage,next_follow_up_on,lead_version
) values ('b1800000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000002','b1700000-0000-4000-8000-000000000001',
  'b1310000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001',
  'phone','connected','Provider-only attempt summary','qualified',current_date + 1,2);

select pg_catalog.set_config('atlas.convert_lead_key', public.managed_lead_key(
  'b1100000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_owner_key', public.general_sales_owner_key(
  'b1100000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002',
  'b1400000-0000-4000-8000-000000000001',true), true);
select pg_catalog.set_config('atlas.convert_primary_key', public.general_sales_service_key(
  'b1100000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001',
  'b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_additional_key', public.general_sales_service_key(
  'b1100000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000002',
  'b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_retired_key', public.general_sales_service_key(
  'b1100000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000003',
  'b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_stale_owner_key', public.general_sales_owner_key(
  'b1100000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000004',
  'b1400000-0000-4000-8000-000000000001',true), true);
select pg_catalog.set_config('atlas.convert_lead2_key', public.managed_lead_key('b1100000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_lead3_key', public.managed_lead_key('b1100000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_lead4_key', public.managed_lead_key('b1100000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000004','b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_lead6_key', public.managed_lead_key('b1100000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000006','b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_lead7_key', public.managed_lead_key('b1100000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000007','b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_sales_lead5_key', public.managed_lead_key('b1100000-0000-4000-8000-000000000002','b1700000-0000-4000-8000-000000000005','b1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.convert_sales_owner_key', public.general_sales_owner_key('b1100000-0000-4000-8000-000000000002','b1500000-0000-4000-8000-000000000002','b1400000-0000-4000-8000-000000000001',true), true);

set local request.jwt.claim.sub='b1100000-0000-4000-8000-000000000001';
set local request.jwt.claim.role='authenticated';
set local role authenticated;
select pg_catalog.set_config('atlas.convert_opportunity_key', (select opportunity_key
  from public.convert_managed_lead_to_general_sales_opportunity(
    'b1200000-0000-4000-8000-000000000002',current_setting('atlas.convert_lead_key'),
    'b1900000-0000-4000-8000-000000000001',2,
    current_setting('atlas.convert_owner_key'),'Prepare managed proposal',
    '2099-09-01 14:00:00+00','250000','usd',
    current_setting('atlas.convert_primary_key'),
    array[current_setting('atlas.convert_additional_key')]
  )), true);
select is((select lead_stage::text || '|' || lead_version || '|' ||
    opportunity_stage::text || '|' || opportunity_version || '|' || replayed
  from public.convert_managed_lead_to_general_sales_opportunity(
    'b1200000-0000-4000-8000-000000000002',current_setting('atlas.convert_lead_key'),
    'b1900000-0000-4000-8000-000000000001',2,
    current_setting('atlas.convert_owner_key'),'  Prepare managed proposal  ',
    '2099-09-01 14:00:00+00','250000','USD',
    current_setting('atlas.convert_primary_key'),
    array[current_setting('atlas.convert_additional_key')])),
  'converted|3|new|1|true', 'exact normalized replay returns established conversion');
select throws_ok(pg_catalog.format($q$select *
  from public.convert_managed_lead_to_general_sales_opportunity(
    'b1200000-0000-4000-8000-000000000002',%L,
    'b1900000-0000-4000-8000-000000000001',2,%L,'Changed action',
    '2099-09-01 14:00:00+00','250000','USD',%L,array[%L])$q$,
    current_setting('atlas.convert_lead_key'),current_setting('atlas.convert_owner_key'),
    current_setting('atlas.convert_primary_key'),current_setting('atlas.convert_additional_key')),
  '23505','MANAGED_LEAD_CONVERSION_OPERATION_CONFLICT','changed replay conflicts');
reset role;

select is((select stage::text || '|' || version || '|' || coalesce(next_follow_up_on::text,'null')
  from public.managed_leads where id='b1700000-0000-4000-8000-000000000001'),
  'converted|3|null', 'conversion terminalizes the Lead and clears follow-up');
select is((select source_type::text || '|' || title || '|' || prospect_name
  from public.general_sales_opportunities where source_managed_lead_id=
    'b1700000-0000-4000-8000-000000000001'),
  'managed_lead|Atlas Dental|Atlas Dental',
  'Opportunity source and prospect use only the safe business name');
select ok((select pg_catalog.to_jsonb(opportunity)::text not like '%Provider-only%'
  from public.general_sales_opportunities opportunity
  where source_managed_lead_id='b1700000-0000-4000-8000-000000000001'),
  'provider context is not copied to the Opportunity');
select is((select pg_catalog.count(*) from public.managed_lead_contact_attempts
  where managed_lead_id='b1700000-0000-4000-8000-000000000001'), 1::bigint,
  'accepted contact-attempt history remains intact');
select is((select pg_catalog.count(*) from public.general_sales_opportunity_service_interests),
  2::bigint, 'conversion stores the selected service interests');
select is((select pg_catalog.count(*) from public.general_sales_opportunity_service_interests
  where is_primary), 1::bigint, 'conversion stores at most one primary Service');
select is((select pg_catalog.count(*) from public.general_sales_opportunity_events),
  1::bigint, 'conversion appends the standard General Sales created event');
select is((select pg_catalog.count(*) from public.general_sales_opportunity_operations),
  1::bigint, 'conversion appends the standard General Sales operation');
select is((select pg_catalog.count(*) from public.managed_lead_conversion_events),
  1::bigint, 'conversion appends one immutable conversion event');
select is((select pg_catalog.count(*) from public.managed_lead_conversion_operations),
  1::bigint, 'conversion appends one immutable conversion operation');
select is((select provider_organization_id::text || '|' || managed_relationship_id::text
  from public.managed_lead_conversion_events),
  'b1200000-0000-4000-8000-000000000001|b1400000-0000-4000-8000-000000000001',
  'conversion evidence retains provider and relationship lineage');
select is((select pg_catalog.count(*) from public.opportunities), 0::bigint,
  'conversion creates no Direct Mail Opportunity');
select is((select pg_catalog.count(*) from public.client_services), 0::bigint,
  'conversion creates no operational Client Service');
select is((select pg_catalog.count(*) from public.service_obligations), 0::bigint,
  'conversion creates no Service obligation');

set local request.jwt.claim.sub='b1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select urgency_code from public.get_managed_leads(
  'b1200000-0000-4000-8000-000000000002',100)
  where business_name='Atlas Dental'), 'closed',
  'converted Lead is closed in the exact Lead projection');
select is((select lead_stage::text || '|' || evaluated_attempt_count
  from public.get_managed_lead_detail(
    'b1200000-0000-4000-8000-000000000002',current_setting('atlas.convert_lead_key'),50)
  limit 1), 'converted|1', 'converted Lead detail and history remain readable');
reset role;

update public.profiles set active_organization_id='b1200000-0000-4000-8000-000000000001',
  active_managed_service_assignment_id=null
where id='b1100000-0000-4000-8000-000000000001';
set local request.jwt.claim.sub='b1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select pg_catalog.count(*) from public.get_managed_lead_portfolio(100)
  where item_key=current_setting('atlas.convert_lead_key')), 0::bigint,
  'converted Lead disappears from active portfolio attention');
reset role;
update public.profiles set active_organization_id='b1200000-0000-4000-8000-000000000002',
  active_managed_service_assignment_id='b1500000-0000-4000-8000-000000000001'
where id='b1100000-0000-4000-8000-000000000001';

set local request.jwt.claim.sub='b1100000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.convert_managed_lead_to_general_sales_opportunity(
  'b1200000-0000-4000-8000-000000000002',%L,'b1900000-0000-4000-8000-000000000002',1,
  %L,'Qualify first','2099-09-01 14:00:00+00',null,null,null,array[]::text[])$q$,
  current_setting('atlas.convert_lead2_key'),
  current_setting('atlas.convert_owner_key')),
  '55000','MANAGED_LEAD_CONVERSION_REQUIRES_QUALIFIED','only qualified Leads convert');
select throws_ok(pg_catalog.format($q$select * from public.convert_managed_lead_to_general_sales_opportunity(
  'b1200000-0000-4000-8000-000000000002',%L,'b1900000-0000-4000-8000-000000000003',2,
  %L,'Stale request','2099-09-01 14:00:00+00',null,null,null,array[]::text[])$q$,
  current_setting('atlas.convert_lead3_key'),
  current_setting('atlas.convert_owner_key')),
  '40001','MANAGED_LEAD_CONVERSION_STALE_VERSION','stale Lead version fails closed');
select throws_ok(pg_catalog.format($q$select * from public.convert_managed_lead_to_general_sales_opportunity(
  'b1200000-0000-4000-8000-000000000002',%L,'b1900000-0000-4000-8000-000000000004',1,
  %L,'Retired Service','2099-09-01 14:00:00+00',null,null,%L,array[]::text[])$q$,
  current_setting('atlas.convert_lead4_key'),
  current_setting('atlas.convert_owner_key'),current_setting('atlas.convert_retired_key')),
  '42501','NOT_AUTHORIZED','retired Service is revalidated and rejected');
select throws_ok(pg_catalog.format($q$select * from public.convert_managed_lead_to_general_sales_opportunity(
  'b1200000-0000-4000-8000-000000000002',%L,'b1900000-0000-4000-8000-000000000005',1,
  %L,'Revoked owner','2099-09-01 14:00:00+00',null,null,null,array[]::text[])$q$,
  current_setting('atlas.convert_lead7_key'),
  current_setting('atlas.convert_stale_owner_key')),
  '42501','NOT_AUTHORIZED','revoked owner is revalidated and rejected');
select throws_ok(pg_catalog.format($q$select * from public.convert_managed_lead_to_general_sales_opportunity(
  'b1200000-0000-4000-8000-000000000003',%L,'b1900000-0000-4000-8000-000000000006',1,
  %L,'Wrong Organization','2099-09-01 14:00:00+00',null,null,null,array[]::text[])$q$,
  current_setting('atlas.convert_lead6_key'),
  current_setting('atlas.convert_owner_key')),
  '42501','NOT_AUTHORIZED','wrong Organization fails selected-Organization authority');
reset role;

set local request.jwt.claim.sub='b1100000-0000-4000-8000-000000000002';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.convert_managed_lead_to_general_sales_opportunity(
  'b1200000-0000-4000-8000-000000000002',%L,'b1900000-0000-4000-8000-000000000007',1,
  %L,'Other owner Lead','2099-09-01 14:00:00+00',null,null,null,array[]::text[])$q$,
  current_setting('atlas.convert_sales_lead5_key'),
  current_setting('atlas.convert_sales_owner_key')),
  '42501','NOT_AUTHORIZED','Salesperson cannot convert another assignee Lead');
reset role;

set local request.jwt.claim.sub='b1100000-0000-4000-8000-000000000003';
set local role authenticated;
select throws_ok($$select * from public.convert_managed_lead_to_general_sales_opportunity(
  'b1200000-0000-4000-8000-000000000002','msp1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  'b1900000-0000-4000-8000-000000000008',1,
  'msp1_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
  'Finance denied','2099-09-01 14:00:00+00',null,null,null,array[]::text[])$$,
  '42501','NOT_AUTHORIZED','non-Sales effective role is denied');
reset role;

set local session_replication_role=replica;
update public.managed_service_relationships set scopes=array['service_delivery']::public.managed_service_scope[]
where id='b1400000-0000-4000-8000-000000000001';
set local session_replication_role=origin;
set local request.jwt.claim.sub='b1100000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok(pg_catalog.format($q$select * from public.convert_managed_lead_to_general_sales_opportunity(
  'b1200000-0000-4000-8000-000000000002',%L,'b1900000-0000-4000-8000-000000000009',1,
  %L,'Scope denied','2099-09-01 14:00:00+00',null,null,null,array[]::text[])$q$,
  current_setting('atlas.convert_lead6_key'),
  current_setting('atlas.convert_owner_key')),
  '42501','NOT_AUTHORIZED','missing current Sales scope is denied');
reset role;
set local session_replication_role=replica;
update public.managed_service_relationships set scopes=array['sales']::public.managed_service_scope[]
where id='b1400000-0000-4000-8000-000000000001';
set local session_replication_role=origin;

set local session_replication_role=replica;
update public.profiles set status='archived'
where id='b1100000-0000-4000-8000-000000000002';
set local session_replication_role=origin;
set local request.jwt.claim.sub='b1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select pg_catalog.max(evaluated_lead_count)
  from public.get_managed_leads('b1200000-0000-4000-8000-000000000002',100)),
  7, 'Lead evaluation count includes records whose assignee is ineligible');
select is((select pg_catalog.bool_and(not evaluation_complete)
  from public.get_managed_leads('b1200000-0000-4000-8000-000000000002',100)),
  true, 'inactive assignee fails closed instead of claiming complete evaluation');
reset role;
set local session_replication_role=replica;
update public.profiles set status='active'
where id='b1100000-0000-4000-8000-000000000002';
set local session_replication_role=origin;

select throws_ok($$delete from public.managed_lead_conversion_events$$,
  '55000','MANAGED_LEAD_INVARIANT_FAILURE','conversion events are immutable');
select throws_ok($$delete from public.managed_lead_conversion_operations$$,
  '55000','MANAGED_LEAD_INVARIANT_FAILURE','conversion operations are immutable');
select throws_ok($$update public.general_sales_opportunities
  set source_managed_lead_id=null where source_managed_lead_id is not null$$,
  '55000','GENERAL_SALES_INVARIANT_FAILURE','Opportunity source lineage is immutable');
select throws_ok($$insert into public.general_sales_opportunities(
  organization_id,title,source_type,source_managed_lead_id,prospect_name,
  owner_assignment_id,owner_relationship_id,owner_provider_organization_id,
  created_by_membership_id,created_by_assignment_id,
  created_by_relationship_id,created_by_provider_organization_id,
  next_action,next_action_due_at
) select organization_id,'Forged managed source','managed_lead',null,'Forged',
  owner_assignment_id,owner_relationship_id,owner_provider_organization_id,
  created_by_membership_id,created_by_assignment_id,
  created_by_relationship_id,created_by_provider_organization_id,
  'Forged',now() + interval '1 day'
from public.general_sales_opportunities limit 1$$,
  '23514',null,'managed Lead source requires authoritative Lead lineage');
select throws_ok($$insert into public.general_sales_opportunities(
  organization_id,title,source_type,source_managed_lead_id,prospect_name,
  owner_assignment_id,owner_relationship_id,owner_provider_organization_id,
  created_by_membership_id,created_by_assignment_id,
  created_by_relationship_id,created_by_provider_organization_id,
  next_action,next_action_due_at
) select organization_id,'Forged manual lineage','manual',source_managed_lead_id,'Forged',
  owner_assignment_id,owner_relationship_id,owner_provider_organization_id,
  created_by_membership_id,created_by_assignment_id,
  created_by_relationship_id,created_by_provider_organization_id,
  'Forged',now() + interval '1 day'
from public.general_sales_opportunities where source_managed_lead_id is not null limit 1$$,
  '23514',null,'non-Lead sources cannot claim managed Lead lineage');
select throws_ok($$insert into public.general_sales_opportunities(
  organization_id,title,source_type,source_managed_lead_id,prospect_name,
  owner_assignment_id,owner_relationship_id,owner_provider_organization_id,
  created_by_membership_id,created_by_assignment_id,
  created_by_relationship_id,created_by_provider_organization_id,
  next_action,next_action_due_at
) select organization_id,'Duplicate','managed_lead',source_managed_lead_id,'Duplicate',
  owner_assignment_id,owner_relationship_id,owner_provider_organization_id,
  created_by_membership_id,created_by_assignment_id,
  created_by_relationship_id,created_by_provider_organization_id,
  'Duplicate',now() + interval '1 day'
from public.general_sales_opportunities where source_managed_lead_id is not null$$,
  '23505',null,'one Opportunity per managed Lead is enforced');
select is((select pg_catalog.count(*) from public.general_sales_opportunities), 1::bigint,
  'all rejected conversions leave zero Opportunity residue');
select is((select pg_catalog.count(*) from public.managed_lead_conversion_operations),
  1::bigint, 'all rejected conversions leave zero operation residue');

select * from finish();
rollback;

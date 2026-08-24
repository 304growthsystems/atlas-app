begin;
create extension if not exists pgtap;
select no_plan();

select has_function('public', 'get_managed_lead_portfolio', array['integer'],
  'bounded Managed Lead Portfolio projection exists');
select has_function('public', 'enter_managed_lead_portfolio_item', array['text'],
  'opaque Managed Lead Portfolio entry exists');
select function_privs_are('public', 'get_managed_lead_portfolio', array['integer'],
  'authenticated', array['EXECUTE'], 'projection is an authenticated RPC');
select function_privs_are('public', 'enter_managed_lead_portfolio_item', array['text'],
  'authenticated', array['EXECUTE'], 'entry is an authenticated RPC');
select ok(
  pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_function_result(
    'public.get_managed_lead_portfolio(integer)'::regprocedure
  )), 'contact') = 0,
  'provider projection exposes no contact fields'
);
select ok(
  pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_function_result(
    'public.get_managed_lead_portfolio(integer)'::regprocedure
  )), 'context') = 0,
  'provider projection exposes no context notes'
);

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
  ('fa100000-0000-4000-8000-000000000001','lead-portfolio-admin@example.com','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000002','lead-portfolio-sales@example.com','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000003','lead-portfolio-service@example.com','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000004','lead-portfolio-client@example.com','x','{}',now(),now());

insert into public.organizations(id,name,timezone,timezone_confirmed,status)
values
  ('fa200000-0000-4000-8000-000000000001','304 Lead Portfolio','UTC',true,'active'),
  ('fa200000-0000-4000-8000-000000000011','Managed Dental North','UTC',true,'active'),
  ('fa200000-0000-4000-8000-000000000012','Managed Dental Pending','UTC',false,'active'),
  ('fa200000-0000-4000-8000-000000000013','Managed Service Only','UTC',true,'active');

insert into public.organization_memberships(id,organization_id,user_id,role,status)
values
  ('fa300000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000001','owner','active'),
  ('fa300000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000002','salesperson','active'),
  ('fa300000-0000-4000-8000-000000000003','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000003','administrator','active'),
  ('fa300000-0000-4000-8000-000000000004','fa200000-0000-4000-8000-000000000011','fa100000-0000-4000-8000-000000000004','owner','active'),
  ('fa310000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000011','fa100000-0000-4000-8000-000000000001','administrator','archived'),
  ('fa310000-0000-4000-8000-000000000012','fa200000-0000-4000-8000-000000000012','fa100000-0000-4000-8000-000000000001','administrator','archived'),
  ('fa310000-0000-4000-8000-000000000013','fa200000-0000-4000-8000-000000000011','fa100000-0000-4000-8000-000000000002','salesperson','archived'),
  ('fa310000-0000-4000-8000-000000000014','fa200000-0000-4000-8000-000000000013','fa100000-0000-4000-8000-000000000003','administrator','archived');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
values
  ('fa100000-0000-4000-8000-000000000001','Lead Portfolio Admin','lead-portfolio-admin@example.com','fa200000-0000-4000-8000-000000000001','active'),
  ('fa100000-0000-4000-8000-000000000002','Lead Portfolio Sales','lead-portfolio-sales@example.com','fa200000-0000-4000-8000-000000000001','active'),
  ('fa100000-0000-4000-8000-000000000003','Service Only Operator','lead-portfolio-service@example.com','fa200000-0000-4000-8000-000000000001','active'),
  ('fa100000-0000-4000-8000-000000000004','Managed Client Owner','lead-portfolio-client@example.com','fa200000-0000-4000-8000-000000000011','active');

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values
  ('fa400000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000011',array['sales']::public.managed_service_scope[],'active'),
  ('fa400000-0000-4000-8000-000000000012','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000012',array['sales']::public.managed_service_scope[],'active'),
  ('fa400000-0000-4000-8000-000000000013','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000013',array['service_delivery']::public.managed_service_scope[],'active');

insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values
  ('fa500000-0000-4000-8000-000000000011','fa400000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000011','fa100000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000001','fa310000-0000-4000-8000-000000000011','administrator',array['sales']::public.managed_service_scope[],'active'),
  ('fa500000-0000-4000-8000-000000000012','fa400000-0000-4000-8000-000000000012','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000012','fa100000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000001','fa310000-0000-4000-8000-000000000012','administrator',array['sales']::public.managed_service_scope[],'active'),
  ('fa500000-0000-4000-8000-000000000013','fa400000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000011','fa100000-0000-4000-8000-000000000002','fa300000-0000-4000-8000-000000000002','fa310000-0000-4000-8000-000000000013','salesperson',array['sales']::public.managed_service_scope[],'active'),
  ('fa500000-0000-4000-8000-000000000014','fa400000-0000-4000-8000-000000000013','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000013','fa100000-0000-4000-8000-000000000003','fa300000-0000-4000-8000-000000000003','fa310000-0000-4000-8000-000000000014','administrator',array['service_delivery']::public.managed_service_scope[],'active');

insert into public.managed_leads(
  id,organization_id,provider_organization_id,managed_relationship_id,
  created_by_assignment_id,assigned_assignment_id,business_name,contact_name,
  contact_email,source_label,stage,next_follow_up_on
) values
  ('fa600000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000013','Atlas Dental','Private Contact','private1@example.com','Referral','follow_up',current_date - 1),
  ('fa600000-0000-4000-8000-000000000012','fa200000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000013','Northside Dental','Private Contact','private2@example.com','Referral','new',current_date + 3),
  ('fa600000-0000-4000-8000-000000000013','fa200000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000013','Future Dental','Private Contact','private3@example.com','Referral','new',current_date + 10),
  ('fa600000-0000-4000-8000-000000000014','fa200000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000011','Admin Dental','Private Contact','private4@example.com','Referral','qualified',current_date),
  ('fa600000-0000-4000-8000-000000000015','fa200000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000013','Closed Dental','Private Contact','private5@example.com','Referral','closed_lost',null),
  ('fa600000-0000-4000-8000-000000000016','fa200000-0000-4000-8000-000000000012','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000012','fa500000-0000-4000-8000-000000000012','fa500000-0000-4000-8000-000000000012','Pending Dental','Private Contact','private6@example.com','Referral','new',current_date),
  ('fa600000-0000-4000-8000-000000000017','fa200000-0000-4000-8000-000000000011','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000011','fa500000-0000-4000-8000-000000000013','Future Follow-up Dental','Private Contact','private7@example.com','Referral','follow_up',current_date + 10);

select pg_catalog.set_config(
  'atlas.test.outside_window_lead_key',
  public.managed_lead_key(
    'fa100000-0000-4000-8000-000000000001',
    'fa600000-0000-4000-8000-000000000017',
    'fa200000-0000-4000-8000-000000000011'
  ),
  true
);
select pg_catalog.set_config(
  'atlas.test.current_lead_key',
  public.managed_lead_key(
    'fa100000-0000-4000-8000-000000000001',
    'fa600000-0000-4000-8000-000000000011',
    'fa200000-0000-4000-8000-000000000011'
  ),
  true
);

set local request.jwt.claim.role = 'authenticated';
set local request.jwt.claim.sub = 'fa100000-0000-4000-8000-000000000001';
set local role authenticated;

select is((select pg_catalog.count(*) from public.get_managed_lead_portfolio(100)
  where item_key is not null), 4::bigint,
  'manager sees every new lead plus due and seven-day follow-up attention');
select is((select evaluated_relationship_count from public.get_managed_lead_portfolio(100)
  limit 1), 2, 'both current Sales relationships are evaluated');
select is((select evaluated_lead_count from public.get_managed_lead_portfolio(100)
  limit 1), 6, 'all active role-visible leads are evaluated, including later follow-up');
select is((select is_applicable from public.get_managed_lead_portfolio(100)
  limit 1), true, 'current Sales scope makes lead attention applicable');
select is((select evaluation_complete from public.get_managed_lead_portfolio(100)
  limit 1), false, 'unconfirmed Client timezone prevents a complete claim');
select is_empty($$select 1 from public.get_managed_lead_portfolio(100)
  where business_name in ('Pending Dental','Future Follow-up Dental','Closed Dental')$$,
  'pending-timezone, outside-window follow-up, and closed leads are absent');
select is((select attention_code from public.get_managed_lead_portfolio(100)
  where business_name = 'Future Dental'), 'new_lead'::text,
  'an untouched new lead remains actionable outside the follow-up window');
select ok((select pg_catalog.bool_and(
  managed_client_name <> 'Private Contact'
  and business_name not like '%@%'
) from public.get_managed_lead_portfolio(100) where item_key is not null),
  'provider attention contains no broad contact values');
select is((select is_truncated from public.get_managed_lead_portfolio(2)
  limit 1), true, 'bounded attention reports truncation');
select is((select evaluation_complete from public.get_managed_lead_portfolio(2)
  limit 1), false, 'truncated attention is never complete');
select throws_ok($$select * from public.enter_managed_lead_portfolio_item('msp1_forged')$$,
  '42501','MANAGED_LEAD_PORTFOLIO_ITEM_UNAVAILABLE','forged entry fails closed');
select throws_ok(pg_catalog.format($sql$select * from public.enter_managed_lead_portfolio_item(%L)$sql$,
  pg_catalog.current_setting('atlas.test.outside_window_lead_key')),
  '42501','MANAGED_LEAD_PORTFOLIO_ITEM_UNAVAILABLE','outside-window entry fails closed');
select is((select destination_kind
    from public.enter_managed_lead_portfolio_item(
      pg_catalog.current_setting('atlas.test.current_lead_key')
    )),
  'managed_lead'::text,
  'exact current attention enters the managed lead workspace');
reset role;
select is((select active_organization_id from public.profiles
  where id='fa100000-0000-4000-8000-000000000001'),
  'fa200000-0000-4000-8000-000000000011'::uuid,
  'entry selects the exact managed Client');
update public.profiles set active_organization_id='fa200000-0000-4000-8000-000000000001',
  active_managed_service_assignment_id=null
where id='fa100000-0000-4000-8000-000000000001';

set local request.jwt.claim.sub = 'fa100000-0000-4000-8000-000000000002';
set local role authenticated;
select is((select pg_catalog.count(*) from public.get_managed_lead_portfolio(100)
  where item_key is not null), 3::bigint,
  'Salesperson sees their own new, due, and upcoming leads');
select is((select evaluated_lead_count from public.get_managed_lead_portfolio(100)
  limit 1), 4, 'Salesperson evaluation includes only their active assigned leads');
select is((select evaluation_complete from public.get_managed_lead_portfolio(100)
  limit 1), true, 'Salesperson current Sales window is complete');
select is_empty($$select 1 from public.get_managed_lead_portfolio(100)
  where business_name = 'Admin Dental'$$,
  'Salesperson cannot infer a manager-assigned lead');
reset role;

set local request.jwt.claim.sub = 'fa100000-0000-4000-8000-000000000003';
set local role authenticated;
select ok((select item_key is null
    and not is_applicable
    and evaluated_relationship_count = 0
    and evaluated_lead_count = 0
    and not is_truncated
    and evaluation_complete
  from public.get_managed_lead_portfolio(100)
  limit 1),
  'operator without current Sales scope receives an explicit non-applicable sentinel');
reset role;

set local request.jwt.claim.sub = 'fa100000-0000-4000-8000-000000000004';
set local role authenticated;
select throws_ok($$select * from public.get_managed_lead_portfolio(100)$$,
  '42501','NOT_AUTHORIZED','direct Client actor cannot inspect provider Sales applicability');
reset role;

update public.managed_service_operator_assignments
set status='revoked', revoked_at=pg_catalog.transaction_timestamp(), version=version+1
where id='fa500000-0000-4000-8000-000000000013';
set local request.jwt.claim.sub = 'fa100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select evaluation_complete from public.get_managed_lead_portfolio(100)
  limit 1), false, 'stranded active leads prevent a complete manager claim');
select is_empty($$select 1 from public.get_managed_lead_portfolio(100)
  where business_name = 'Atlas Dental'$$,
  'revoked assignee lead is not projected with stale authority');
select throws_ok(pg_catalog.format($sql$select * from public.enter_managed_lead_portfolio_item(%L)$sql$,
  pg_catalog.current_setting('atlas.test.current_lead_key')),
  '42501','MANAGED_LEAD_PORTFOLIO_ITEM_UNAVAILABLE','revoked assignee prevents focused entry');
reset role;

select * from finish();
rollback;

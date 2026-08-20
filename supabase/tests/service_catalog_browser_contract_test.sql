begin;
create extension if not exists pgtap;
select no_plan();

select has_function('public','get_service_catalog',array['uuid','text','integer'],'browser-safe catalog read exists');
select has_function('public','create_service_catalog_entry',array['uuid','uuid','text','text','text'],'browser-safe create exists');
select has_function('public','update_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid','text','text'],'stale-safe catalog update exists');
select has_function('public','activate_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid'],'stale-safe catalog activation exists');
select has_function('public','retire_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid'],'stale-safe catalog retirement exists');
select has_function('public','create_client_service_from_catalog',array['uuid','uuid','uuid','text'],'UUID-free catalog assignment exists');
select is(
  pg_catalog.pg_get_function_result('public.get_service_catalog(uuid,text,integer)'::regprocedure),
  'TABLE(service_code text, name text, description text, status text, created_at timestamp with time zone, updated_at timestamp with time zone, can_edit boolean, can_activate boolean, can_retire boolean)',
  'catalog read result has no UUID column'
);
select is(
  pg_catalog.pg_get_function_result('public.update_service_catalog_entry(uuid,text,timestamp with time zone,uuid,text,text)'::regprocedure),
  'TABLE(service_code text, name text, description text, status text, created_at timestamp with time zone, updated_at timestamp with time zone, replayed boolean)',
  'catalog command result has no UUID column'
);
select is(
  pg_catalog.pg_get_function_result('public.create_client_service_from_catalog(uuid,uuid,uuid,text)'::regprocedure),
  'TABLE(service_code text, status text, replayed boolean)',
  'catalog assignment result has no UUID column'
);
select function_privs_are('public',function_name,arg_types,'authenticated',array['EXECUTE'],function_name||' is authenticated-only callable')
from (values
  ('get_service_catalog',array['uuid','text','integer']::text[]),
  ('create_service_catalog_entry',array['uuid','uuid','text','text','text']::text[]),
  ('update_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid','text','text']::text[]),
  ('activate_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid']::text[]),
  ('retire_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid']::text[]),
  ('create_client_service_from_catalog',array['uuid','uuid','uuid','text']::text[])
) functions(function_name,arg_types);
select function_privs_are('public',function_name,arg_types,'service_role',array[]::text[],function_name||' gives service_role no authority')
from (values
  ('get_service_catalog',array['uuid','text','integer']::text[]),
  ('create_service_catalog_entry',array['uuid','uuid','text','text','text']::text[]),
  ('update_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid','text','text']::text[]),
  ('activate_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid']::text[]),
  ('retire_service_catalog_entry',array['uuid','text','timestamp with time zone','uuid']::text[]),
  ('create_client_service_from_catalog',array['uuid','uuid','uuid','text']::text[])
) functions(function_name,arg_types);

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('e8100000-0000-4000-8000-000000000001','owner-catalog-ui@example.com','x','{}',now(),now()),
 ('e8100000-0000-4000-8000-000000000002','manager-catalog-ui@example.com','x','{}',now(),now()),
 ('e8100000-0000-4000-8000-000000000003','designer-catalog-ui@example.com','x','{}',now(),now()),
 ('e8100000-0000-4000-8000-000000000004','finance-catalog-ui@example.com','x','{}',now(),now()),
 ('e8100000-0000-4000-8000-000000000005','external-catalog-ui@example.com','x','{}',now(),now()),
 ('e8100000-0000-4000-8000-000000000006','other-owner-catalog-ui@example.com','x','{}',now(),now());
insert into public.organizations(id,name) values
 ('e8200000-0000-4000-8000-000000000001','Catalog UI A'),
 ('e8200000-0000-4000-8000-000000000002','Catalog UI B');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('e8300000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000001','e8100000-0000-4000-8000-000000000001','owner','active'),
 ('e8300000-0000-4000-8000-000000000002','e8200000-0000-4000-8000-000000000001','e8100000-0000-4000-8000-000000000002','sales_manager','active'),
 ('e8300000-0000-4000-8000-000000000003','e8200000-0000-4000-8000-000000000001','e8100000-0000-4000-8000-000000000003','designer','active'),
 ('e8300000-0000-4000-8000-000000000004','e8200000-0000-4000-8000-000000000001','e8100000-0000-4000-8000-000000000004','finance','active'),
 ('e8300000-0000-4000-8000-000000000005','e8200000-0000-4000-8000-000000000001','e8100000-0000-4000-8000-000000000005','advertiser','active'),
 ('e8300000-0000-4000-8000-000000000006','e8200000-0000-4000-8000-000000000002','e8100000-0000-4000-8000-000000000006','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
select membership.user_id,'Catalog UI',actor.email,membership.organization_id,'active'
from public.organization_memberships as membership
join auth.users as actor on actor.id=membership.user_id
where membership.id::text like 'e83%';
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('e8300000-0000-4000-8000-000000000007','e8200000-0000-4000-8000-000000000002','e8100000-0000-4000-8000-000000000001','owner','active');
insert into public.service_definitions(
  id,organization_id,code,name,description,status,created_at,updated_at
) values
 ('e8400000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000001','active_service','Active Service','Active description','active','2028-01-01','2028-01-01'),
 ('e8400000-0000-4000-8000-000000000002','e8200000-0000-4000-8000-000000000001','draft_service','Draft Service','Draft description','draft','2028-01-01','2028-01-01'),
 ('e8400000-0000-4000-8000-000000000003','e8200000-0000-4000-8000-000000000001','retired_service','Retired Service','Retired description','retired','2028-01-01','2028-01-01'),
 ('e8400000-0000-4000-8000-000000000004','e8200000-0000-4000-8000-000000000001','stale_service','Stale Service','Original description','draft','2028-01-01','2028-01-02'),
 ('e8400000-0000-4000-8000-000000000005','e8200000-0000-4000-8000-000000000002','draft_service','Foreign Draft','Foreign description','draft','2028-01-01','2028-01-01'),
 ('e8400000-0000-4000-8000-000000000006','e8200000-0000-4000-8000-000000000001','community_connect','304 Community Connect',null,'active','2028-01-01','2028-01-01');
insert into public.clients(
  id,organization_id,name,normalized_name,status,
  primary_account_owner_membership_id
) values(
  'e8600000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000001',
  'Catalog Assignment Client','catalog assignment client','active',
  'e8300000-0000-4000-8000-000000000001'
);
insert into public.clients(
  id,organization_id,name,normalized_name,status,
  primary_account_owner_membership_id
) values(
  'e8600000-0000-4000-8000-000000000002',
  'e8200000-0000-4000-8000-000000000002',
  'Foreign Catalog Client','foreign catalog client','active',
  'e8300000-0000-4000-8000-000000000006'
);

set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100)),5::bigint,'Owner sees every local catalog state');
select ok((select pg_catalog.bool_and(can_edit and can_retire) from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100) where status='draft'),'Owner receives both projected draft lifecycle capabilities');
select ok((select not can_edit and not can_activate and not can_retire from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100) where service_code='community_connect'),'managed Community Connect identity exposes no impossible catalog mutations');
select ok((select pg_catalog.row_to_json(catalog)::text !~ 'e8400000' from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100) as catalog limit 1),'read payload contains no private Definition UUID');
select throws_ok($$select * from public.get_service_catalog('e8200000-0000-4000-8000-000000000002','all',100)$$,'42501','NOT_AUTHORIZED','foreign Organization read fails closed');
reset role;

update public.profiles set active_organization_id='e8200000-0000-4000-8000-000000000002'
where id='e8100000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_service_catalog('e8200000-0000-4000-8000-000000000002','all',100)),1::bigint,'active multi-membership user reads only the selected Organization');
select throws_ok($$select * from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','former selected Organization fails closed for a multi-member user');
select throws_ok($$select * from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000009','e8600000-0000-4000-8000-000000000001','active_service')$$,'42501','NOT_AUTHORIZED','catalog assignment rechecks selected Organization');
reset role;
update public.profiles set active_organization_id='e8200000-0000-4000-8000-000000000001'
where id='e8100000-0000-4000-8000-000000000001';

update public.organization_memberships set status='archived'
where id='e8300000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','inactive selected Membership is denied');
reset role;
update public.organization_memberships set status='active'
where id='e8300000-0000-4000-8000-000000000001';
update public.profiles set status='archived'
where id='e8100000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','inactive Profile is denied');
reset role;
update public.profiles set status='active'
where id='e8100000-0000-4000-8000-000000000001';
update public.organizations set status='archived'
where id='e8200000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','inactive selected Organization is denied');
reset role;
update public.organizations set status='active'
where id='e8200000-0000-4000-8000-000000000001';

set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000003';
select results_eq($$select service_code from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100)$$,array['community_connect','active_service']::text[],'Designer receives Active identity only even for all scope');
reset role;
set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000004';
select results_eq($$select status from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100) order by status$$,array['active','active','retired']::text[],'Finance receives Active and Retired only');
reset role;
set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000005';
select throws_ok($$select * from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','external role is denied');
select throws_ok($$select * from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000010','e8600000-0000-4000-8000-000000000001','active_service')$$,'42501','NOT_AUTHORIZED','external role cannot assign a catalog Service');
reset role;

set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select is((select status from public.create_service_catalog_entry('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000001','created_service','Created Service',null)),'draft','Owner creates a draft through the browser contract');
select ok((select replayed from public.create_service_catalog_entry('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000001','created_service','Created Service',null)),'create exact retry replays');
select throws_ok($$select * from public.update_service_catalog_entry('e8200000-0000-4000-8000-000000000001','stale_service','2028-01-01','e8500000-0000-4000-8000-000000000002','Stale Service Updated',null)$$,'40001','SERVICE_DEFINITION_STALE','stale details mutation fails explicitly');
reset role;
select is((select count(*) from public.service_definition_operations where operation_id='e8500000-0000-4000-8000-000000000002'),0::bigint,'stale failure consumes no operation identity');

set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select is((select name from public.update_service_catalog_entry('e8200000-0000-4000-8000-000000000001','stale_service','2028-01-02','e8500000-0000-4000-8000-000000000002','Stale Service Updated',null)),'Stale Service Updated','failed operation identity is reusable with current version');
select throws_ok($$select * from public.update_service_catalog_entry('e8200000-0000-4000-8000-000000000001','stale_service','2028-01-02','e8500000-0000-4000-8000-000000000002','Changed Retry',null)$$,'55000','SERVICE_DEFINITION_OPERATION_CONFLICT','changed operation reuse conflicts');
select is((select status from public.activate_service_catalog_entry('e8200000-0000-4000-8000-000000000001','draft_service','2028-01-01','e8500000-0000-4000-8000-000000000003')),'active','Owner activates a current draft');
select is((select status from public.retire_service_catalog_entry('e8200000-0000-4000-8000-000000000001','draft_service',(select updated_at from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100) where service_code='draft_service'),'e8500000-0000-4000-8000-000000000004')),'retired','Owner retires the active Service');
select ok((select replayed and status='active' from public.activate_service_catalog_entry('e8200000-0000-4000-8000-000000000001','draft_service','2028-01-01','e8500000-0000-4000-8000-000000000003')),'exact activation replay precedes later state checks and preserves first snapshot');
select is((select status from public.retire_service_catalog_entry('e8200000-0000-4000-8000-000000000001','created_service',(select updated_at from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100) where service_code='created_service'),'e8500000-0000-4000-8000-000000000005')),'retired','Owner can retire a draft directly');
select is((select status from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000008','e8600000-0000-4000-8000-000000000001','active_service')),'draft','catalog assignment resolves Service code authoritatively');
select ok((select pg_catalog.row_to_json(assignment)::text !~ 'e8400000|e8600000' from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000008','e8600000-0000-4000-8000-000000000001','active_service') as assignment),'catalog assignment replay returns no private Client or Definition UUID');
select throws_ok($$select * from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000008','e8600000-0000-4000-8000-000000000001','community_connect')$$,'55000','CLIENT_SERVICE_OPERATION_CONFLICT','changed catalog assignment replay conflicts');
select throws_ok($$select * from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000008','e8600000-0000-4000-8000-000000000001','missing_service')$$,'55000','CLIENT_SERVICE_OPERATION_CONFLICT','changed catalog assignment replay conflicts before unknown Service resolution');
select throws_ok($$select * from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000011','e8600000-0000-4000-8000-000000000002','active_service')$$,'55000','CLIENT_SERVICE_CLIENT_INACTIVE','foreign Client identity fails closed');
select throws_ok($$select * from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000012','e8600000-0000-4000-8000-000000000001','retired_service')$$,'55000','CLIENT_SERVICE_DEFINITION_INACTIVE','inactive catalog definition cannot be assigned');
reset role;
update public.organization_memberships set role='designer'
where id='e8300000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.create_service_catalog_entry('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000001','created_service','Created Service',null)$$,'42501','NOT_AUTHORIZED','exact replay reauthorizes current role');
reset role;
update public.organization_memberships set role='owner'
where id='e8300000-0000-4000-8000-000000000001';
update public.profiles set active_organization_id='e8200000-0000-4000-8000-000000000002'
where id='e8100000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.create_service_catalog_entry('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000001','created_service','Created Service',null)$$,'42501','NOT_AUTHORIZED','exact replay reauthorizes current selected Organization');
reset role;
update public.profiles set active_organization_id='e8200000-0000-4000-8000-000000000001'
where id='e8100000-0000-4000-8000-000000000001';

set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000002';
select lives_ok($$select * from public.create_service_catalog_entry('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000006','manager_service','Manager Service',null)$$,'Sales Manager can create a draft');
select throws_ok($$select * from public.activate_service_catalog_entry('e8200000-0000-4000-8000-000000000001','manager_service',(select updated_at from public.get_service_catalog('e8200000-0000-4000-8000-000000000001','all',100) where service_code='manager_service'),'e8500000-0000-4000-8000-000000000007')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot activate');
reset role;

set local role authenticated;
set local "request.jwt.claim.sub"='e8100000-0000-4000-8000-000000000003';
select throws_ok($$select * from public.create_client_service_from_catalog('e8200000-0000-4000-8000-000000000001','e8500000-0000-4000-8000-000000000013','e8600000-0000-4000-8000-000000000001','community_connect')$$,'42501','NOT_AUTHORIZED','Designer cannot assign a catalog Service');
reset role;

select is((select count(*) from public.service_definition_operations where operation_id::text like 'e85%'),6::bigint,'successful first commands alone create replay evidence');
select is((select count(*) from public.service_definition_events event join public.service_definition_operations operation on operation.service_definition_event_id=event.id where operation.operation_id::text like 'e85%'),6::bigint,'every successful browser command has exact immutable event lineage');

select * from finish();
rollback;

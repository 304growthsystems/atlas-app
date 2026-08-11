begin;
create extension if not exists pgtap;
select no_plan();

select has_function('public','get_client',array['uuid','uuid'],'exact Client read exists');
select has_function('public','get_client_service',array['uuid','uuid','uuid'],'exact Client Service read exists');
select has_function('public','get_service_obligation',array['uuid','uuid','uuid'],'exact Obligation read exists');

select is(
  pg_catalog.pg_get_function_result('public.get_client(uuid,uuid)'::regprocedure),
  'TABLE(client_id uuid, name text, status text, primary_account_owner_display_name text, has_account_owner boolean, is_advertiser boolean, advertiser_status text, created_at timestamp with time zone, updated_at timestamp with time zone, can_edit boolean, can_assign_owner boolean, can_archive boolean)',
  'exact Client DTO matches the accepted directory projection'
);
select is(
  pg_catalog.pg_get_function_result('public.get_client_service(uuid,uuid,uuid)'::regprocedure),
  'TABLE(client_service_id uuid, service_definition_id uuid, service_code text, service_name text, status text, started_on date, ended_on date, primary_owner_display_name text, has_primary_owner boolean, primary_owner_inactive boolean, created_at timestamp with time zone, updated_at timestamp with time zone, can_assign_owner boolean, can_activate boolean, can_pause boolean, can_resume boolean, can_end boolean)',
  'exact Client Service DTO matches the accepted list projection'
);
select is(
  pg_catalog.pg_get_function_result('public.get_service_obligation(uuid,uuid,uuid)'::regprocedure),
  'TABLE(service_obligation_id uuid, code text, title text, description text, status text, schedule_type text, anchor_on date, next_due_on date, created_at timestamp with time zone, updated_at timestamp with time zone, can_edit boolean, can_activate boolean, can_retire boolean)',
  'exact Obligation DTO matches the accepted list projection'
);

select function_privs_are('public',function_name,arg_types,'authenticated',array['EXECUTE'],function_name||' is authenticated-only callable')
from (values
  ('get_client',array['uuid','uuid']::text[]),
  ('get_client_service',array['uuid','uuid','uuid']::text[]),
  ('get_service_obligation',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);
select function_privs_are('public',function_name,arg_types,'anon',array[]::text[],function_name||' denies anon')
from (values
  ('get_client',array['uuid','uuid']::text[]),
  ('get_client_service',array['uuid','uuid','uuid']::text[]),
  ('get_service_obligation',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid=signature::regprocedure),'postgres',signature||' is postgres-owned')
from (values
  ('public.get_client(uuid,uuid)'),
  ('public.get_client_service(uuid,uuid,uuid)'),
  ('public.get_service_obligation(uuid,uuid,uuid)')
) functions(signature);
select ok((select prosecdef and provolatile='v' and proconfig=array['search_path=""']::text[] from pg_catalog.pg_proc where oid=signature::regprocedure),signature||' is PostgREST-compatible volatile SECURITY DEFINER with empty search_path')
from (values
  ('public.get_client(uuid,uuid)'),
  ('public.get_client_service(uuid,uuid,uuid)'),
  ('public.get_service_obligation(uuid,uuid,uuid)')
) functions(signature);

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('a4100000-0000-4000-8000-000000000001','owner-g4a@example.com','x','{}',now(),now()),
 ('a4100000-0000-4000-8000-000000000002','admin-g4a@example.com','x','{}',now(),now()),
 ('a4100000-0000-4000-8000-000000000003','manager-g4a@example.com','x','{}',now(),now()),
 ('a4100000-0000-4000-8000-000000000004','sales-g4a@example.com','x','{}',now(),now()),
 ('a4100000-0000-4000-8000-000000000005','finance-g4a@example.com','x','{}',now(),now()),
 ('a4100000-0000-4000-8000-000000000006','designer-g4a@example.com','x','{}',now(),now()),
 ('a4100000-0000-4000-8000-000000000007','external-g4a@example.com','x','{}',now(),now()),
 ('a4100000-0000-4000-8000-000000000008','other-owner-g4a@example.com','x','{}',now(),now());
insert into public.organizations(id,name,timezone) values
 ('a4200000-0000-4000-8000-000000000001','G4A A','America/New_York'),
 ('a4200000-0000-4000-8000-000000000002','G4A B','America/Chicago');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('a4300000-0000-4000-8000-000000000001','a4200000-0000-4000-8000-000000000001','a4100000-0000-4000-8000-000000000001','owner','active'),
 ('a4300000-0000-4000-8000-000000000002','a4200000-0000-4000-8000-000000000001','a4100000-0000-4000-8000-000000000002','administrator','active'),
 ('a4300000-0000-4000-8000-000000000003','a4200000-0000-4000-8000-000000000001','a4100000-0000-4000-8000-000000000003','sales_manager','active'),
 ('a4300000-0000-4000-8000-000000000004','a4200000-0000-4000-8000-000000000001','a4100000-0000-4000-8000-000000000004','salesperson','active'),
 ('a4300000-0000-4000-8000-000000000005','a4200000-0000-4000-8000-000000000001','a4100000-0000-4000-8000-000000000005','finance','active'),
 ('a4300000-0000-4000-8000-000000000006','a4200000-0000-4000-8000-000000000001','a4100000-0000-4000-8000-000000000006','designer','active'),
 ('a4300000-0000-4000-8000-000000000007','a4200000-0000-4000-8000-000000000001','a4100000-0000-4000-8000-000000000007','advertiser','active'),
 ('a4300000-0000-4000-8000-000000000008','a4200000-0000-4000-8000-000000000002','a4100000-0000-4000-8000-000000000008','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('a4100000-0000-4000-8000-000000000001','G4A Owner','owner-g4a@example.com','a4200000-0000-4000-8000-000000000001','active'),
 ('a4100000-0000-4000-8000-000000000002','G4A Admin','admin-g4a@example.com','a4200000-0000-4000-8000-000000000001','active'),
 ('a4100000-0000-4000-8000-000000000003','G4A Manager','manager-g4a@example.com','a4200000-0000-4000-8000-000000000001','active'),
 ('a4100000-0000-4000-8000-000000000004','G4A Sales','sales-g4a@example.com','a4200000-0000-4000-8000-000000000001','active'),
 ('a4100000-0000-4000-8000-000000000005','G4A Finance','finance-g4a@example.com','a4200000-0000-4000-8000-000000000001','active'),
 ('a4100000-0000-4000-8000-000000000006','G4A Designer','designer-g4a@example.com','a4200000-0000-4000-8000-000000000001','active'),
 ('a4100000-0000-4000-8000-000000000007','G4A External','external-g4a@example.com','a4200000-0000-4000-8000-000000000001','active'),
 ('a4100000-0000-4000-8000-000000000008','G4A Other Owner','other-owner-g4a@example.com','a4200000-0000-4000-8000-000000000002','active')
on conflict(id) do update set display_name=excluded.display_name,active_organization_id=excluded.active_organization_id,status=excluded.status;
insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
 ('a4400000-0000-4000-8000-000000000001','a4200000-0000-4000-8000-000000000001','G4A Assigned Client','g4a assigned client','active','a4300000-0000-4000-8000-000000000004'),
 ('a4400000-0000-4000-8000-000000000002','a4200000-0000-4000-8000-000000000001','G4A Unassigned Client','g4a unassigned client','active',null),
 ('a4400000-0000-4000-8000-000000000003','a4200000-0000-4000-8000-000000000002','G4A Other Client','g4a other client','active','a4300000-0000-4000-8000-000000000008');
insert into public.service_definitions(id,organization_id,code,name,status) values
 ('a4500000-0000-4000-8000-000000000001','a4200000-0000-4000-8000-000000000001','g4a_service','G4A Website Care','active'),
 ('a4500000-0000-4000-8000-000000000002','a4200000-0000-4000-8000-000000000002','g4a_other','G4A Other Service','active');
insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on) values
 ('a4600000-0000-4000-8000-000000000001','a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4500000-0000-4000-8000-000000000001','active','a4300000-0000-4000-8000-000000000001',current_date-10),
 ('a4600000-0000-4000-8000-000000000002','a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000002','a4500000-0000-4000-8000-000000000001','active','a4300000-0000-4000-8000-000000000001',current_date-10),
 ('a4600000-0000-4000-8000-000000000003','a4200000-0000-4000-8000-000000000002','a4400000-0000-4000-8000-000000000003','a4500000-0000-4000-8000-000000000002','active','a4300000-0000-4000-8000-000000000008',current_date-10);
insert into public.service_obligations(id,organization_id,client_service_id,code,title,description,status,schedule_type,anchor_on) values
 ('a4700000-0000-4000-8000-000000000001','a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','monthly_review','Monthly Review','Review delivery.','active','monthly','2028-01-31'),
 ('a4700000-0000-4000-8000-000000000002','a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000002','other_review','Other Review',null,'active','weekly','2028-01-01'),
 ('a4700000-0000-4000-8000-000000000003','a4200000-0000-4000-8000-000000000002','a4600000-0000-4000-8000-000000000003','tenant_review','Tenant Review',null,'active','one_time','2028-01-01');

set local role authenticated; set local "request.jwt.claim.sub"='a4100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001')),1::bigint,'Owner reads exact Client');
select is((select count(*) from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001')),1::bigint,'Owner reads exact parent-bound Service');
select is((select count(*) from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','a4700000-0000-4000-8000-000000000001')),1::bigint,'Owner reads exact parent-bound Obligation');
select is((select name from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001')),(select name from public.get_clients('a4200000-0000-4000-8000-000000000001','all',100) where client_id='a4400000-0000-4000-8000-000000000001'),'exact Client identity matches list visibility');
select is((select service_name from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001')),(select service_name from public.get_client_services('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','all',100) where client_service_id='a4600000-0000-4000-8000-000000000001'),'exact Service identity matches list visibility');
select is((select title from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','a4700000-0000-4000-8000-000000000001')),(select title from public.get_service_obligations('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','all',100) where service_obligation_id='a4700000-0000-4000-8000-000000000001'),'exact Obligation identity matches list visibility');
select is((select count(*) from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000009999')),0::bigint,'missing Client is safely empty');
select is((select count(*) from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000002','a4600000-0000-4000-8000-000000000001')),0::bigint,'mismatched Service parent is safely empty');
select is((select count(*) from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000002','a4700000-0000-4000-8000-000000000001')),0::bigint,'mismatched Obligation parent is safely empty');
select throws_ok($$select * from public.get_client('a4200000-0000-4000-8000-000000000001',null)$$,'22023','CLIENT_INVALID_INPUT','null Client ID rejected');
reset role;

set local role authenticated; set local "request.jwt.claim.sub"='a4100000-0000-4000-8000-000000000002';
select is((select count(*) from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001')),1::bigint,'Administrator reads Client');
select is((select count(*) from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001')),1::bigint,'Administrator reads Service');
select is((select count(*) from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','a4700000-0000-4000-8000-000000000001')),1::bigint,'Administrator reads Obligation'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='a4100000-0000-4000-8000-000000000003';
select is((select count(*) from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001')),1::bigint,'Sales Manager reads Client');
select is((select count(*) from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001')),1::bigint,'Sales Manager reads Service');
select is((select count(*) from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','a4700000-0000-4000-8000-000000000001')),1::bigint,'Sales Manager reads Obligation'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='a4100000-0000-4000-8000-000000000005';
select ok((select not can_edit and not can_assign_owner and not can_archive from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001')),'Finance receives safe Client capabilities');
select is((select count(*) from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001')),1::bigint,'Finance reads accepted Service identity');
select throws_ok($$select * from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','a4700000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','Finance is denied Obligation detail'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='a4100000-0000-4000-8000-000000000004';
select is((select count(*) from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001')),1::bigint,'assigned Salesperson reads Client');
select is((select count(*) from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001')),1::bigint,'assigned Salesperson reads active Service');
select is((select count(*) from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','a4700000-0000-4000-8000-000000000001')),1::bigint,'assigned Salesperson reads active Obligation');
select is((select count(*) from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000002')),0::bigint,'Salesperson gets no unassigned Client oracle');
select is((select count(*) from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000002','a4600000-0000-4000-8000-000000000002')),0::bigint,'Salesperson gets no unassigned Service oracle');
select is((select count(*) from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000002','a4700000-0000-4000-8000-000000000002')),0::bigint,'Salesperson gets no unassigned Obligation oracle'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='a4100000-0000-4000-8000-000000000006';
select is((select count(*) from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001')),0::bigint,'Designer receives no Client detail');
select is((select count(*) from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001')),0::bigint,'Designer receives no Service detail');
select throws_ok($$select * from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','a4700000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','Designer is denied Obligation detail'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='a4100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_client('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','external actor denied Client');
select throws_ok($$select * from public.get_client_service('a4200000-0000-4000-8000-000000000001','a4400000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','external actor denied Service');
select throws_ok($$select * from public.get_service_obligation('a4200000-0000-4000-8000-000000000001','a4600000-0000-4000-8000-000000000001','a4700000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','external actor denied Obligation'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='a4100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_client('a4200000-0000-4000-8000-000000000002','a4400000-0000-4000-8000-000000000003')$$,'42501','NOT_AUTHORIZED','cross-tenant Client request is denied before identity disclosure');
select throws_ok($$select * from public.get_client_service('a4200000-0000-4000-8000-000000000002','a4400000-0000-4000-8000-000000000003','a4600000-0000-4000-8000-000000000003')$$,'42501','NOT_AUTHORIZED','cross-tenant Service request is denied before identity disclosure');
select throws_ok($$select * from public.get_service_obligation('a4200000-0000-4000-8000-000000000002','a4600000-0000-4000-8000-000000000003','a4700000-0000-4000-8000-000000000003')$$,'42501','NOT_AUTHORIZED','cross-tenant Obligation request is denied before identity disclosure'); reset role;

select * from finish();
rollback;

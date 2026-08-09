begin;
create extension if not exists pgtap;
select no_plan();

-- Exact schema, lineage, lifecycle, and least-privilege boundary.
select has_table('public','service_definitions','Service Definition catalog exists');
select columns_are('public','service_definitions',array[
  'id','organization_id','code','name','description','status','created_at','updated_at'
],'Service Definition columns are exact and contain no Client/commercial/configuration fields');
select col_type_is('public','service_definitions','id','uuid','definition id is uuid');
select col_type_is('public','service_definitions','organization_id','uuid','definition Organization is uuid');
select col_type_is('public','service_definitions','code','text','definition code is text');
select col_type_is('public','service_definitions','name','text','definition name is text');
select col_type_is('public','service_definitions','description','text','definition description is text');
select col_type_is('public','service_definitions','status','text','definition status is closed text');
select col_type_is('public','service_definitions','created_at','timestamp with time zone','definition creation is timestamptz');
select col_type_is('public','service_definitions','updated_at','timestamp with time zone','definition update is timestamptz');
select col_not_null('public','service_definitions','id','definition id is required');
select col_not_null('public','service_definitions','organization_id','definition Organization is required');
select col_not_null('public','service_definitions','code','definition code is required');
select col_not_null('public','service_definitions','name','definition name is required');
select col_is_null('public','service_definitions','description','definition description is nullable');
select col_not_null('public','service_definitions','status','definition status is required');
select col_has_default('public','service_definitions','id','definition id is generated');
select col_has_default('public','service_definitions','status','definition status defaults');
select col_default_is('public','service_definitions','status','draft','new definitions default draft');
select col_has_default('public','service_definitions','created_at','creation timestamp defaults');
select col_has_default('public','service_definitions','updated_at','update timestamp defaults');
select hasnt_column('public','service_definitions','client_id','catalog has no Client enrollment');
select hasnt_column('public','service_definitions','price','catalog has no price');
select hasnt_column('public','service_definitions','currency','catalog has no currency');
select hasnt_column('public','service_definitions','configuration','catalog has no generic configuration');
select hasnt_column('public','service_definitions','cadence','catalog has no delivery cadence');
select fk_ok('public','service_definitions',array['organization_id'],'public','organizations',array['id'],'definition belongs to Organization');
select has_index('public','service_definitions','service_definitions_organization_id_key','tenant identity is unique');
select has_index('public','service_definitions','service_definitions_organization_code_key','code is Organization-unique');
select has_index('public','service_definitions','service_definitions_organization_status_name_code_idx','projected status/name read is supported');
select has_trigger('public','service_definitions','service_definitions_validate_mutation','definition lifecycle and code are guarded after timestamp handling');
select has_trigger('public','service_definitions','service_definitions_set_updated_at','definition uses repository timestamp convention');

select has_table('public','service_definition_events','definition events exist');
select columns_are('public','service_definition_events',array[
  'id','organization_id','service_definition_id','actor_membership_id',
  'event_type','previous_values','new_values','created_at'
],'definition event columns are exact');
select fk_ok('public','service_definition_events',array['organization_id','service_definition_id'],'public','service_definitions',array['organization_id','id'],'events have same-Organization definition lineage');
select fk_ok('public','service_definition_events',array['organization_id','actor_membership_id'],'public','organization_memberships',array['organization_id','id'],'events have same-Organization actor lineage');
select has_index('public','service_definition_events','service_definition_events_definition_chronology_idx','event chronology is indexed');
select has_trigger('public','service_definition_events','service_definition_events_reject_mutation','events reject mutation');

select has_table('public','service_definition_operations','definition operations exist');
select columns_are('public','service_definition_operations',array[
  'organization_id','operation_id','service_definition_id','command_type',
  'request_fingerprint_sha256_checksum','service_definition_event_id',
  'result_snapshot','created_at'
],'definition operation columns are exact');
select fk_ok('public','service_definition_operations',array['organization_id','service_definition_id'],'public','service_definitions',array['organization_id','id'],'operations have same-Organization definition lineage');
select fk_ok('public','service_definition_operations',array['organization_id','service_definition_id','service_definition_event_id'],'public','service_definition_events',array['organization_id','service_definition_id','id'],'operations have exact event lineage');
select has_index('public','service_definition_operations','service_definition_operations_pkey','Organization operation UUID is replay key');
select has_index('public','service_definition_operations','service_definition_operations_definition_chronology_idx','operation chronology is indexed');
select has_trigger('public','service_definition_operations','service_definition_operations_reject_mutation','operations reject mutation');

select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.service_definitions'::regclass),'definition RLS is enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.service_definition_events'::regclass),'event RLS is enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.service_definition_operations'::regclass),'operation RLS is enabled');
select policies_are('public','service_definitions',array[]::text[],'definitions have zero direct policies');
select policies_are('public','service_definition_events',array[]::text[],'events have zero direct policies');
select policies_are('public','service_definition_operations',array[]::text[],'operations have zero direct policies');
select table_privs_are('public',table_name,role_name,array[]::text[],role_name||' has zero direct privileges on '||table_name)
from (values ('service_definitions'),('service_definition_events'),('service_definition_operations')) tables(table_name)
cross join (values ('anon'),('authenticated'),('service_role')) roles(role_name);
select ok(not exists(
  select 1 from pg_catalog.pg_class relation
  cross join lateral pg_catalog.aclexplode(
    coalesce(relation.relacl, pg_catalog.acldefault('r',relation.relowner))
  ) privilege
  where relation.oid=('public.'||table_name)::regclass
    and privilege.grantee=0
), 'PUBLIC has zero direct privileges on '||table_name)
from (values ('service_definitions'),('service_definition_events'),('service_definition_operations')) tables(table_name);
select is((select pg_catalog.pg_get_userbyid(relowner) from pg_catalog.pg_class where oid=('public.'||table_name)::regclass),'postgres',table_name||' is PostgreSQL-owned')
from (values ('service_definitions'),('service_definition_events'),('service_definition_operations')) tables(table_name);

select has_function('public','get_service_definitions',array['uuid','text','integer'],'definition read RPC exists');
select has_function('public','create_service_definition',array['uuid','uuid','text','text','text'],'definition create RPC exists');
select has_function('public','update_service_definition',array['uuid','uuid','uuid','text','text'],'definition update RPC exists without code');
select has_function('public','activate_service_definition',array['uuid','uuid','uuid'],'definition activate RPC exists');
select has_function('public','retire_service_definition',array['uuid','uuid','uuid'],'definition retire RPC exists');
select is(pg_catalog.pg_get_function_result('public.get_service_definitions(uuid,text,integer)'::regprocedure),'TABLE(service_definition_id uuid, code text, name text, description text, status text, created_at timestamp with time zone, updated_at timestamp with time zone, can_edit boolean, can_activate boolean, can_retire boolean)','read result contract is exact');
select is(pg_catalog.pg_get_function_result('public.create_service_definition(uuid,uuid,text,text,text)'::regprocedure),'TABLE(service_definition_id uuid, code text, name text, description text, status text, created_at timestamp with time zone, updated_at timestamp with time zone, replayed boolean)','command result contract is exact');
select function_privs_are('public',function_name,arg_types,'authenticated',array['EXECUTE'],function_name||' is authenticated-only callable')
from (values
  ('get_service_definitions',array['uuid','text','integer']::text[]),
  ('create_service_definition',array['uuid','uuid','text','text','text']::text[]),
  ('update_service_definition',array['uuid','uuid','uuid','text','text']::text[]),
  ('activate_service_definition',array['uuid','uuid','uuid']::text[]),
  ('retire_service_definition',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);
select function_privs_are('public',function_name,arg_types,'service_role',array[]::text[],function_name||' gives service_role no authority')
from (values
  ('get_service_definitions',array['uuid','text','integer']::text[]),
  ('create_service_definition',array['uuid','uuid','text','text','text']::text[]),
  ('update_service_definition',array['uuid','uuid','uuid','text','text']::text[]),
  ('activate_service_definition',array['uuid','uuid','uuid']::text[]),
  ('retire_service_definition',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);

-- Every role, two tenants, active Membership/Profile trusted context.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('d1100000-0000-4000-8000-000000000001','owner-g1d@example.com','x','{}',now(),now()),
 ('d1100000-0000-4000-8000-000000000002','admin-g1d@example.com','x','{}',now(),now()),
 ('d1100000-0000-4000-8000-000000000003','manager-g1d@example.com','x','{}',now(),now()),
 ('d1100000-0000-4000-8000-000000000004','sales-g1d@example.com','x','{}',now(),now()),
 ('d1100000-0000-4000-8000-000000000005','designer-g1d@example.com','x','{}',now(),now()),
 ('d1100000-0000-4000-8000-000000000006','finance-g1d@example.com','x','{}',now(),now()),
 ('d1100000-0000-4000-8000-000000000007','advertiser-g1d@example.com','x','{}',now(),now()),
 ('d1100000-0000-4000-8000-000000000008','other-owner-g1d@example.com','x','{}',now(),now());
insert into public.organizations(id,name) values
 ('d1200000-0000-4000-8000-000000000001','G1D A'),
 ('d1200000-0000-4000-8000-000000000002','G1D B');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('d1300000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000001','owner','active'),
 ('d1300000-0000-4000-8000-000000000002','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000002','administrator','active'),
 ('d1300000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000003','sales_manager','active'),
 ('d1300000-0000-4000-8000-000000000004','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000004','salesperson','active'),
 ('d1300000-0000-4000-8000-000000000005','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000005','designer','active'),
 ('d1300000-0000-4000-8000-000000000006','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000006','finance','active'),
 ('d1300000-0000-4000-8000-000000000007','d1200000-0000-4000-8000-000000000001','d1100000-0000-4000-8000-000000000007','advertiser','active'),
 ('d1300000-0000-4000-8000-000000000008','d1200000-0000-4000-8000-000000000002','d1100000-0000-4000-8000-000000000008','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('d1100000-0000-4000-8000-000000000001','G1D Owner','owner-g1d@example.com','d1200000-0000-4000-8000-000000000001','active'),
 ('d1100000-0000-4000-8000-000000000002','G1D Admin','admin-g1d@example.com','d1200000-0000-4000-8000-000000000001','active'),
 ('d1100000-0000-4000-8000-000000000003','G1D Manager','manager-g1d@example.com','d1200000-0000-4000-8000-000000000001','active'),
 ('d1100000-0000-4000-8000-000000000004','G1D Sales','sales-g1d@example.com','d1200000-0000-4000-8000-000000000001','active'),
 ('d1100000-0000-4000-8000-000000000005','G1D Designer','designer-g1d@example.com','d1200000-0000-4000-8000-000000000001','active'),
 ('d1100000-0000-4000-8000-000000000006','G1D Finance','finance-g1d@example.com','d1200000-0000-4000-8000-000000000001','active'),
 ('d1100000-0000-4000-8000-000000000007','G1D Advertiser','advertiser-g1d@example.com','d1200000-0000-4000-8000-000000000001','active'),
 ('d1100000-0000-4000-8000-000000000008','G1D Other','other-owner-g1d@example.com','d1200000-0000-4000-8000-000000000002','active')
on conflict(id) do update set display_name=excluded.display_name,active_organization_id=excluded.active_organization_id,status=excluded.status;

insert into public.service_definitions(id,organization_id,code,name,description,status) values
 ('d1400000-0000-4000-8000-000000000001','d1200000-0000-4000-8000-000000000001','draft_alpha','Alpha Service',null,'draft'),
 ('d1400000-0000-4000-8000-000000000002','d1200000-0000-4000-8000-000000000001','active_alpha','Alpha Service','Active description','active'),
 ('d1400000-0000-4000-8000-000000000003','d1200000-0000-4000-8000-000000000001','retired_zulu','Zulu Service',null,'retired'),
 ('d1400000-0000-4000-8000-000000000004','d1200000-0000-4000-8000-000000000002','other_service','Other Tenant',null,'active');

-- Table constraints enforce canonical values even outside RPC authority.
select throws_ok($$insert into public.service_definitions(organization_id,code,name) values('d1200000-0000-4000-8000-000000000001','Upper','Valid')$$,'23514',null,'uppercase code rejected');
select throws_ok($$insert into public.service_definitions(organization_id,code,name) values('d1200000-0000-4000-8000-000000000001','leading-hyphen','Valid')$$,'23514',null,'hyphen code rejected');
select throws_ok($$insert into public.service_definitions(organization_id,code,name) values('d1200000-0000-4000-8000-000000000001','1leading','Valid')$$,'23514',null,'leading digit rejected');
select throws_ok($$insert into public.service_definitions(organization_id,code,name) values('d1200000-0000-4000-8000-000000000001','','Valid')$$,'23514',null,'blank code rejected');
select throws_ok($$insert into public.service_definitions(organization_id,code,name) values('d1200000-0000-4000-8000-000000000001',repeat('a',65),'Valid')$$,'23514',null,'oversized code rejected');
select throws_ok($$insert into public.service_definitions(organization_id,code,name) values('d1200000-0000-4000-8000-000000000001','unsafe_name',' <unsafe> ')$$,'23514',null,'unsafe noncanonical name rejected');
select throws_ok($$insert into public.service_definitions(organization_id,code,name,description) values('d1200000-0000-4000-8000-000000000001','blank_description','Valid',' ')$$,'23514',null,'blank description rejected');
select throws_ok($$insert into public.service_definitions(organization_id,code,name,description) values('d1200000-0000-4000-8000-000000000001','unsafe_description','Valid','bad'||chr(10)||'text')$$,'23514',null,'control description rejected');
select throws_ok($$insert into public.service_definitions(organization_id,code,name,status) values('d1200000-0000-4000-8000-000000000001','bad_status','Valid','archived')$$,'23514',null,'status taxonomy is closed');
select throws_ok($$insert into public.service_definitions(organization_id,code,name) values('d1200000-0000-4000-8000-000000000001','draft_alpha','Duplicate')$$,'23505',null,'same-Organization duplicate code rejected');
select lives_ok($$insert into public.service_definitions(organization_id,code,name) values('d1200000-0000-4000-8000-000000000002','draft_alpha','Cross Tenant Allowed')$$,'code uniqueness is Organization-scoped');

-- Read projection for every role, hidden status scopes, bounds, and ordering.
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100)),3::bigint,'Owner sees all statuses');
select results_eq($$select code from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100)$$,array['active_alpha','draft_alpha','retired_zulu']::text[],'read ordering is normalized name then code then UUID');
select ok((select can_edit and can_activate and can_retire from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','draft',100)),'Owner draft capabilities are full');
select ok((select can_edit and not can_activate and can_retire from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','active',100)),'Owner active capabilities match lifecycle');
select ok((select not can_edit and not can_activate and not can_retire from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','retired',100)),'retired capability projection is read-only');
select is((select count(*) from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',1)),1::bigint,'read limit is applied');
select throws_ok($$select * from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','bad',100)$$,'22023','SERVICE_DEFINITION_INVALID_INPUT','invalid read status rejected');
select throws_ok($$select * from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',0)$$,'22023','SERVICE_DEFINITION_INVALID_INPUT','zero read limit rejected');
select throws_ok($$select * from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',201)$$,'22023','SERVICE_DEFINITION_INVALID_INPUT','read limit ceiling enforced'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000002';
select is((select count(*) from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100)),3::bigint,'Administrator sees all statuses'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000003';
select is((select count(*) from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100)),3::bigint,'Sales Manager sees all statuses');
select ok((select can_edit and not can_activate and not can_retire from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','draft',100)),'Sales Manager edits draft only');
select ok((select bool_and(not can_edit and not can_activate and not can_retire) from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','active',100)),'Sales Manager cannot mutate active'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000006';
select results_eq($$select status from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) order by status$$,array['active','retired']::text[],'Finance all scope hides drafts without revealing a count');
select is((select count(*) from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','draft',100)),0::bigint,'Finance explicit draft request returns no hidden rows'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000005';
select results_eq($$select status from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100)$$,array['active']::text[],'Designer sees active only'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000004';
select results_eq($$select status from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100)$$,array['active']::text[],'Salesperson sees active only'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','Advertiser/external is denied'); reset role;

-- Create authority, input safety, exact replay, and code conflict.
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000001','website_care',U&'\3000Website Care\3000',U&'\3000Managed support\3000')$$,'Owner creates canonical draft');
select ok((select status='draft' and name='Website Care' and description='Managed support' from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','draft',100) where code='website_care'),'create canonicalizes safe display text and always starts draft');
select ok((select replayed from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000001','website_care',U&'\3000Website Care\3000',U&'\3000Managed support\3000')),'exact create retry returns recorded replay');
select throws_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000001','website_care','Changed',null)$$,'55000','SERVICE_DEFINITION_OPERATION_CONFLICT','same operation changed request conflicts');
select throws_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000002','website_care','Duplicate',null)$$,'23505','SERVICE_DEFINITION_CODE_CONFLICT','duplicate service code has stable conflict');
select throws_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000003','Bad-Code','Invalid',null)$$,'22023','SERVICE_DEFINITION_INVALID_INPUT','create rejects invalid code without transforming');
reset role; select is((select count(*) from public.service_definition_operations where operation_id in ('d1500000-0000-4000-8000-000000000002','d1500000-0000-4000-8000-000000000003')),0::bigint,'failed creates do not consume operation UUIDs');

set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000002';
select lives_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000004','admin_draft','Admin Draft',null)$$,'Administrator creates draft'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000003';
select lives_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000005','manager_draft','Manager Draft',null)$$,'Sales Manager creates draft'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000006';
select throws_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000006','finance_draft','Finance Draft',null)$$,'42501','NOT_AUTHORIZED','Finance create denied'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000005';
select throws_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000007','designer_draft','Designer Draft',null)$$,'42501','NOT_AUTHORIZED','Designer create denied'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000004';
select throws_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000008','sales_draft','Sales Draft',null)$$,'42501','NOT_AUTHORIZED','Salesperson create denied'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.create_service_definition('d1200000-0000-4000-8000-000000000001','d1500000-0000-4000-8000-000000000009','external_draft','External Draft',null)$$,'42501','NOT_AUTHORIZED','Advertiser create denied'); reset role;

-- Update authority and state rules; no RPC accepts code.
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.update_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='website_care'),'d1510000-0000-4000-8000-000000000001','Website Care Plus',null)$$,'Owner edits draft details');
select is((select code from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where name='Website Care Plus'),'website_care','details update preserves immutable code');
select throws_ok($$select * from public.update_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='website_care'),'d1510000-0000-4000-8000-000000000002','Website Care Plus',null)$$,'55000','SERVICE_DEFINITION_NO_CHANGE','details no-change is stable'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000002';
select lives_ok($$select * from public.update_service_definition('d1200000-0000-4000-8000-000000000001','d1400000-0000-4000-8000-000000000001','d1510000-0000-4000-8000-000000000003','Alpha Admin Draft',null)$$,'Administrator edits draft');
select lives_ok($$select * from public.update_service_definition('d1200000-0000-4000-8000-000000000001','d1400000-0000-4000-8000-000000000002','d1510000-0000-4000-8000-000000000004','Alpha Admin Active','Edited active')$$,'Administrator edits active'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000003';
select lives_ok($$select * from public.update_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='manager_draft'),'d1510000-0000-4000-8000-000000000005','Manager Edited Draft',null)$$,'Sales Manager edits draft');
select throws_ok($$select * from public.update_service_definition('d1200000-0000-4000-8000-000000000001','d1400000-0000-4000-8000-000000000002','d1510000-0000-4000-8000-000000000006','Manager Active Edit',null)$$,'55000','SERVICE_DEFINITION_INVALID_STATE','Sales Manager active edit denied'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.update_service_definition('d1200000-0000-4000-8000-000000000001','d1400000-0000-4000-8000-000000000003','d1510000-0000-4000-8000-000000000007','Retired Edit',null)$$,'55000','SERVICE_DEFINITION_INVALID_STATE','retired details are read-only for Owner'); reset role;

-- Activation and retirement authority, transition rules, terminal behavior, replay.
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.activate_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='website_care'),'d1520000-0000-4000-8000-000000000001')$$,'Owner activates draft');
select ok((select replayed from public.activate_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='website_care'),'d1520000-0000-4000-8000-000000000001')),'activation replay is exact');
select throws_ok($$select * from public.activate_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='website_care'),'d1520000-0000-4000-8000-000000000002')$$,'55000','SERVICE_DEFINITION_INVALID_STATE','active cannot activate again');
select lives_ok($$select * from public.retire_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='admin_draft'),'d1520000-0000-4000-8000-000000000003')$$,'Owner retires draft');
select ok((select replayed from public.retire_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='admin_draft'),'d1520000-0000-4000-8000-000000000003')),'retirement replay is exact');
select throws_ok($$select * from public.retire_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='admin_draft'),'d1520000-0000-4000-8000-000000000004')$$,'55000','SERVICE_DEFINITION_INVALID_STATE','retired is terminal'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000002';
select lives_ok($$select * from public.activate_service_definition('d1200000-0000-4000-8000-000000000001',(select service_definition_id from public.get_service_definitions('d1200000-0000-4000-8000-000000000001','all',100) where code='manager_draft'),'d1520000-0000-4000-8000-000000000005')$$,'Administrator activates draft');
select lives_ok($$select * from public.retire_service_definition('d1200000-0000-4000-8000-000000000001','d1400000-0000-4000-8000-000000000002','d1520000-0000-4000-8000-000000000006')$$,'Administrator retires active'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='d1100000-0000-4000-8000-000000000003';
select throws_ok($$select * from public.activate_service_definition('d1200000-0000-4000-8000-000000000001','d1400000-0000-4000-8000-000000000001','d1520000-0000-4000-8000-000000000007')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot activate');
select throws_ok($$select * from public.retire_service_definition('d1200000-0000-4000-8000-000000000001','d1400000-0000-4000-8000-000000000001','d1520000-0000-4000-8000-000000000008')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot retire'); reset role;

-- Immutable code, lifecycle guard, evidence cardinality, and exact lineage.
select throws_ok($$update public.service_definitions set code='replacement' where code='website_care'$$,'55000','SERVICE_DEFINITION_IMMUTABLE_FIELD','code cannot change even through table-owner writes');
select throws_ok($$update public.service_definitions set status='draft' where code='website_care'$$,'55000','SERVICE_DEFINITION_INVALID_STATE','active cannot return to draft');
select throws_ok($$update public.service_definitions set status='active' where code='admin_draft'$$,'55000','SERVICE_DEFINITION_RETIRED','retired cannot reactivate');
select throws_ok($$update public.service_definitions set name=name where code='admin_draft'$$,'55000','SERVICE_DEFINITION_RETIRED','retired rejects even no-op direct updates');
select throws_ok($$delete from public.service_definitions where code='website_care'$$,'55000','SERVICE_DEFINITION_DELETE_FORBIDDEN','definitions cannot be deleted');
select is((select count(*) from public.service_definition_operations),(select count(*) from public.service_definition_events),'each successful first mutation has exactly one operation and one event');
select is((select count(*) from public.service_definition_operations operation join public.service_definition_events event on event.id=operation.service_definition_event_id and event.organization_id=operation.organization_id and event.service_definition_id=operation.service_definition_id),(select count(*) from public.service_definition_operations),'every operation has exact same-tenant event lineage');
select results_eq($$select distinct event_type from public.service_definition_events order by event_type$$,array['activated','created','details_updated','retired']::text[],'event taxonomy contains only four meaningful types');
select ok((select bool_and(request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$' and jsonb_typeof(result_snapshot)='object') from public.service_definition_operations),'operation evidence has versioned SHA-256 fingerprints and immutable result snapshots');
select throws_ok($$update public.service_definition_events set event_type='created' where id=(select id from public.service_definition_events limit 1)$$,'55000','SERVICE_DEFINITION_EVIDENCE_IMMUTABLE','event update rejected');
select throws_ok($$delete from public.service_definition_operations where operation_id=(select operation_id from public.service_definition_operations limit 1)$$,'55000','SERVICE_DEFINITION_EVIDENCE_IMMUTABLE','operation delete rejected');

-- Residual G1C/Task/Storage least-privilege contracts remain unchanged.
select table_privs_are('public',table_name,'service_role',array[]::text[],table_name||' still gives service_role no broad table authority')
from (values ('clients'),('client_events'),('client_operations'),('advertiser_contacts'),('advertiser_locations')) tables(table_name);
select ok(pg_catalog.strpos(pg_catalog.pg_get_functiondef('public.task_relation_permitted(uuid,uuid,organization_role,text,uuid)'::regprocedure),'service_definition')=0,'Task relation closed set remains unchanged');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory is unchanged');

select * from finish();
rollback;

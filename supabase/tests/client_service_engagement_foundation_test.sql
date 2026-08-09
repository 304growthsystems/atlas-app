begin;
create extension if not exists pgtap;
select no_plan();

-- Exact schema, tenant lineage, indexes, immutability, and least privilege.
select has_table('public','client_services','Client Service table exists');
select columns_are('public','client_services',array[
  'id','organization_id','client_id','service_definition_id','status',
  'primary_owner_membership_id','started_on','ended_on','created_at','updated_at'
],'Client Service schema is exact and contains no pricing, cadence, obligation, delivery, or Task fields');
select col_type_is('public','client_services','id','uuid','service id is uuid');
select col_type_is('public','client_services','organization_id','uuid','Organization id is uuid');
select col_type_is('public','client_services','client_id','uuid','Client id is uuid');
select col_type_is('public','client_services','service_definition_id','uuid','definition id is uuid');
select col_type_is('public','client_services','status','text','status is closed text');
select col_type_is('public','client_services','primary_owner_membership_id','uuid','delivery owner is a Membership');
select col_type_is('public','client_services','started_on','date','start is a business date');
select col_type_is('public','client_services','ended_on','date','end is a business date');
select col_type_is('public','client_services','created_at','timestamp with time zone','creation is evidence time');
select col_type_is('public','client_services','updated_at','timestamp with time zone','update is evidence time');
select col_has_default('public','client_services','id','id is generated');
select col_default_is('public','client_services','status','draft','new rows default draft');
select col_is_null('public','client_services','primary_owner_membership_id','draft owner may be null');
select col_is_null('public','client_services','started_on','start may be null');
select col_is_null('public','client_services','ended_on','end may be null');
select fk_ok('public','client_services',array['organization_id','client_id'],'public','clients',array['organization_id','id'],'Client lineage is tenant-safe');
select fk_ok('public','client_services',array['organization_id','service_definition_id'],'public','service_definitions',array['organization_id','id'],'definition lineage is tenant-safe');
select fk_ok('public','client_services',array['organization_id','primary_owner_membership_id'],'public','organization_memberships',array['organization_id','id'],'owner lineage is tenant-safe');
select has_index('public','client_services','client_services_organization_id_key','downstream tenant identity is unique');
select has_index('public','client_services','client_services_one_current_engagement_idx','one-current rule has a partial unique index');
select has_index('public','client_services','client_services_client_status_read_idx','Client/status reads are indexed');
select has_index('public','client_services','client_services_definition_status_idx','definition reverse lookups are indexed');
select has_index('public','client_services','client_services_owner_status_idx','owner/status lookups are indexed');
select has_trigger('public','client_services','client_services_validate_mutation','lifecycle mutations are guarded');
select has_trigger('public','client_services','client_services_set_updated_at','updates use repository timestamps');
select hasnt_column('public','client_services','price','no price exists');
select hasnt_column('public','client_services','currency','no currency exists');
select hasnt_column('public','client_services','cadence','no cadence exists');
select hasnt_column('public','client_services','configuration','no generic configuration exists');
select hasnt_column('public','client_services','task_id','no Task relation exists');

select has_table('public','client_service_events','Client Service events exist');
select columns_are('public','client_service_events',array[
  'id','organization_id','client_service_id','actor_membership_id','event_type',
  'previous_values','new_values','created_at'
],'event evidence schema is exact');
select fk_ok('public','client_service_events',array['organization_id','client_service_id'],'public','client_services',array['organization_id','id'],'event service lineage is tenant-safe');
select fk_ok('public','client_service_events',array['organization_id','actor_membership_id'],'public','organization_memberships',array['organization_id','id'],'event actor lineage is tenant-safe');
select has_index('public','client_service_events','client_service_events_chronology_idx','event chronology is indexed');
select has_trigger('public','client_service_events','client_service_events_reject_mutation','events are immutable');

select has_table('public','client_service_operations','Client Service operations exist');
select columns_are('public','client_service_operations',array[
  'organization_id','operation_id','client_service_id','command_type',
  'request_fingerprint_sha256_checksum','client_service_event_id',
  'result_snapshot','created_at'
],'operation evidence schema is exact');
select fk_ok('public','client_service_operations',array['organization_id','client_service_id'],'public','client_services',array['organization_id','id'],'operation service lineage is tenant-safe');
select fk_ok('public','client_service_operations',array['organization_id','client_service_id','client_service_event_id'],'public','client_service_events',array['organization_id','client_service_id','id'],'operation event lineage is exact');
select has_index('public','client_service_operations','client_service_operations_pkey','Organization operation UUID is the replay key');
select has_index('public','client_service_operations','client_service_operations_chronology_idx','operation chronology is indexed');
select has_trigger('public','client_service_operations','client_service_operations_reject_mutation','operations are immutable');

select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.client_services'::regclass),'Client Service RLS is enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.client_service_events'::regclass),'event RLS is enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.client_service_operations'::regclass),'operation RLS is enabled');
select policies_are('public','client_services',array[]::text[],'Client Services have zero policies');
select policies_are('public','client_service_events',array[]::text[],'events have zero policies');
select policies_are('public','client_service_operations',array[]::text[],'operations have zero policies');
select table_privs_are('public',table_name,role_name,array[]::text[],role_name||' has zero privileges on '||table_name)
from (values ('client_services'),('client_service_events'),('client_service_operations')) tables(table_name)
cross join (values ('anon'),('authenticated'),('service_role')) roles(role_name);
select ok(not exists(
  select 1 from pg_catalog.pg_class relation
  cross join lateral pg_catalog.aclexplode(coalesce(relation.relacl,pg_catalog.acldefault('r',relation.relowner))) privilege
  where relation.oid=('public.'||table_name)::regclass and privilege.grantee=0
),'PUBLIC has zero privileges on '||table_name)
from (values ('client_services'),('client_service_events'),('client_service_operations')) tables(table_name);
select is((select pg_catalog.pg_get_userbyid(relowner) from pg_catalog.pg_class where oid=('public.'||table_name)::regclass),'postgres',table_name||' is postgres-owned')
from (values ('client_services'),('client_service_events'),('client_service_operations')) tables(table_name);

select has_function('public','get_client_services',array['uuid','uuid','text','integer'],'read RPC exists');
select has_function('public','get_client_service_owner_options',array['uuid'],'owner options RPC exists');
select has_function('public','create_client_service',array['uuid','uuid','uuid','uuid'],'create RPC exists');
select has_function('public','set_client_service_owner',array['uuid','uuid','uuid','uuid'],'owner mutation RPC exists');
select has_function('public','activate_client_service',array['uuid','uuid','uuid'],'activate RPC exists');
select has_function('public','pause_client_service',array['uuid','uuid','uuid'],'pause RPC exists');
select has_function('public','resume_client_service',array['uuid','uuid','uuid'],'resume RPC exists');
select has_function('public','end_client_service',array['uuid','uuid','uuid'],'end RPC exists');
select is(pg_catalog.pg_get_function_result('public.get_client_services(uuid,uuid,text,integer)'::regprocedure),'TABLE(client_service_id uuid, service_definition_id uuid, service_code text, service_name text, status text, started_on date, ended_on date, primary_owner_display_name text, has_primary_owner boolean, primary_owner_inactive boolean, created_at timestamp with time zone, updated_at timestamp with time zone, can_assign_owner boolean, can_activate boolean, can_pause boolean, can_resume boolean, can_end boolean)','read DTO is exact');
select is(pg_catalog.pg_get_function_result('public.create_client_service(uuid,uuid,uuid,uuid)'::regprocedure),'TABLE(client_service_id uuid, service_definition_id uuid, status text, started_on date, ended_on date, has_primary_owner boolean, created_at timestamp with time zone, updated_at timestamp with time zone, replayed boolean)','command DTO is exact');
select function_privs_are('public',function_name,arg_types,'authenticated',array['EXECUTE'],function_name||' is authenticated-only callable')
from (values
 ('get_client_services',array['uuid','uuid','text','integer']::text[]),
 ('get_client_service_owner_options',array['uuid']::text[]),
 ('create_client_service',array['uuid','uuid','uuid','uuid']::text[]),
 ('set_client_service_owner',array['uuid','uuid','uuid','uuid']::text[]),
 ('activate_client_service',array['uuid','uuid','uuid']::text[]),
 ('pause_client_service',array['uuid','uuid','uuid']::text[]),
 ('resume_client_service',array['uuid','uuid','uuid']::text[]),
 ('end_client_service',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);
select function_privs_are('public',function_name,arg_types,'service_role',array[]::text[],function_name||' gives service_role no authority')
from (values
 ('get_client_services',array['uuid','uuid','text','integer']::text[]),
 ('get_client_service_owner_options',array['uuid']::text[]),
 ('create_client_service',array['uuid','uuid','uuid','uuid']::text[]),
 ('set_client_service_owner',array['uuid','uuid','uuid','uuid']::text[]),
 ('activate_client_service',array['uuid','uuid','uuid']::text[]),
 ('pause_client_service',array['uuid','uuid','uuid']::text[]),
 ('resume_client_service',array['uuid','uuid','uuid']::text[]),
 ('end_client_service',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);
select is((select prosecdef from pg_catalog.pg_proc where oid=function_name::regprocedure),true,function_name||' is SECURITY DEFINER')
from (values
 ('public.get_client_services(uuid,uuid,text,integer)'),
 ('public.get_client_service_owner_options(uuid)'),
 ('public.create_client_service(uuid,uuid,uuid,uuid)'),
 ('public.set_client_service_owner(uuid,uuid,uuid,uuid)'),
 ('public.activate_client_service(uuid,uuid,uuid)'),
 ('public.pause_client_service(uuid,uuid,uuid)'),
 ('public.resume_client_service(uuid,uuid,uuid)'),
 ('public.end_client_service(uuid,uuid,uuid)')
) functions(function_name);
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid=function_name::regprocedure),'postgres',function_name||' is postgres-owned')
from (values
 ('public.get_client_services(uuid,uuid,text,integer)'),
 ('public.get_client_service_owner_options(uuid)'),
 ('public.create_client_service(uuid,uuid,uuid,uuid)'),
 ('public.set_client_service_owner(uuid,uuid,uuid,uuid)'),
 ('public.activate_client_service(uuid,uuid,uuid)'),
 ('public.pause_client_service(uuid,uuid,uuid)'),
 ('public.resume_client_service(uuid,uuid,uuid)'),
 ('public.end_client_service(uuid,uuid,uuid)')
) functions(function_name);
select is((select proconfig from pg_catalog.pg_proc where oid=function_name::regprocedure),array['search_path=""']::text[],function_name||' has empty search path')
from (values
 ('public.get_client_services(uuid,uuid,text,integer)'),
 ('public.get_client_service_owner_options(uuid)'),
 ('public.create_client_service(uuid,uuid,uuid,uuid)'),
 ('public.set_client_service_owner(uuid,uuid,uuid,uuid)'),
 ('public.activate_client_service(uuid,uuid,uuid)'),
 ('public.pause_client_service(uuid,uuid,uuid)'),
 ('public.resume_client_service(uuid,uuid,uuid)'),
 ('public.end_client_service(uuid,uuid,uuid)')
) functions(function_name);
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace='public'::regnamespace and proname=function_name),1,function_name||' has one overload')
from (values
 ('get_client_services'),('get_client_service_owner_options'),
 ('create_client_service'),('set_client_service_owner'),
 ('activate_client_service'),('pause_client_service'),
 ('resume_client_service'),('end_client_service')
) functions(function_name);
select function_privs_are('public',function_name,arg_types,'anon',array[]::text[],function_name||' denies anon')
from (values
 ('get_client_services',array['uuid','uuid','text','integer']::text[]),
 ('get_client_service_owner_options',array['uuid']::text[]),
 ('create_client_service',array['uuid','uuid','uuid','uuid']::text[]),
 ('set_client_service_owner',array['uuid','uuid','uuid','uuid']::text[]),
 ('activate_client_service',array['uuid','uuid','uuid']::text[]),
 ('pause_client_service',array['uuid','uuid','uuid']::text[]),
 ('resume_client_service',array['uuid','uuid','uuid']::text[]),
 ('end_client_service',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);

-- Two tenants and every canonical Organization role.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('e2100000-0000-4000-8000-000000000001','owner-g2@example.com','x','{}',now(),now()),
 ('e2100000-0000-4000-8000-000000000002','admin-g2@example.com','x','{}',now(),now()),
 ('e2100000-0000-4000-8000-000000000003','manager-g2@example.com','x','{}',now(),now()),
 ('e2100000-0000-4000-8000-000000000004','sales-g2@example.com','x','{}',now(),now()),
 ('e2100000-0000-4000-8000-000000000005','designer-g2@example.com','x','{}',now(),now()),
 ('e2100000-0000-4000-8000-000000000006','finance-g2@example.com','x','{}',now(),now()),
 ('e2100000-0000-4000-8000-000000000007','external-g2@example.com','x','{}',now(),now()),
 ('e2100000-0000-4000-8000-000000000008','historical-owner-g2@example.com','x','{}',now(),now()),
 ('e2100000-0000-4000-8000-000000000009','other-owner-g2@example.com','x','{}',now(),now());
insert into public.organizations(id,name,timezone) values
 ('e2200000-0000-4000-8000-000000000001','G2 A','Pacific/Kiritimati'),
 ('e2200000-0000-4000-8000-000000000002','G2 B','America/New_York');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('e2300000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000001','owner','active'),
 ('e2300000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000002','administrator','active'),
 ('e2300000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000003','sales_manager','active'),
 ('e2300000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000004','salesperson','active'),
 ('e2300000-0000-4000-8000-000000000005','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000005','designer','active'),
 ('e2300000-0000-4000-8000-000000000006','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000006','finance','active'),
 ('e2300000-0000-4000-8000-000000000007','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000007','advertiser','active'),
 ('e2300000-0000-4000-8000-000000000008','e2200000-0000-4000-8000-000000000001','e2100000-0000-4000-8000-000000000008','owner','active'),
 ('e2300000-0000-4000-8000-000000000009','e2200000-0000-4000-8000-000000000002','e2100000-0000-4000-8000-000000000009','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('e2100000-0000-4000-8000-000000000001','G2 Owner','owner-g2@example.com','e2200000-0000-4000-8000-000000000001','active'),
 ('e2100000-0000-4000-8000-000000000002','G2 Admin','admin-g2@example.com','e2200000-0000-4000-8000-000000000001','active'),
 ('e2100000-0000-4000-8000-000000000003','G2 Manager','manager-g2@example.com','e2200000-0000-4000-8000-000000000001','active'),
 ('e2100000-0000-4000-8000-000000000004','G2 Sales','sales-g2@example.com','e2200000-0000-4000-8000-000000000001','active'),
 ('e2100000-0000-4000-8000-000000000005','G2 Designer','designer-g2@example.com','e2200000-0000-4000-8000-000000000001','active'),
 ('e2100000-0000-4000-8000-000000000006','G2 Finance','finance-g2@example.com','e2200000-0000-4000-8000-000000000001','active'),
 ('e2100000-0000-4000-8000-000000000007','G2 External','external-g2@example.com','e2200000-0000-4000-8000-000000000001','active'),
 ('e2100000-0000-4000-8000-000000000008','G2 Historical Owner','historical-owner-g2@example.com','e2200000-0000-4000-8000-000000000001','active'),
 ('e2100000-0000-4000-8000-000000000009','G2 Other Owner','other-owner-g2@example.com','e2200000-0000-4000-8000-000000000002','active')
on conflict(id) do update set display_name=excluded.display_name,active_organization_id=excluded.active_organization_id,status=excluded.status;

insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
 ('e2400000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','G2 Client','g2 client','active','e2300000-0000-4000-8000-000000000004'),
 ('e2400000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','G2 Command Client','g2 command client','active',null),
 ('e2400000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','G2 Archived Client','g2 archived client','archived',null),
 ('e2400000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000002','G2 Other Client','g2 other client','active',null),
 ('e2400000-0000-4000-8000-000000000005','e2200000-0000-4000-8000-000000000001','G2 Archive Ended','g2 archive ended','active',null);
insert into public.service_definitions(id,organization_id,code,name,status) values
 ('e2500000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','g2_alpha','Alpha Service','active'),
 ('e2500000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','g2_bravo','Bravo Service','active'),
 ('e2500000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','g2_charlie','Charlie Service','active'),
 ('e2500000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000001','g2_delta','Delta Service','active'),
 ('e2500000-0000-4000-8000-000000000005','e2200000-0000-4000-8000-000000000001','g2_retired','Retired Service','retired'),
 ('e2500000-0000-4000-8000-000000000006','e2200000-0000-4000-8000-000000000002','g2_other','Other Service','active');

-- Constraints close status/date taxonomy and enforce one current engagement.
select throws_ok($$insert into public.client_services(organization_id,client_id,service_definition_id,status) values('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','pending')$$,'23514',null,'unknown status rejected');
select throws_ok($$insert into public.client_services(organization_id,client_id,service_definition_id,status,started_on) values('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','draft',current_date)$$,'23514',null,'draft cannot carry a start');
select throws_ok($$insert into public.client_services(organization_id,client_id,service_definition_id,status,started_on) values('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','active',current_date)$$,'23514',null,'active requires owner');
select throws_ok($$insert into public.client_services(organization_id,client_id,service_definition_id,status,ended_on) values('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','ended',null)$$,'23514',null,'ended requires end date');
select lives_ok($$insert into public.client_services(id,organization_id,client_id,service_definition_id,status,started_on,ended_on) values('e2600000-0000-4000-8000-000000000005','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','ended',null,current_date)$$,'draft-ended shape is valid');
select lives_ok($$insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on,ended_on) values('e2600000-0000-4000-8000-000000000006','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','ended','e2300000-0000-4000-8000-000000000001',current_date-1,current_date)$$,'activated-ended shape is valid and history is unlimited');
select throws_ok($$insert into public.client_services(organization_id,client_id,service_definition_id,status,ended_on) values('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000004','e2500000-0000-4000-8000-000000000001','ended',current_date)$$,'23503',null,'cross-tenant Client lineage rejected');
select throws_ok($$insert into public.client_services(organization_id,client_id,service_definition_id,status,primary_owner_membership_id) values('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000002','draft','e2300000-0000-4000-8000-000000000009')$$,'23503',null,'cross-tenant owner lineage rejected');

insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on,ended_on,created_at) values
 ('e2600000-0000-4000-8000-000000000001','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001','active','e2300000-0000-4000-8000-000000000001',current_date-10,null,'2028-01-01T00:00:00Z'),
 ('e2600000-0000-4000-8000-000000000002','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000002','paused','e2300000-0000-4000-8000-000000000008',current_date-9,null,'2028-01-02T00:00:00Z'),
 ('e2600000-0000-4000-8000-000000000003','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000003','draft',null,null,null,'2028-01-03T00:00:00Z'),
 ('e2600000-0000-4000-8000-000000000004','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000004','ended','e2300000-0000-4000-8000-000000000001',current_date-8,current_date-1,'2028-01-04T00:00:00Z'),
 ('e2600000-0000-4000-8000-000000000007','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000005','e2500000-0000-4000-8000-000000000001','ended',null,null,current_date,'2028-01-05T00:00:00Z');
select throws_ok($$insert into public.client_services(organization_id,client_id,service_definition_id) values('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2500000-0000-4000-8000-000000000001')$$,'23505',null,'second current engagement rejected');

-- Role-projected reads, scopes, bounds, ordering, capabilities, and no leakage.
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)),6::bigint,'Owner sees all service history');
select results_eq($$select status from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)$$,array['active','paused','draft','ended','ended','ended']::text[],'status ordering is active, paused, draft, ended');
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','current',100)),3::bigint,'current scope includes draft active paused');
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','ended',100)),3::bigint,'ended scope returns only history');
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',1)),1::bigint,'read limit applies');
select throws_ok($$select * from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','draft',100)$$,'22023','CLIENT_SERVICE_INVALID_INPUT','invalid scope rejected');
select throws_ok($$select * from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',0)$$,'22023','CLIENT_SERVICE_INVALID_INPUT','zero limit rejected');
select throws_ok($$select * from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',201)$$,'22023','CLIENT_SERVICE_INVALID_INPUT','limit ceiling enforced');
select ok((select can_assign_owner and not can_activate and not can_pause and not can_resume and can_end from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','current',100) where status='draft'),'Owner draft capability projection reflects missing owner');
select ok((select can_assign_owner and can_pause and can_end from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','current',100) where status='active'),'Owner active capability projection is exact');
select ok((select bool_and(not can_assign_owner and not can_activate and not can_pause and not can_resume and not can_end) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','ended',100)),'ended services are immutable in capabilities');
select is((select count(*) from public.get_client_service_owner_options('e2200000-0000-4000-8000-000000000001')),3::bigint,'Owner sees only eligible Owner/Admin options'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000002';
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)),6::bigint,'Administrator sees all services');
select is((select count(*) from public.get_client_service_owner_options('e2200000-0000-4000-8000-000000000001')),3::bigint,'Administrator sees owner options'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000003';
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)),6::bigint,'Sales Manager sees all services');
select ok((select bool_and(not can_assign_owner and not can_activate and not can_pause and not can_resume and not can_end) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)),'Sales Manager has no service mutation capabilities');
select throws_ok($$select * from public.get_client_service_owner_options('e2200000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot read delivery owner options'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000006';
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100) where status='draft'),0::bigint,'Finance cannot see drafts');
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)),5::bigint,'Finance sees active paused ended'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000005';
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)),0::bigint,'Designer generic service read is empty'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000004';
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)),5::bigint,'assigned Salesperson sees active paused ended');
select is((select count(*) from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000002','all',100)),0::bigint,'Salesperson gets no rows for unowned Client'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','Advertiser is denied without counts'); reset role;

-- Command authority, idempotency, exact evidence, lifecycle, and effective dates.
create temporary table g2_created(client_service_id uuid, service_definition_id uuid, status text, started_on date, ended_on date, has_primary_owner boolean, created_at timestamptz, updated_at timestamptz, replayed boolean) on commit drop;
grant select, insert on g2_created to authenticated;
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000003';
insert into g2_created select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000001');
select is((select status from g2_created),'draft','Sales Manager creates null-owner draft');
select is((select has_primary_owner from g2_created),false,'create accepts no owner');
reset role;
select is((select count(*) from public.client_service_events where client_service_id=(select client_service_id from g2_created) and event_type='created'),1::bigint,'create emits one event');
select is((select count(*) from public.client_service_operations where operation_id='e2700000-0000-4000-8000-000000000001'),1::bigint,'create consumes operation once');
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000003';
select throws_ok($$select * from public.set_client_service_owner('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000002','e2300000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot assign Owner/Admin'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000006';
select throws_ok($$select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000003','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','Finance cannot create'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000005';
select throws_ok($$select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000004','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','Designer cannot create'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000004';
select throws_ok($$select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000005','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','Salesperson cannot create'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.activate_client_service('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000006')$$,'55000','CLIENT_SERVICE_OWNER_REQUIRED','activation requires owner');
reset role;
select is((select count(*) from public.client_service_operations where operation_id='e2700000-0000-4000-8000-000000000006'),0::bigint,'failed activation does not consume UUID');
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.set_client_service_owner('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000007','e2300000-0000-4000-8000-000000000001')$$,'Owner assigns eligible delivery owner');
select throws_ok($$select * from public.set_client_service_owner('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000008','e2300000-0000-4000-8000-000000000003')$$,'55000','CLIENT_SERVICE_OWNER_INVALID','Sales Manager role is invalid delivery owner');
select throws_ok($$select * from public.set_client_service_owner('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000009','e2300000-0000-4000-8000-000000000001')$$,'55000','CLIENT_SERVICE_NO_CHANGE','owner no-op is stable');
select lives_ok($$select * from public.activate_client_service('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000006')$$,'failed operation UUID is reusable after owner assignment');
reset role;
select is((select started_on from public.client_services where id=(select client_service_id from g2_created)),(pg_catalog.statement_timestamp() at time zone 'Pacific/Kiritimati')::date,'first activation uses Organization-local current date');
select is((select count(*) from public.client_service_events where client_service_id=(select client_service_id from g2_created) and event_type='activated'),1::bigint,'activation emits one event');
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.set_client_service_owner('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000010',null)$$,'55000','CLIENT_SERVICE_OWNER_REQUIRED','active service cannot unassign owner');
select lives_ok($$select * from public.pause_client_service('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000011')$$,'active pauses');
select lives_ok($$select * from public.resume_client_service('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000012')$$,'paused resumes');
select lives_ok($$select * from public.pause_client_service('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000013')$$,'resumed service pauses again');
select lives_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000014')$$,'paused service ends');
reset role;
select ok((select status='ended' and ended_on>=started_on from public.client_services where id=(select client_service_id from g2_created)),'activated end date shape is valid');
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.resume_client_service('e2200000-0000-4000-8000-000000000001',(select client_service_id from g2_created),'e2700000-0000-4000-8000-000000000015')$$,'55000','CLIENT_SERVICE_INVALID_STATE','ended is terminal');
reset role;
select is((select count(*) from public.client_service_events where client_service_id=(select client_service_id from g2_created)),7::bigint,'successful create owner activate pause resume pause end emitted exactly one event each');
select is((select count(*) from public.client_service_operations where client_service_id=(select client_service_id from g2_created)),7::bigint,'successful commands have exactly one operation each');

set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000016','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000002')$$,'ended history permits a different current definition');
select throws_ok($$select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000017','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000002')$$,'23505','CLIENT_SERVICE_ALREADY_CURRENT','duplicate current engagement rejected safely');
reset role;
select is((select count(*) from public.client_service_operations where operation_id='e2700000-0000-4000-8000-000000000017'),0::bigint,'duplicate failure does not consume UUID');
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select is((select replayed from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000016','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000002')),true,'exact create replay is identified');
select throws_ok($$select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000016','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000003')$$,'55000','CLIENT_SERVICE_OPERATION_CONFLICT','changed request conflicts');
reset role;
select is((select count(*) from public.client_service_events event join public.client_service_operations operation on operation.client_service_event_id=event.id where operation.operation_id='e2700000-0000-4000-8000-000000000016'),1::bigint,'replay emits no second event');
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000018','e2400000-0000-4000-8000-000000000003','e2500000-0000-4000-8000-000000000003')$$,'55000','CLIENT_SERVICE_CLIENT_INACTIVE','archived Client cannot create');
select throws_ok($$select * from public.create_client_service('e2200000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000019','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000005')$$,'55000','CLIENT_SERVICE_DEFINITION_INACTIVE','retired definition cannot create');

-- Archive insertion point: every non-ended shape blocks; ended history permits.
select throws_ok($$select * from public.archive_client('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000020')$$,'55000','CLIENT_ACTIVE_SERVICE_BLOCK','draft/active/paused services block Client archive');
select lives_ok($$select * from public.archive_client('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000005','e2700000-0000-4000-8000-000000000021')$$,'ended service does not block Client archive');

-- Retired definitions never cascade; activation/resume revalidate; end remains available.
reset role;
update public.service_definitions set status='retired' where id='e2500000-0000-4000-8000-000000000001';
select is((select status from public.client_services where id='e2600000-0000-4000-8000-000000000001'),'active','active service survives definition retirement');
update public.service_definitions set status='retired' where id='e2500000-0000-4000-8000-000000000002';
select is((select status from public.client_services where id='e2600000-0000-4000-8000-000000000002'),'paused','paused service survives definition retirement');
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.resume_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000002','e2700000-0000-4000-8000-000000000022')$$,'55000','CLIENT_SERVICE_DEFINITION_INACTIVE','paused service cannot resume after definition retirement');
select lives_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000002','e2700000-0000-4000-8000-000000000023')$$,'paused retired-definition service may end');
reset role;
update public.service_definitions set status='retired' where id='e2500000-0000-4000-8000-000000000003';
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.activate_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000003','e2700000-0000-4000-8000-000000000024')$$,'55000','CLIENT_SERVICE_DEFINITION_INACTIVE','draft cannot activate after definition retirement');
select lives_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000003','e2700000-0000-4000-8000-000000000025')$$,'draft retired-definition service may end');
reset role;
select ok((select status='ended' and started_on is null and ended_on is not null from public.client_services where id='e2600000-0000-4000-8000-000000000003'),'draft end preserves null start');

-- Historical owner inactivity is projected, never erased or auto-reassigned.
insert into public.client_services(id,organization_id,client_id,service_definition_id,status) values
 ('e2600000-0000-4000-8000-000000000010','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000001','draft');
update public.organization_memberships set status='archived' where id='e2300000-0000-4000-8000-000000000008';
update public.profiles set status='archived' where id='e2100000-0000-4000-8000-000000000002';
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select ok((select has_primary_owner and primary_owner_inactive and primary_owner_display_name='G2 Historical Owner' from public.get_client_services('e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000001','all',100) where client_service_id='e2600000-0000-4000-8000-000000000002'),'inactive historical owner remains safely projected');
select throws_ok($$select * from public.set_client_service_owner('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000010','e2700000-0000-4000-8000-000000000027','e2300000-0000-4000-8000-000000000008')$$,'55000','CLIENT_SERVICE_OWNER_INVALID','inactive Membership cannot be assigned');
select throws_ok($$select * from public.set_client_service_owner('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000010','e2700000-0000-4000-8000-000000000028','e2300000-0000-4000-8000-000000000002')$$,'55000','CLIENT_SERVICE_OWNER_INVALID','Membership backed by inactive Profile cannot be assigned');
select lives_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000010','e2700000-0000-4000-8000-000000000029')$$,'invalid-owner draft may still end');

-- Client state checks are command-specific; pause/end remain cleanup paths.
reset role;
update public.profiles set status='active' where id='e2100000-0000-4000-8000-000000000002';
insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on) values
 ('e2600000-0000-4000-8000-000000000011','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000003','e2500000-0000-4000-8000-000000000004','active','e2300000-0000-4000-8000-000000000001',current_date-1);
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.pause_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000011','e2700000-0000-4000-8000-000000000030')$$,'pause remains available for unexpectedly archived Client');
select throws_ok($$select * from public.resume_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000011','e2700000-0000-4000-8000-000000000031')$$,'55000','CLIENT_SERVICE_CLIENT_INACTIVE','resume requires active Client');
select lives_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000011','e2700000-0000-4000-8000-000000000032')$$,'end remains available for archived Client');

reset role;
insert into public.client_services(id,organization_id,client_id,service_definition_id,status) values
 ('e2600000-0000-4000-8000-000000000013','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000003','e2500000-0000-4000-8000-000000000004','draft');
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.set_client_service_owner('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000013','e2700000-0000-4000-8000-000000000035','e2300000-0000-4000-8000-000000000001')$$,'55000','CLIENT_SERVICE_CLIENT_INACTIVE','owner assignment requires active Client');
select throws_ok($$select * from public.activate_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000013','e2700000-0000-4000-8000-000000000036')$$,'55000','CLIENT_SERVICE_CLIENT_INACTIVE','activation requires active Client');
select lives_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000013','e2700000-0000-4000-8000-000000000037')$$,'draft for archived Client may still end');

reset role;
insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on) values
 ('e2600000-0000-4000-8000-000000000012','e2200000-0000-4000-8000-000000000001','e2400000-0000-4000-8000-000000000002','e2500000-0000-4000-8000-000000000004','paused','e2300000-0000-4000-8000-000000000008',current_date-1);
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.resume_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000012','e2700000-0000-4000-8000-000000000033')$$,'55000','CLIENT_SERVICE_OWNER_INVALID','resume rejects inactive historical owner');
select lives_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000012','e2700000-0000-4000-8000-000000000034')$$,'inactive-owner paused service may still end');

-- Invalid Organization timezone is a safe failure and never silently UTC.
reset role;
update public.organizations set timezone='Not/A_Timezone' where id='e2200000-0000-4000-8000-000000000001';
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000026')$$,'22023','ORGANIZATION_TIMEZONE_INVALID','effective-date lifecycle fails safely for invalid timezone');
reset role;
select is((select count(*) from public.client_service_operations where operation_id='e2700000-0000-4000-8000-000000000026'),0::bigint,'timezone failure does not consume UUID');
update public.organizations set timezone='Pacific/Kiritimati' where id='e2200000-0000-4000-8000-000000000001';
set local role authenticated; set local "request.jwt.claim.sub"='e2100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.end_client_service('e2200000-0000-4000-8000-000000000001','e2600000-0000-4000-8000-000000000001','e2700000-0000-4000-8000-000000000026')$$,'timezone failure UUID is reusable after repair');

-- Evidence tables and terminal rows reject all mutation/deletion.
reset role;
select throws_ok($$update public.client_service_events set event_type='ended' where id=(select id from public.client_service_events limit 1)$$,'55000','CLIENT_SERVICE_EVIDENCE_IMMUTABLE','event update rejected');
select throws_ok($$delete from public.client_service_operations where operation_id='e2700000-0000-4000-8000-000000000001'$$,'55000','CLIENT_SERVICE_EVIDENCE_IMMUTABLE','operation delete rejected');
select throws_ok($$delete from public.client_services where id=(select client_service_id from g2_created)$$,'55000','CLIENT_SERVICE_DELETE_FORBIDDEN','Client Service delete rejected');
select throws_ok($$update public.client_services set status='active',ended_on=null where id=(select client_service_id from g2_created)$$,'55000','CLIENT_SERVICE_INVALID_STATE','ended service cannot reopen');

select * from finish();
rollback;

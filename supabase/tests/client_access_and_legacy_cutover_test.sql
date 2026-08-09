begin;
create extension if not exists pgtap;
select no_plan();

-- Schema, evidence, and callable-boundary contracts.
select col_type_is('public','clients','primary_account_owner_membership_id','uuid','Client account owner is uuid');
select fk_ok('public','clients',array['organization_id','primary_account_owner_membership_id'],'public','organization_memberships',array['organization_id','id'],'Client account owner has tenant-safe Membership lineage');
select has_index('public','clients','clients_organization_account_owner_status_name_idx','Client owner-scoped directory has a supporting index');
select has_table('public','client_events','Client event evidence exists');
select has_table('public','client_operations','Client operation evidence exists');
select policies_are('public','client_events',array[]::text[],'Client events have zero browser policies');
select policies_are('public','client_operations',array[]::text[],'Client operations have zero browser policies');
select table_privs_are('public','client_events','authenticated',array[]::text[],'authenticated cannot read or mutate Client events directly');
select table_privs_are('public','client_operations','authenticated',array[]::text[],'authenticated cannot read or mutate Client operations directly');
select has_trigger('public','client_events','client_events_reject_mutation','Client events reject update/delete');
select has_trigger('public','client_operations','client_operations_reject_mutation','Client operations reject update/delete');

select has_function('public','get_clients',array['uuid','text','integer'],'Client directory RPC exists');
select has_function('public','get_client_account_owner_options',array['uuid'],'account-owner option RPC exists');
select has_function('public','create_client',array['uuid','uuid','text','uuid'],'Client create RPC exists');
select has_function('public','update_client_identity',array['uuid','uuid','uuid','text'],'Client identity update RPC exists');
select has_function('public','set_client_account_owner',array['uuid','uuid','uuid','uuid'],'Client account-owner command exists');
select has_function('public','archive_client',array['uuid','uuid','uuid'],'Client archive RPC exists');
select has_function('public','restore_client',array['uuid','uuid','uuid'],'Client restore RPC exists');
select is(
  pg_catalog.pg_get_function_result('public.get_clients(uuid,text,integer)'::regprocedure),
  'TABLE(client_id uuid, name text, status text, primary_account_owner_display_name text, has_account_owner boolean, is_advertiser boolean, advertiser_status text, created_at timestamp with time zone, updated_at timestamp with time zone, can_edit boolean, can_assign_owner boolean, can_archive boolean)',
  'Client directory result contract is exact'
);
select is(
  pg_catalog.pg_get_function_result('public.get_client_account_owner_options(uuid)'::regprocedure),
  'TABLE(membership_id uuid, display_name text, role text)',
  'account-owner option result contract is exact'
);

select function_privs_are('public',function_name,arg_types,'authenticated',array['EXECUTE'],function_name||' is authenticated-only callable')
from (values
  ('get_clients',array['uuid','text','integer']::text[]),
  ('get_client_account_owner_options',array['uuid']::text[]),
  ('create_client',array['uuid','uuid','text','uuid']::text[]),
  ('update_client_identity',array['uuid','uuid','uuid','text']::text[]),
  ('set_client_account_owner',array['uuid','uuid','uuid','uuid']::text[]),
  ('archive_client',array['uuid','uuid','uuid']::text[]),
  ('restore_client',array['uuid','uuid','uuid']::text[])
) as functions(function_name,arg_types);

select policies_are('public',table_name,array[]::text[],table_name||' has no broad browser SELECT policy')
from (values ('advertisers'),('advertiser_contacts'),('advertiser_locations'),('opportunities'),('placements')) as tables(table_name);
select table_privs_are('public',table_name,'authenticated',array[]::text[],table_name||' has no authenticated direct privileges')
from (values ('advertisers'),('advertiser_contacts'),('advertiser_locations'),('opportunities'),('placements')) as tables(table_name);
select ok(
  (select relation.relrowsecurity from pg_catalog.pg_class as relation where relation.oid=('public.'||table_name)::regclass),
  table_name||' retains RLS'
)
from (values ('advertisers'),('advertiser_contacts'),('advertiser_locations'),('opportunities'),('placements')) as tables(table_name);

-- Two tenants and every role. Only active Profile + active Membership actors
-- can cross the SECURITY DEFINER boundary.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('b1100000-0000-4000-8000-000000000001','owner-g1b@example.com','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000002','admin-g1b@example.com','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000003','manager-g1b@example.com','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000004','sales-g1b@example.com','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000005','designer-g1b@example.com','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000006','finance-g1b@example.com','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000007','advertiser-g1b@example.com','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000008','inactive-profile-g1b@example.com','x','{}',now(),now()),
 ('b1100000-0000-4000-8000-000000000009','other-owner-g1b@example.com','x','{}',now(),now());
insert into public.organizations(id,name) values
 ('b1200000-0000-4000-8000-000000000001','G1B A'),
 ('b1200000-0000-4000-8000-000000000002','G1B B');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('b1300000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000001','owner','active'),
 ('b1300000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000002','administrator','active'),
 ('b1300000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000003','sales_manager','active'),
 ('b1300000-0000-4000-8000-000000000004','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000004','salesperson','active'),
 ('b1300000-0000-4000-8000-000000000005','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000005','designer','active'),
 ('b1300000-0000-4000-8000-000000000006','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000006','finance','active'),
 ('b1300000-0000-4000-8000-000000000007','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000007','advertiser','active'),
 ('b1300000-0000-4000-8000-000000000008','b1200000-0000-4000-8000-000000000001','b1100000-0000-4000-8000-000000000008','salesperson','active'),
 ('b1300000-0000-4000-8000-000000000009','b1200000-0000-4000-8000-000000000002','b1100000-0000-4000-8000-000000000009','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('b1100000-0000-4000-8000-000000000001','Olivia Owner','owner-g1b@example.com','b1200000-0000-4000-8000-000000000001','active'),
 ('b1100000-0000-4000-8000-000000000002','Ada Admin','admin-g1b@example.com','b1200000-0000-4000-8000-000000000001','active'),
 ('b1100000-0000-4000-8000-000000000003','Morgan Manager','manager-g1b@example.com','b1200000-0000-4000-8000-000000000001','active'),
 ('b1100000-0000-4000-8000-000000000004','Sam Sales','sales-g1b@example.com','b1200000-0000-4000-8000-000000000001','active'),
 ('b1100000-0000-4000-8000-000000000005','Drew Designer','designer-g1b@example.com','b1200000-0000-4000-8000-000000000001','active'),
 ('b1100000-0000-4000-8000-000000000006','Finn Finance','finance-g1b@example.com','b1200000-0000-4000-8000-000000000001','active'),
 ('b1100000-0000-4000-8000-000000000007','External Advertiser','advertiser-g1b@example.com','b1200000-0000-4000-8000-000000000001','active'),
 ('b1100000-0000-4000-8000-000000000008','Inactive Profile','inactive-profile-g1b@example.com','b1200000-0000-4000-8000-000000000001','archived'),
 ('b1100000-0000-4000-8000-000000000009','Other Owner','other-owner-g1b@example.com','b1200000-0000-4000-8000-000000000002','active')
on conflict(id) do update set display_name=excluded.display_name,active_organization_id=excluded.active_organization_id,status=excluded.status;

insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
 ('b1400000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','Sales Owned','sales owned','active','b1300000-0000-4000-8000-000000000004'),
 ('b1400000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','Unowned Client','unowned client','active',null),
 ('b1400000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000001','Archived Client','archived client','archived','b1300000-0000-4000-8000-000000000004'),
 ('b1400000-0000-4000-8000-000000000004','b1200000-0000-4000-8000-000000000002','Other Client','other client','active','b1300000-0000-4000-8000-000000000009');

insert into public.advertisers(id,organization_id,name,normalized_name,category,status) values
 ('b1500000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','Assigned Advertiser','assigned advertiser','Dental','active'),
 ('b1500000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','Unassigned Advertiser','unassigned advertiser','Retail','active'),
 ('b1500000-0000-4000-8000-000000000003','b1200000-0000-4000-8000-000000000002','Other Advertiser','other advertiser','Other','active');
insert into public.advertiser_contacts(id,organization_id,advertiser_id,name,email,phone,is_primary) values
 ('b1510000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','Sensitive Contact','private@example.com','555-0100',true);
insert into public.advertiser_locations(id,organization_id,advertiser_id,address_line_1,city,state,postal_code,is_primary) values
 ('b1520000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','1 Private Way','Atlas','NY','10001',true);
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('b1600000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','G1B Campaign','North','Postcard','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',1000,100,100,2,10000,false,'selling');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,standard_price_cents,currency,status) values
 ('b1610000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001','A1','Front',10000,'USD','reserved'),
 ('b1610000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001','A2','Back',10000,'USD','reserved');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents) values
 ('b1620000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001','b1300000-0000-4000-8000-000000000004','reserved',10000),
 ('b1620000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002','b1600000-0000-4000-8000-000000000001','b1300000-0000-4000-8000-000000000003','reserved',12000);
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
 ('b1630000-0000-4000-8000-000000000001','b1200000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001','b1610000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1620000-0000-4000-8000-000000000001','b1300000-0000-4000-8000-000000000004','reserved',10000,'USD','Dental'),
 ('b1630000-0000-4000-8000-000000000002','b1200000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001','b1610000-0000-4000-8000-000000000002','b1500000-0000-4000-8000-000000000002','b1620000-0000-4000-8000-000000000002','b1300000-0000-4000-8000-000000000003','reserved',12000,'USD','Retail');

-- Client directory projection by every role and status.
set local role authenticated;
set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_clients('b1200000-0000-4000-8000-000000000001','active',100)),4::bigint,'Owner sees all active same-tenant Clients including Advertiser identities');
select is((select count(*) from public.get_clients('b1200000-0000-4000-8000-000000000001','archived',100)),1::bigint,'Owner can explicitly read archived Clients');
select is((select count(*) from public.get_clients('b1200000-0000-4000-8000-000000000001','all',1)),1::bigint,'Client limit is enforced');
select throws_ok($$select * from public.get_clients('b1200000-0000-4000-8000-000000000001','bad',100)$$,'22023','CLIENT_INVALID_INPUT','invalid status scope is stable');
select throws_ok($$select * from public.get_clients('b1200000-0000-4000-8000-000000000001','all',201)$$,'22023','CLIENT_INVALID_INPUT','Client limit ceiling is enforced');
select is((select primary_account_owner_display_name from public.get_clients('b1200000-0000-4000-8000-000000000001','all',100) where client_id='b1400000-0000-4000-8000-000000000001'),'Sam Sales','directory exposes only safe account-owner display name');
select ok((select is_advertiser and advertiser_status='active' and not has_account_owner from public.get_clients('b1200000-0000-4000-8000-000000000001','all',100) where client_id='b1500000-0000-4000-8000-000000000001'),'Advertiser subtype state is projected without tenant or identity UUID leakage');
reset role;

set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000002';
select is((select count(*) from public.get_clients('b1200000-0000-4000-8000-000000000001','active',100)),4::bigint,'Administrator sees all Organization Clients'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000003';
select is((select count(*) from public.get_clients('b1200000-0000-4000-8000-000000000001','active',100)),4::bigint,'Sales Manager sees all Organization Clients'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000006';
select is((select count(*) from public.get_clients('b1200000-0000-4000-8000-000000000001','active',100)),4::bigint,'Finance sees safe Organization Client identity');
select ok((select bool_and(not can_edit and not can_assign_owner and not can_archive) from public.get_clients('b1200000-0000-4000-8000-000000000001','active',100)),'Finance receives no Client mutation projection'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000005';
select is((select count(*) from public.get_clients('b1200000-0000-4000-8000-000000000001','all',100)),0::bigint,'Designer receives no broad Client directory'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000004';
select results_eq($$select client_id from public.get_clients('b1200000-0000-4000-8000-000000000001','all',100) order by client_id$$,array['b1400000-0000-4000-8000-000000000001'::uuid,'b1400000-0000-4000-8000-000000000003'::uuid],'Salesperson sees only explicitly account-owned Clients and no hidden count'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_clients('b1200000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','external Advertiser is denied Client directory'); reset role;

-- Safe owner options: active target Membership/Profile, allowlisted role only.
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000001';
select results_eq($$select role from public.get_client_account_owner_options('b1200000-0000-4000-8000-000000000001') order by role$$,array['administrator','owner','sales_manager','salesperson']::text[],'owner options contain only the four allowed roles');
select is((select count(*) from public.get_client_account_owner_options('b1200000-0000-4000-8000-000000000001')),4::bigint,'inactive Profile, Designer, Finance, and external roles are absent');
select ok(pg_catalog.strpos(pg_catalog.pg_get_function_result('public.get_client_account_owner_options(uuid)'::regprocedure),'email')=0,'owner options expose no email, Profile ID, or user ID'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000004';
select throws_ok($$select * from public.get_client_account_owner_options('b1200000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','Salesperson cannot enumerate owner options'); reset role;

-- Controlled commands, exact replay, drift prevention, and lifecycle independence.
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.create_client('b1200000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000001',U&'\3000New Service Client\3000','b1300000-0000-4000-8000-000000000004')$$,'Owner creates standalone Client with canonical name and owner');
reset role;
select ok((select name='New Service Client' and normalized_name='new service client' and primary_account_owner_membership_id='b1300000-0000-4000-8000-000000000004' from public.clients where normalized_name='new service client'),'Client creation canonicalizes exactly and creates no Advertiser subtype');
select is((select count(*) from public.advertisers where id=(select id from public.clients where normalized_name='new service client')),0::bigint,'Client creation does not create Advertiser');
set local role authenticated;
select ok((select replayed from public.create_client('b1200000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000001',U&'\3000New Service Client\3000','b1300000-0000-4000-8000-000000000004')),'same operation exact replay is explicit');
select throws_ok($$select * from public.create_client('b1200000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000001','Changed Request',null)$$,'55000','CLIENT_OPERATION_CONFLICT','changed reuse of operation UUID conflicts');
select throws_ok($$select * from public.create_client('b1200000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000002','NEW SERVICE CLIENT',null)$$,'23505','CLIENT_NAME_CONFLICT','duplicate normalized Client name has stable token');
select throws_ok($$select * from public.create_client('b1200000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000003','Bad Owner','b1300000-0000-4000-8000-000000000006')$$,'22023','CLIENT_ACCOUNT_OWNER_INVALID','Finance cannot be assigned as account owner');
select throws_ok($$select * from public.create_client('b1200000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000004','Inactive Owner','b1300000-0000-4000-8000-000000000008')$$,'22023','CLIENT_ACCOUNT_OWNER_INVALID','inactive Profile cannot be assigned as account owner');

select lives_ok($$select * from public.update_client_identity('b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000005','Canonical Renamed Advertiser')$$,'Client canonical rename supports Advertiser subtype');
reset role;
select ok((select client.name=advertiser.name and client.normalized_name=advertiser.normalized_name from public.clients as client join public.advertisers as advertiser on advertiser.id=client.id where client.id='b1500000-0000-4000-8000-000000000001'),'Client rename atomically synchronizes Advertiser mirror without drift');
set local role authenticated;
select throws_ok($$select * from public.update_client_identity('b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000006','Canonical Renamed Advertiser')$$,'55000','CLIENT_NO_CHANGE','identity no-op has stable token');

select lives_ok($$select * from public.set_client_account_owner('b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000002','b1700000-0000-4000-8000-000000000007','b1300000-0000-4000-8000-000000000003')$$,'Owner assigns eligible account owner');
select lives_ok($$select * from public.set_client_account_owner('b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000002','b1700000-0000-4000-8000-000000000008',null)$$,'Owner can unassign account owner');
reset role;
select is((select primary_account_owner_membership_id from public.clients where id='b1400000-0000-4000-8000-000000000002'),null,'unassignment persists');
set local role authenticated;
select lives_ok($$select * from public.archive_client('b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000009')$$,'Owner archives Client independently');
reset role;
select is((select status::text from public.clients where id='b1500000-0000-4000-8000-000000000001'),'archived','Client becomes archived');
select is((select status::text from public.advertisers where id='b1500000-0000-4000-8000-000000000001'),'active','Client archive preserves Advertiser status');
select is((select count(*) from public.placements where advertiser_id='b1500000-0000-4000-8000-000000000001'),1::bigint,'Client archive preserves Placement history');
set local role authenticated;
select lives_ok($$select * from public.restore_client('b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000010')$$,'Owner restores archived Client');
reset role;
select is((select status::text from public.clients where id='b1500000-0000-4000-8000-000000000001'),'active','restore returns Client active');

set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000003';
select throws_ok($$select * from public.archive_client('b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000001','b1700000-0000-4000-8000-000000000011')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot archive Client'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000004';
select throws_ok($$select * from public.set_client_account_owner('b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000002','b1700000-0000-4000-8000-000000000012','b1300000-0000-4000-8000-000000000004')$$,'42501','NOT_AUTHORIZED','Salesperson cannot self-assign a Client'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.update_client_identity('b1200000-0000-4000-8000-000000000001','b1400000-0000-4000-8000-000000000004','b1700000-0000-4000-8000-000000000013','Cross Tenant Probe')$$,'22023','CLIENT_NOT_FOUND','cross-tenant Client existence is concealed'); reset role;

select is((select count(*) from public.client_operations),6::bigint,'exactly one immutable operation row exists per successful first command');
select is((select count(*) from public.client_events),6::bigint,'exactly one meaningful Client event exists per successful first command');
select results_eq($$select event_type,count(*)::bigint from public.client_events group by event_type order by event_type$$,$$values ('account_owner_changed'::text,2::bigint),('archived',1::bigint),('created',1::bigint),('identity_updated',1::bigint),('restored',1::bigint)$$,'Client evidence uses only meaningful lifecycle/change event types');
select lives_ok($$update public.client_events set event_type='restored' where false$$,'empty evidence update is harmless');
select throws_ok($$update public.client_events set event_type='restored' where id=(select id from public.client_events limit 1)$$,'55000','CLIENT_EVIDENCE_IMMUTABLE','Client evidence is immutable');

-- Legacy workflow projections retain legitimate behavior without broad reads.
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_advertisers('b1200000-0000-4000-8000-000000000001','all',200)),2::bigint,'Owner advertiser directory remains organization-wide');
select ok((public.get_advertiser_detail('b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001')->'contact'->>'email')='private@example.com','authorized detail exposes requested contact field');
select is((select count(*) from public.get_campaign_advertiser_options('b1200000-0000-4000-8000-000000000001')),2::bigint,'reservation receives active Advertiser options'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000004';
select results_eq($$select name from public.get_advertisers('b1200000-0000-4000-8000-000000000001','all',200)$$,array['Canonical Renamed Advertiser']::text[],'Salesperson advertiser directory is assignment scoped');
select ok(public.get_advertiser_detail('b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001') is not null,'assigned Salesperson may read narrow Advertiser detail');
select ok(public.get_advertiser_detail('b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000002') is null,'Salesperson cannot read cross-assignment Advertiser detail');
select is((select count(*) from public.get_campaign_placement_context('b1200000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001')),1::bigint,'Salesperson campaign Placement context is assignment scoped');
select is(jsonb_array_length(public.get_artwork_workspace_advertising_context('b1200000-0000-4000-8000-000000000001')->'placements'),1,'Salesperson artwork context is assignment scoped'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000005';
select is((select count(*) from public.get_advertisers('b1200000-0000-4000-8000-000000000001','all',200)),0::bigint,'Designer has no generic Advertiser directory');
select ok(public.get_advertiser_detail('b1200000-0000-4000-8000-000000000001','b1500000-0000-4000-8000-000000000001') is null,'Designer receives no contact/location detail directory');
select ok((select bool_and(sale_price_cents is null) from public.get_campaign_placement_context('b1200000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001')),'Designer production context redacts sale price');
select is(jsonb_array_length(public.get_artwork_workspace_advertising_context('b1200000-0000-4000-8000-000000000001')->'placements'),2,'Designer receives only Placement-backed artwork identity');
select is(public.get_advertising_report_metrics('b1200000-0000-4000-8000-000000000001')->'reserved_revenue_cents','null'::jsonb,'Designer report projection hides revenue'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000006';
select is((select count(*) from public.get_advertisers('b1200000-0000-4000-8000-000000000001','all',200)),0::bigint,'Finance has no generic Advertiser directory');
select is((select count(*) from public.get_campaign_placement_context('b1200000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001') where sale_price_cents is not null),2::bigint,'Finance retains authorized Placement financial context');
select is(jsonb_array_length(public.get_artwork_workspace_advertising_context('b1200000-0000-4000-8000-000000000001')->'placements'),0,'Finance receives no artwork workspace rows');
select is(public.get_advertising_report_metrics('b1200000-0000-4000-8000-000000000001')->'opportunity_stages','{}'::jsonb,'Finance report projection hides sales pipeline stages'); reset role;

set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_advertisers('b1200000-0000-4000-8000-000000000001','all',200)$$,'42501','NOT_AUTHORIZED','external Advertiser cannot enter internal Advertiser directory');
select throws_ok($$select * from public.get_campaign_placement_context('b1200000-0000-4000-8000-000000000001','b1600000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','external Advertiser cannot read Placement context'); reset role;

-- Browser roles cannot fall back to legacy table reads after cutover.
set local role authenticated; set local "request.jwt.claim.sub"='b1100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.advertisers$$,'42501',null,'direct Advertiser SELECT is revoked');
select throws_ok($$select * from public.advertiser_contacts$$,'42501',null,'direct contact SELECT is revoked');
select throws_ok($$select * from public.advertiser_locations$$,'42501',null,'direct location SELECT is revoked');
select throws_ok($$select * from public.opportunities$$,'42501',null,'direct Opportunity SELECT is revoked');
select throws_ok($$select * from public.placements$$,'42501',null,'direct Placement SELECT is revoked'); reset role;

-- G1C preserves the G1B cutover while permitting Client-only resources.
select col_is_null('public','advertiser_contacts','advertiser_id','contact Advertiser subtype is optional after G1C');
select col_is_null('public','advertiser_locations','advertiser_id','location Advertiser subtype is optional after G1C');
select ok((select pg_catalog.pg_get_constraintdef(oid) like '%advertiser_id IS NULL%advertiser_id = client_id%' from pg_catalog.pg_constraint where conrelid='public.advertiser_contacts'::regclass and conname='advertiser_contacts_client_advertiser_match_check'),'contact optional Advertiser link retains same-ID authority');
select ok((select pg_catalog.pg_get_constraintdef(oid) like '%advertiser_id IS NULL%advertiser_id = client_id%' from pg_catalog.pg_constraint where conrelid='public.advertiser_locations'::regclass and conname='advertiser_locations_client_advertiser_match_check'),'location optional Advertiser link retains same-ID authority');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory is unchanged');

select * from finish();
rollback;

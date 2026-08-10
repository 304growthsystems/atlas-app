begin;
create extension if not exists pgtap;
select no_plan();

-- Physical strategy, purpose normalization, evidence, and RPC boundary.
select col_is_null('public','advertiser_contacts','advertiser_id','Client Contact advertiser subtype link is optional');
select col_not_null('public','advertiser_contacts','client_id','Client Contact ownership is required');
select col_is_null('public','advertiser_locations','advertiser_id','Client Location advertiser subtype link is optional');
select col_not_null('public','advertiser_locations','client_id','Client Location ownership is required');
select ok((select pg_catalog.pg_get_constraintdef(oid) like '%advertiser_id IS NULL%advertiser_id = client_id%' from pg_catalog.pg_constraint where conrelid='public.advertiser_contacts'::regclass and conname='advertiser_contacts_client_advertiser_match_check'),'Contact optional Advertiser link must equal canonical Client');
select ok((select pg_catalog.pg_get_constraintdef(oid) like '%advertiser_id IS NULL%advertiser_id = client_id%' from pg_catalog.pg_constraint where conrelid='public.advertiser_locations'::regclass and conname='advertiser_locations_client_advertiser_match_check'),'Location optional Advertiser link must equal canonical Client');
select has_index('public','advertiser_contacts','one_primary_client_contact','Client-scoped active primary Contact uniqueness exists');
select has_index('public','advertiser_locations','one_primary_client_location','Client-scoped active primary Location uniqueness exists');

select has_table('public','client_contact_purposes','normalized Contact purposes exist');
select has_table('public','client_location_purposes','normalized Location purposes exist');
select has_table('public','client_contact_events','immutable Contact events exist');
select has_table('public','client_contact_operations','Contact operation evidence exists');
select has_table('public','client_location_events','immutable Location events exist');
select has_table('public','client_location_operations','Location operation evidence exists');
select has_trigger('public','client_contact_events','client_contact_events_reject_mutation','Contact events reject mutation');
select has_trigger('public','client_contact_operations','client_contact_operations_reject_mutation','Contact operations reject mutation');
select has_trigger('public','client_location_events','client_location_events_reject_mutation','Location events reject mutation');
select has_trigger('public','client_location_operations','client_location_operations_reject_mutation','Location operations reject mutation');

select policies_are('public',table_name,array[]::text[],table_name||' has zero policies')
from (values
  ('advertiser_contacts'),('advertiser_locations'),
  ('client_contact_purposes'),('client_location_purposes'),
  ('client_contact_events'),('client_contact_operations'),
  ('client_location_events'),('client_location_operations')
) as tables(table_name);
select ok((select relrowsecurity from pg_catalog.pg_class where oid=('public.'||table_name)::regclass),table_name||' has RLS enabled')
from (values
  ('advertiser_contacts'),('advertiser_locations'),
  ('client_contact_purposes'),('client_location_purposes'),
  ('client_contact_events'),('client_contact_operations'),
  ('client_location_events'),('client_location_operations')
) as tables(table_name);
select table_privs_are('public',table_name,role_name,array[]::text[],role_name||' has zero direct privileges on '||table_name)
from (values
  ('advertisers'),('advertiser_contacts'),('advertiser_locations'),('opportunities'),
  ('client_contact_purposes'),('client_location_purposes'),
  ('client_contact_events'),('client_contact_operations'),
  ('client_location_events'),('client_location_operations')
) as tables(table_name)
cross join (values ('anon'),('authenticated'),('service_role')) as roles(role_name);

select has_function('public',function_name,arg_types,function_name||' exists')
from (values
  ('get_client_contacts',array['uuid','uuid','integer']::text[]),
  ('get_client_locations',array['uuid','uuid','integer']::text[]),
  ('create_client_contact',array['uuid','uuid','uuid','text','text','text','text[]']::text[]),
  ('update_client_contact',array['uuid','uuid','uuid','uuid','text','text','text']::text[]),
  ('add_client_contact_purpose',array['uuid','uuid','uuid','uuid','text']::text[]),
  ('remove_client_contact_purpose',array['uuid','uuid','uuid','uuid','text']::text[]),
  ('set_client_primary_contact',array['uuid','uuid','uuid','uuid']::text[]),
  ('archive_client_contact',array['uuid','uuid','uuid','uuid']::text[]),
  ('create_client_location',array['uuid','uuid','uuid','text','text','text','text','text','text[]']::text[]),
  ('update_client_location',array['uuid','uuid','uuid','uuid','text','text','text','text','text']::text[]),
  ('add_client_location_purpose',array['uuid','uuid','uuid','uuid','text']::text[]),
  ('remove_client_location_purpose',array['uuid','uuid','uuid','uuid','text']::text[]),
  ('set_client_primary_location',array['uuid','uuid','uuid','uuid']::text[]),
  ('archive_client_location',array['uuid','uuid','uuid','uuid']::text[])
) as functions(function_name,arg_types);
select function_privs_are('public',function_name,arg_types,'authenticated',array['EXECUTE'],function_name||' is authenticated-only callable')
from (values
  ('get_client_contacts',array['uuid','uuid','integer']::text[]),
  ('get_client_locations',array['uuid','uuid','integer']::text[]),
  ('create_client_contact',array['uuid','uuid','uuid','text','text','text','text[]']::text[]),
  ('update_client_contact',array['uuid','uuid','uuid','uuid','text','text','text']::text[]),
  ('add_client_contact_purpose',array['uuid','uuid','uuid','uuid','text']::text[]),
  ('remove_client_contact_purpose',array['uuid','uuid','uuid','uuid','text']::text[]),
  ('set_client_primary_contact',array['uuid','uuid','uuid','uuid']::text[]),
  ('archive_client_contact',array['uuid','uuid','uuid','uuid']::text[]),
  ('create_client_location',array['uuid','uuid','uuid','text','text','text','text','text','text[]']::text[]),
  ('update_client_location',array['uuid','uuid','uuid','uuid','text','text','text','text','text']::text[]),
  ('add_client_location_purpose',array['uuid','uuid','uuid','uuid','text']::text[]),
  ('remove_client_location_purpose',array['uuid','uuid','uuid','uuid','text']::text[]),
  ('set_client_primary_location',array['uuid','uuid','uuid','uuid']::text[]),
  ('archive_client_location',array['uuid','uuid','uuid','uuid']::text[])
) as functions(function_name,arg_types);
select is(pg_catalog.pg_get_function_result('public.get_client_contacts(uuid,uuid,integer)'::regprocedure),'TABLE(contact_id uuid, name text, email text, phone text, purposes text[], is_primary boolean, can_edit boolean, can_delete boolean)','Contact read contract is exact and safe');
select is(pg_catalog.pg_get_function_result('public.get_client_locations(uuid,uuid,integer)'::regprocedure),'TABLE(location_id uuid, address_line_1 text, address_line_2 text, city text, state text, postal_code text, purposes text[], is_primary boolean, can_edit boolean, can_delete boolean)','Location read contract is exact and safe');

-- Two tenants and all relevant roles.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('c1100000-0000-4000-8000-000000000001','owner-g1c@example.com','x','{}',now(),now()),
 ('c1100000-0000-4000-8000-000000000002','admin-g1c@example.com','x','{}',now(),now()),
 ('c1100000-0000-4000-8000-000000000003','manager-g1c@example.com','x','{}',now(),now()),
 ('c1100000-0000-4000-8000-000000000004','sales-g1c@example.com','x','{}',now(),now()),
 ('c1100000-0000-4000-8000-000000000005','designer-g1c@example.com','x','{}',now(),now()),
 ('c1100000-0000-4000-8000-000000000006','finance-g1c@example.com','x','{}',now(),now()),
 ('c1100000-0000-4000-8000-000000000007','advertiser-g1c@example.com','x','{}',now(),now()),
 ('c1100000-0000-4000-8000-000000000008','other-g1c@example.com','x','{}',now(),now());
insert into public.organizations(id,name) values
 ('c1200000-0000-4000-8000-000000000001','G1C A'),
 ('c1200000-0000-4000-8000-000000000002','G1C B');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('c1300000-0000-4000-8000-000000000001','c1200000-0000-4000-8000-000000000001','c1100000-0000-4000-8000-000000000001','owner','active'),
 ('c1300000-0000-4000-8000-000000000002','c1200000-0000-4000-8000-000000000001','c1100000-0000-4000-8000-000000000002','administrator','active'),
 ('c1300000-0000-4000-8000-000000000003','c1200000-0000-4000-8000-000000000001','c1100000-0000-4000-8000-000000000003','sales_manager','active'),
 ('c1300000-0000-4000-8000-000000000004','c1200000-0000-4000-8000-000000000001','c1100000-0000-4000-8000-000000000004','salesperson','active'),
 ('c1300000-0000-4000-8000-000000000005','c1200000-0000-4000-8000-000000000001','c1100000-0000-4000-8000-000000000005','designer','active'),
 ('c1300000-0000-4000-8000-000000000006','c1200000-0000-4000-8000-000000000001','c1100000-0000-4000-8000-000000000006','finance','active'),
 ('c1300000-0000-4000-8000-000000000007','c1200000-0000-4000-8000-000000000001','c1100000-0000-4000-8000-000000000007','advertiser','active'),
 ('c1300000-0000-4000-8000-000000000008','c1200000-0000-4000-8000-000000000002','c1100000-0000-4000-8000-000000000008','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('c1100000-0000-4000-8000-000000000001','G1C Owner','owner-g1c@example.com','c1200000-0000-4000-8000-000000000001','active'),
 ('c1100000-0000-4000-8000-000000000002','G1C Admin','admin-g1c@example.com','c1200000-0000-4000-8000-000000000001','active'),
 ('c1100000-0000-4000-8000-000000000003','G1C Manager','manager-g1c@example.com','c1200000-0000-4000-8000-000000000001','active'),
 ('c1100000-0000-4000-8000-000000000004','G1C Sales','sales-g1c@example.com','c1200000-0000-4000-8000-000000000001','active'),
 ('c1100000-0000-4000-8000-000000000005','G1C Designer','designer-g1c@example.com','c1200000-0000-4000-8000-000000000001','active'),
 ('c1100000-0000-4000-8000-000000000006','G1C Finance','finance-g1c@example.com','c1200000-0000-4000-8000-000000000001','active'),
 ('c1100000-0000-4000-8000-000000000007','G1C External','advertiser-g1c@example.com','c1200000-0000-4000-8000-000000000001','active'),
 ('c1100000-0000-4000-8000-000000000008','G1C Other','other-g1c@example.com','c1200000-0000-4000-8000-000000000002','active')
on conflict(id) do update set display_name=excluded.display_name,active_organization_id=excluded.active_organization_id,status=excluded.status;
insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
 ('c1400000-0000-4000-8000-000000000001','c1200000-0000-4000-8000-000000000001','G1C Client','g1c client','active','c1300000-0000-4000-8000-000000000004'),
 ('c1400000-0000-4000-8000-000000000002','c1200000-0000-4000-8000-000000000001','G1C Archived','g1c archived','archived',null),
 ('c1400000-0000-4000-8000-000000000003','c1200000-0000-4000-8000-000000000002','Other Client','other client','active','c1300000-0000-4000-8000-000000000008');
-- Same-ID advertising subtype gives Designer an accepted artwork/placement context.
insert into public.advertisers(id,organization_id,name,normalized_name,category) values
 ('c1400000-0000-4000-8000-000000000001','c1200000-0000-4000-8000-000000000001','G1C Client','g1c client','Retail');
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('c1500000-0000-4000-8000-000000000001','c1200000-0000-4000-8000-000000000001','G1C Campaign','North','Postcard','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',1000,100,100,1,10000,false,'selling');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,standard_price_cents,currency,status) values
 ('c1510000-0000-4000-8000-000000000001','c1200000-0000-4000-8000-000000000001','c1500000-0000-4000-8000-000000000001','A1','Front',10000,'USD','reserved');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents) values
 ('c1520000-0000-4000-8000-000000000001','c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1500000-0000-4000-8000-000000000001','c1300000-0000-4000-8000-000000000004','reserved',10000);
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
 ('c1530000-0000-4000-8000-000000000001','c1200000-0000-4000-8000-000000000001','c1500000-0000-4000-8000-000000000001','c1510000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1520000-0000-4000-8000-000000000001','c1300000-0000-4000-8000-000000000004','reserved',10000,'USD','Retail');

set local role authenticated;
set local "request.jwt.claim.sub"='c1100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.create_client_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1600000-0000-4000-8000-000000000001','Primary Person','primary@example.com','555-0100',array['advertising','primary'])$$,'Owner creates Client Contact with explicit purposes');
select lives_ok($$select * from public.create_client_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1600000-0000-4000-8000-000000000002','Billing Person','billing@example.com',null,array['service','billing'])$$,'Owner creates multi-purpose Client Contact');
select lives_ok($$select * from public.create_client_location('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1700000-0000-4000-8000-000000000001','1 Main',null,'Buffalo','NY','14201',array['mailing','primary'])$$,'Owner creates Client Location with explicit purposes');
select lives_ok($$select * from public.create_client_location('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1700000-0000-4000-8000-000000000002','2 Main','Suite 2','Buffalo','NY','14202',array['service','billing'])$$,'Owner creates multi-purpose Client Location');
reset role;

select ok((select advertiser_id is null from public.advertiser_contacts where organization_id='c1200000-0000-4000-8000-000000000001' and name='Primary Person'),'Client-only Contact has null Advertiser subtype link');
select ok((select advertiser_id is null from public.advertiser_locations where organization_id='c1200000-0000-4000-8000-000000000001' and address_line_1='1 Main'),'Client-only Location has null Advertiser subtype link');
select results_eq($$select purpose from public.client_contact_purposes where contact_id=(select id from public.advertiser_contacts where name='Primary Person') order by case purpose when 'primary' then 1 when 'billing' then 2 when 'service' then 3 else 4 end$$,array['primary','advertising']::text[],'Contact purposes are normalized and deterministic');
select results_eq($$select purpose from public.client_location_purposes where location_id=(select id from public.advertiser_locations where address_line_1='1 Main') order by case purpose when 'primary' then 1 when 'billing' then 2 when 'mailing' then 3 else 4 end$$,array['primary','mailing']::text[],'Location purposes are normalized and deterministic');
select throws_ok($$insert into public.advertiser_contacts(organization_id,client_id,advertiser_id,name) values('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000003','Mismatch')$$,'23514',null,'Contact cannot reference a different Advertiser identity');
select throws_ok($$insert into public.advertiser_locations(organization_id,client_id,advertiser_id,address_line_1,city,state,postal_code) values('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000003','3 Main','Buffalo','NY','14203')$$,'23514',null,'Location cannot reference a different Advertiser identity');
-- Mark the remaining fixture resources as subtype-linked so primary-transition
-- tests also prove that the legacy Advertiser aggregate retains its primary.
update public.advertiser_contacts set advertiser_id=client_id
where organization_id='c1200000-0000-4000-8000-000000000001'
  and client_id='c1400000-0000-4000-8000-000000000001';
update public.advertiser_locations set advertiser_id=client_id
where organization_id='c1200000-0000-4000-8000-000000000001'
  and client_id='c1400000-0000-4000-8000-000000000001';

-- Role-projected reads.
set local role authenticated; set local "request.jwt.claim.sub"='c1100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)),2::bigint,'Owner sees all Client Contacts');
select is((select purposes from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where is_primary),array['primary','advertising']::text[],'Owner gets deterministic full Contact purposes');
select is((select count(*) from public.get_client_locations('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)),2::bigint,'Owner sees all Client Locations'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='c1100000-0000-4000-8000-000000000006';
select results_eq($$select name,purposes from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)$$,$$values ('Billing Person',array['billing']::text[])$$,'Finance sees billing Contact only with billing projection');
select results_eq($$select address_line_1,purposes from public.get_client_locations('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)$$,$$values ('2 Main',array['billing']::text[])$$,'Finance sees billing Location only'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='c1100000-0000-4000-8000-000000000004';
select results_eq($$select name,purposes from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)$$,$$values ('Primary Person',array['primary','advertising']::text[])$$,'Salesperson sees primary/advertising Contact for owned Client only');
select results_eq($$select address_line_1,purposes from public.get_client_locations('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)$$,$$values ('1 Main',array['primary','mailing']::text[])$$,'Salesperson sees primary/mailing Location for owned Client only');
select throws_ok($$select * from public.add_client_contact_purpose('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',(select contact_id from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where name='Primary Person'),'c1600000-0000-4000-8000-000000000003','billing')$$,'42501','NOT_AUTHORIZED','Salesperson has no G1C generic Contact mutation'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='c1100000-0000-4000-8000-000000000005';
select is((select count(*) from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)),2::bigint,'Designer sees service/advertising Contacts only in accepted placement context');
select is((select count(*) from public.get_client_locations('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)),0::bigint,'Designer gets no generic Client Locations'); reset role;
set local role authenticated; set local "request.jwt.claim.sub"='c1100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)$$,'42501','NOT_AUTHORIZED','external Advertiser is denied Contacts');
select throws_ok($$select * from public.get_client_locations('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100)$$,'42501','NOT_AUTHORIZED','external Advertiser is denied Locations'); reset role;

-- Idempotency, explicit primary transitions, lifecycle, validation, and archive interaction.
set local role authenticated; set local "request.jwt.claim.sub"='c1100000-0000-4000-8000-000000000001';
select ok((select replayed from public.create_client_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1600000-0000-4000-8000-000000000001','Primary Person','primary@example.com','555-0100',array['advertising','primary'])),'exact Contact create replay succeeds');
select throws_ok($$select * from public.create_client_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1600000-0000-4000-8000-000000000001','Changed Request',null,null,array[]::text[])$$,'55000','CLIENT_CONTACT_OPERATION_CONFLICT','changed Contact request conflicts');
select lives_ok($$select * from public.add_client_contact_purpose('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',(select contact_id from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where name='Primary Person'),'c1600000-0000-4000-8000-000000000004','billing')$$,'explicit Contact purpose addition succeeds');
select lives_ok($$select * from public.remove_client_contact_purpose('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',(select contact_id from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where name='Primary Person'),'c1600000-0000-4000-8000-000000000005','billing')$$,'explicit Contact purpose removal succeeds');
select lives_ok($$select * from public.set_client_primary_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',(select contact_id from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where name='Billing Person'),'c1600000-0000-4000-8000-000000000006')$$,'set primary Contact transactionally demotes the previous primary');
select is((select count(*) from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where is_primary),1::bigint,'exactly one active primary Contact remains');
select lives_ok($$select * from public.archive_client_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',(select contact_id from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where name='Primary Person'),'c1600000-0000-4000-8000-000000000007')$$,'non-primary Contact archives');
select throws_ok($$select * from public.archive_client_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',(select contact_id from public.get_client_contacts('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where name='Billing Person'),'c1600000-0000-4000-8000-000000000008')$$,'55000','CLIENT_CONTACT_PRIMARY_ARCHIVE_BLOCK','primary Contact cannot be archived until reassigned or primary removed');
select ok((select replayed from public.create_client_location('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1700000-0000-4000-8000-000000000001','1 Main',null,'Buffalo','NY','14201',array['mailing','primary'])),'exact Location create replay succeeds');
select throws_ok($$select * from public.create_client_location('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1700000-0000-4000-8000-000000000001','Changed',null,'Buffalo','NY','14201',array[]::text[])$$,'55000','CLIENT_LOCATION_OPERATION_CONFLICT','changed Location request conflicts');
select lives_ok($$select * from public.set_client_primary_location('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',(select location_id from public.get_client_locations('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where address_line_1='2 Main'),'c1700000-0000-4000-8000-000000000003')$$,'set primary Location transactionally demotes the previous primary');
select is((select count(*) from public.get_client_locations('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where is_primary),1::bigint,'exactly one active primary Location remains');
select lives_ok($$select * from public.archive_client_location('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',(select location_id from public.get_client_locations('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001',100) where address_line_1='1 Main'),'c1700000-0000-4000-8000-000000000004')$$,'non-primary Location archives');
select throws_ok($$select * from public.create_client_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000002','c1600000-0000-4000-8000-000000000009','Archived Client Contact',null,null,array[]::text[])$$,'22023','CLIENT_CONTACT_CLIENT_NOT_ACTIVE','archived Client blocks new Contact');
select throws_ok($$select * from public.create_client_location('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000002','c1700000-0000-4000-8000-000000000005','4 Main',null,'Buffalo','NY','14204',array[]::text[])$$,'22023','CLIENT_LOCATION_CLIENT_NOT_ACTIVE','archived Client blocks new Location');
select throws_ok($$select * from public.create_client_contact('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1600000-0000-4000-8000-000000000010','<Unsafe>',null,null,array[]::text[])$$,'22023','CLIENT_CONTACT_INVALID_INPUT','Contact HTML delimiters are rejected');
select throws_ok($$select * from public.create_client_location('c1200000-0000-4000-8000-000000000001','c1400000-0000-4000-8000-000000000001','c1700000-0000-4000-8000-000000000006','<Unsafe>',null,'Buffalo','NY','14204',array[]::text[])$$,'22023','CLIENT_LOCATION_INVALID_INPUT','Location HTML delimiters are rejected');
reset role;

select is((select count(*) from public.client_contact_operations where organization_id='c1200000-0000-4000-8000-000000000001' and operation_id='c1600000-0000-4000-8000-000000000001'),1::bigint,'Contact replay stores one operation');
select is((select count(*) from public.client_contact_events where organization_id='c1200000-0000-4000-8000-000000000001' and event_type='primary_changed'),1::bigint,'Contact primary transition has one immutable event');
select is((select count(*) from public.client_location_operations where organization_id='c1200000-0000-4000-8000-000000000001' and operation_id='c1700000-0000-4000-8000-000000000001'),1::bigint,'Location replay stores one operation');
select is((select count(*) from public.client_location_events where organization_id='c1200000-0000-4000-8000-000000000001' and event_type='primary_changed'),1::bigint,'Location primary transition has one immutable event');
select throws_ok($$update public.client_contact_events set event_type='updated' where organization_id='c1200000-0000-4000-8000-000000000001'$$,'55000','CLIENT_RESOURCE_EVIDENCE_IMMUTABLE','Contact evidence is immutable');
select throws_ok($$delete from public.client_location_operations where organization_id='c1200000-0000-4000-8000-000000000001'$$,'55000','CLIENT_RESOURCE_EVIDENCE_IMMUTABLE','Location operation evidence is immutable');

-- Advertiser aggregate compatibility creates and updates only its established primary resources.
set local role authenticated; set local "request.jwt.claim.sub"='c1100000-0000-4000-8000-000000000001';
select lives_ok($$select public.create_advertiser_with_details('c1200000-0000-4000-8000-000000000001','{"name":"Compatibility Advertiser","category":"Retail","contact_name":"Compatibility Contact","email":"compat@example.com","phone":"555-0200","address_line_1":"9 Main","address_line_2":"","city":"Buffalo","state":"NY","postal_code":"14209"}'::jsonb)$$,'Advertiser create remains atomic');
select lives_ok($$select * from public.create_client_contact('c1200000-0000-4000-8000-000000000001',(select advertiser_id from public.get_advertisers('c1200000-0000-4000-8000-000000000001','all',200) where name='Compatibility Advertiser'),'c1800000-0000-4000-8000-000000000001','Client-only Secondary',null,null,array['service'])$$,'Advertiser Client may retain non-primary Client-only Contact');
select lives_ok($$select * from public.create_client_location('c1200000-0000-4000-8000-000000000001',(select advertiser_id from public.get_advertisers('c1200000-0000-4000-8000-000000000001','all',200) where name='Compatibility Advertiser'),'c1800000-0000-4000-8000-000000000002','99 Service Way',null,'Buffalo','NY','14299',array['service'])$$,'Advertiser Client may retain non-primary Client-only Location');
select throws_ok($$select * from public.set_client_primary_contact('c1200000-0000-4000-8000-000000000001',(select advertiser_id from public.get_advertisers('c1200000-0000-4000-8000-000000000001','all',200) where name='Compatibility Advertiser'),(select contact_id from public.get_client_contacts('c1200000-0000-4000-8000-000000000001',(select advertiser_id from public.get_advertisers('c1200000-0000-4000-8000-000000000001','all',200) where name='Compatibility Advertiser'),100) where name='Client-only Secondary'),'c1800000-0000-4000-8000-000000000003')$$,'55000','CLIENT_CONTACT_PRIMARY_COMPATIBILITY_BLOCK','Client-only Contact cannot displace legacy Advertiser primary');
select throws_ok($$select * from public.set_client_primary_location('c1200000-0000-4000-8000-000000000001',(select advertiser_id from public.get_advertisers('c1200000-0000-4000-8000-000000000001','all',200) where name='Compatibility Advertiser'),(select location_id from public.get_client_locations('c1200000-0000-4000-8000-000000000001',(select advertiser_id from public.get_advertisers('c1200000-0000-4000-8000-000000000001','all',200) where name='Compatibility Advertiser'),100) where address_line_1='99 Service Way'),'c1800000-0000-4000-8000-000000000004')$$,'55000','CLIENT_LOCATION_PRIMARY_COMPATIBILITY_BLOCK','Client-only Location cannot displace legacy Advertiser primary');
select lives_ok($$select public.update_advertiser_with_details('c1200000-0000-4000-8000-000000000001',(select advertiser_id from public.get_advertisers('c1200000-0000-4000-8000-000000000001','all',200) where name='Compatibility Advertiser'),'{"name":"Compatibility Updated","category":"Retail","contact_name":"Compatibility Updated","email":"updated@example.com","phone":"555-0201","address_line_1":"10 Main","address_line_2":"Suite 1","city":"Buffalo","state":"NY","postal_code":"14210"}'::jsonb)$$,'Advertiser update remains atomic'); reset role;
select results_eq($$select purpose from public.client_contact_purposes where client_id=(select id from public.clients where normalized_name='compatibility updated') and contact_id=(select id from public.advertiser_contacts where client_id=(select id from public.clients where normalized_name='compatibility updated') and advertiser_id is not null)$$,array['primary']::text[],'Advertiser create assigns primary Contact purpose only');
select results_eq($$select purpose from public.client_location_purposes where client_id=(select id from public.clients where normalized_name='compatibility updated') and location_id=(select id from public.advertiser_locations where client_id=(select id from public.clients where normalized_name='compatibility updated') and advertiser_id is not null)$$,array['primary']::text[],'Advertiser create assigns primary Location purpose only');
select ok((select contact.client_id=contact.advertiser_id from public.advertiser_contacts contact join public.clients client on client.id=contact.client_id where client.normalized_name='compatibility updated' and contact.advertiser_id is not null),'Advertiser Contact preserves same-ID compatibility link');
select ok((select location.client_id=location.advertiser_id from public.advertiser_locations location join public.clients client on client.id=location.client_id where client.normalized_name='compatibility updated' and location.advertiser_id is not null),'Advertiser Location preserves same-ID compatibility link');
select is((select count(*) from public.client_contact_events where client_id=(select id from public.clients where normalized_name='compatibility updated') and event_type='updated'),1::bigint,'Advertiser update records meaningful Contact evidence');
select is((select count(*) from public.client_location_events where client_id=(select id from public.clients where normalized_name='compatibility updated') and event_type='updated'),1::bigint,'Advertiser update records meaningful Location evidence');

select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory is unchanged');
select ok(pg_catalog.strpos(pg_catalog.pg_get_functiondef('public.get_task_relation_options(uuid,text,integer)'::regprocedure),'''client''')>0
  and pg_catalog.strpos(pg_catalog.pg_get_functiondef('public.get_task_relation_options(uuid,text,integer)'::regprocedure),'''client_contact''')=0
  and pg_catalog.strpos(pg_catalog.pg_get_functiondef('public.get_task_relation_options(uuid,text,integer)'::regprocedure),'''client_location''')=0,
  'G3C adds Client but no Contact/Location Task relations');

select * from finish();
rollback;

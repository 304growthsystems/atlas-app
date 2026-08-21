begin;
create extension if not exists pgtap;
select no_plan();

-- Client identity contract.
select has_table('public', 'clients', 'Client identity table exists');
select ok(
  (select owner_role.rolname = 'postgres'
   from pg_catalog.pg_class as relation
   join pg_catalog.pg_namespace as namespace on namespace.oid = relation.relnamespace
   join pg_catalog.pg_roles as owner_role on owner_role.oid = relation.relowner
   where namespace.nspname = 'public' and relation.relname = 'clients'),
  'Client table is owned by postgres'
);
select columns_are(
  'public', 'clients',
  array['id','organization_id','name','normalized_name','status','created_at','updated_at','primary_account_owner_membership_id'],
  'Client retains the G1A identity columns plus G1B account ownership'
);
select col_type_is('public','clients','id','uuid','Client id is uuid');
select col_type_is('public','clients','organization_id','uuid','Client organization is uuid');
select col_type_is('public','clients','name','text','Client name is text');
select col_type_is('public','clients','normalized_name','text','Client normalized name is text');
select col_type_is('public','clients','status','record_status','Client status uses the established identity enum');
select col_type_is('public','clients','created_at','timestamp with time zone','Client created_at is timestamptz');
select col_type_is('public','clients','updated_at','timestamp with time zone','Client updated_at is timestamptz');
select col_not_null('public','clients','id','Client id is required');
select col_not_null('public','clients','organization_id','Client organization is required');
select col_not_null('public','clients','name','Client name is required');
select col_not_null('public','clients','normalized_name','Client normalized name is required');
select col_not_null('public','clients','status','Client status is required');
select col_not_null('public','clients','created_at','Client created_at is required');
select col_not_null('public','clients','updated_at','Client updated_at is required');
select col_has_default('public','clients','id','Client id has a generated default');
select col_has_default('public','clients','status','Client status has an active default');
select col_has_default('public','clients','created_at','Client created_at has a transaction-time default');
select col_has_default('public','clients','updated_at','Client updated_at has a transaction-time default');
select has_pk('public','clients','Client has a primary key');
select index_is_unique('public','clients','clients_organization_id_key','Client has tenant-safe unique identity');
select index_is_unique('public','clients','clients_organization_normalized_name_key','Client normalized name is tenant unique');
select fk_ok('public','clients',array['organization_id'],'public','organizations',array['id'],'Client belongs to an Organization');
select has_trigger('public','clients','clients_set_updated_at','Client updated_at is maintained');
select has_trigger('public','clients','clients_protect_linked_identity','linked Client identity has a protected mutation boundary');
select ok(
  (select relation.relrowsecurity
   from pg_catalog.pg_class as relation
   join pg_catalog.pg_namespace as namespace on namespace.oid = relation.relnamespace
   where namespace.nspname='public' and relation.relname='clients'),
  'Client RLS is enabled'
);
select policies_are('public','clients',array[]::text[],'Client has zero browser policies');
select table_privs_are('public','clients','anon',array[]::text[],'anon has no Client table privileges');
select table_privs_are('public','clients','authenticated',array[]::text[],'authenticated has no Client table privileges');
select table_privs_are('public','clients','service_role',array[]::text[],'service role has no Client table privileges');
select ok(
  not exists (
    select 1
    from pg_catalog.pg_class as relation
    join pg_catalog.pg_namespace as namespace on namespace.oid = relation.relnamespace
    cross join lateral pg_catalog.aclexplode(
      coalesce(relation.relacl, pg_catalog.acldefault('r', relation.relowner))
    ) as privilege
    where namespace.nspname='public' and relation.relname='clients'
      and privilege.grantee=0
  ),
  'PUBLIC has no Client table privileges'
);
select has_function('public','create_client',array['uuid','uuid','text','uuid'],'G1B adds controlled Client creation');

-- Additive subtype and ownership schema.
select fk_ok('public','advertisers',array['organization_id','id'],'public','clients',array['organization_id','id'],'Advertiser is a tenant-safe same-ID Client subtype');
select col_type_is('public','advertiser_contacts','client_id','uuid','contact Client owner is uuid');
select col_not_null('public','advertiser_contacts','client_id','contact Client owner is required');
select fk_ok('public','advertiser_contacts',array['organization_id','client_id'],'public','clients',array['organization_id','id'],'contact has tenant-safe Client FK');
select fk_ok('public','advertiser_contacts',array['organization_id','advertiser_id'],'public','advertisers',array['organization_id','id'],'contact retains advertiser FK');
select has_index('public','advertiser_contacts','advertiser_contacts_client_id_idx','contact Client FK has supporting index');
select col_type_is('public','advertiser_locations','client_id','uuid','location Client owner is uuid');
select col_not_null('public','advertiser_locations','client_id','location Client owner is required');
select fk_ok('public','advertiser_locations',array['organization_id','client_id'],'public','clients',array['organization_id','id'],'location has tenant-safe Client FK');
select fk_ok('public','advertiser_locations',array['organization_id','advertiser_id'],'public','advertisers',array['organization_id','id'],'location retains advertiser FK');
select has_index('public','advertiser_locations','advertiser_locations_client_id_idx','location Client FK has supporting index');
select has_trigger('public','advertisers','advertisers_synchronize_client_identity','Advertiser compatibility writes synchronize Client identity');
select has_trigger('public','advertiser_contacts','advertiser_contacts_default_client_owner','legacy contact inserts inherit Client identity');
select has_trigger('public','advertiser_locations','advertiser_locations_default_client_owner','legacy location inserts inherit Client identity');

-- Representative fixtures use the pre-G1A direct-insert shape. Compatibility
-- triggers must create the same-ID Client and populate additive ownership.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('a1100000-0000-4000-8000-000000000001','owner-g1a@example.com','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000002','sales-g1a@example.com','x','{}',now(),now());
insert into public.organizations(id,name) values
 ('a1200000-0000-4000-8000-000000000001','G1A A'),
 ('a1200000-0000-4000-8000-000000000002','G1A B');
insert into public.organization_direct_mail_entitlements(organization_id,enabled)
values ('a1200000-0000-4000-8000-000000000001',true);
insert into public.organization_memberships(id,organization_id,user_id,role) values
 ('a1300000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000001','owner'),
 ('a1300000-0000-4000-8000-000000000002','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000002','salesperson');
insert into public.profiles(id,normalized_email,active_organization_id) values
 ('a1100000-0000-4000-8000-000000000001','owner-g1a@example.com','a1200000-0000-4000-8000-000000000001'),
 ('a1100000-0000-4000-8000-000000000002','sales-g1a@example.com','a1200000-0000-4000-8000-000000000001')
on conflict(id) do update set active_organization_id=excluded.active_organization_id;

insert into public.advertisers(id,organization_id,name,normalized_name,category,status) values
 ('a1400000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','Active Advertiser','legacy-value','Dental','active'),
 ('a1400000-0000-4000-8000-000000000002','a1200000-0000-4000-8000-000000000001','Archived Advertiser','legacy-value-2','Retail','archived'),
 ('a1400000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000002','Other Tenant','legacy-value-3','Services','active');

insert into public.advertiser_contacts(id,organization_id,advertiser_id,name,is_primary) values
 ('a1500000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001','Primary Contact',true);
insert into public.advertiser_locations(id,organization_id,advertiser_id,address_line_1,city,state,postal_code,is_primary) values
 ('a1600000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001','1 Main','Atlas','NY','10001',true);

select results_eq($$select count(*)::bigint from public.clients$$,array[3::bigint],'one Client is created per legacy-shape Advertiser');
select results_eq($$
  select count(*)::bigint from public.advertisers as advertiser
  join public.clients as client
    on client.id=advertiser.id and client.organization_id=advertiser.organization_id
  where client.name=advertiser.name and client.normalized_name=advertiser.normalized_name
$$,array[3::bigint],'all Advertisers have aligned same-ID same-tenant Client identities');
select is((select normalized_name from public.clients where id='a1400000-0000-4000-8000-000000000001'),'active advertiser','Client normalized name is authoritative and deterministic');
select is((select status::text from public.clients where id='a1400000-0000-4000-8000-000000000002'),'active','archived Advertiser receives an active Client identity');
select is((select status::text from public.advertisers where id='a1400000-0000-4000-8000-000000000002'),'archived','archived advertising participation remains archived');
select is((select client_id from public.advertiser_contacts where id='a1500000-0000-4000-8000-000000000001'),'a1400000-0000-4000-8000-000000000001'::uuid,'legacy contact inherits same Client identity');
select is((select advertiser_id from public.advertiser_contacts where id='a1500000-0000-4000-8000-000000000001'),'a1400000-0000-4000-8000-000000000001'::uuid,'contact advertiser_id remains intact');
select is((select client_id from public.advertiser_locations where id='a1600000-0000-4000-8000-000000000001'),'a1400000-0000-4000-8000-000000000001'::uuid,'legacy location inherits same Client identity');
select is((select advertiser_id from public.advertiser_locations where id='a1600000-0000-4000-8000-000000000001'),'a1400000-0000-4000-8000-000000000001'::uuid,'location advertiser_id remains intact');

select throws_ok($$insert into public.clients(organization_id,name,normalized_name) values('a1200000-0000-4000-8000-000000000001','  Not Canonical  ','not canonical')$$,'23514',null,'Client rejects untrimmed identity');
select throws_ok($$insert into public.clients(organization_id,name,normalized_name) values('a1200000-0000-4000-8000-000000000001','<Unsafe>','<unsafe>')$$,'23514',null,'Client rejects HTML delimiters');
select throws_ok($$insert into public.clients(organization_id,name,normalized_name) values('a1200000-0000-4000-8000-000000000001',('Unsafe'||chr(10)||'Name'),('unsafe'||chr(10)||'name'))$$,'23514',null,'Client rejects control characters');
select throws_ok($$insert into public.clients(organization_id,name,normalized_name) values('a1200000-0000-4000-8000-000000000001','Mismatch','wrong')$$,'23514',null,'Client rejects non-authoritative normalized name');
select throws_ok($$insert into public.clients(organization_id,name,normalized_name,status) values('a1200000-0000-4000-8000-000000000001','Bad Status','bad status','pending')$$,'22P02',null,'Client rejects unknown status');
select throws_ok($$insert into public.clients(organization_id,name,normalized_name) values('a1200000-0000-4000-8000-000000000001','ACTIVE ADVERTISER','active advertiser')$$,'23505',null,'Client normalized name uniqueness is tenant scoped');
select lives_ok($$insert into public.clients(id,organization_id,name,normalized_name,status) values('a1700000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','Client Only','client only','archived')$$,'Client-only identity is representable');
select throws_ok($$update public.clients set name='Drift',normalized_name='drift' where id='a1400000-0000-4000-8000-000000000001'$$,'55000','CLIENT_IDENTITY_UPDATE_RPC_REQUIRED','linked Client cannot be edited outside a controlled compatibility path');
select throws_ok($$delete from public.clients where id='a1400000-0000-4000-8000-000000000001'$$,'23503',null,'Client cannot be deleted underneath an Advertiser');
select throws_ok($$insert into public.advertisers(id,organization_id,name,normalized_name,category) values('a1400000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000001','Cross Tenant','cross tenant','Other')$$,'23503','ADVERTISER_CLIENT_TENANT_MISMATCH','same UUID cannot become a cross-tenant subtype');
select throws_ok($$insert into public.advertiser_contacts(organization_id,advertiser_id,client_id,name) values('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000002','Mismatch')$$,'23514',null,'contact Client and Advertiser identities cannot mismatch');
select throws_ok($$insert into public.advertiser_locations(organization_id,advertiser_id,client_id,address_line_1,city,state,postal_code) values('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000002','2 Main','Atlas','NY','10001')$$,'23514',null,'location Client and Advertiser identities cannot mismatch');

create function pg_temp.advertiser_payload(p_name text, p_email text default 'new-g1a@example.com', p_category text default 'Dental') returns jsonb language sql immutable as $$
 select jsonb_build_object('name',p_name,'category',p_category,'contact_name','New Contact','email',p_email,'phone','555-0100','address_line_1','22 New St','address_line_2','Suite 2','city','Atlas','state','NY','postal_code','10002')
$$;

-- Preserve G1A's authenticated command-plus-row-inspection fixture inside this
-- transaction. G1B independently proves the production grant/policy is gone.
grant select on public.advertisers to authenticated;
create policy test_legacy_advertisers_read on public.advertisers for select to authenticated using(public.is_internal_org_member(organization_id));
set local role authenticated;
set local "request.jwt.claim.sub" = 'a1100000-0000-4000-8000-000000000001';
select lives_ok($$select public.create_advertiser_with_details('a1200000-0000-4000-8000-000000000001',pg_temp.advertiser_payload(U&'\3000New Client\3000'))$$,'existing Advertiser create workflow remains authorized and accepts canonicalizable identity');
reset role;

select results_eq($$select count(*)::bigint from public.advertisers where normalized_name='new client'$$,array[1::bigint],'create workflow creates one Advertiser');
select results_eq($$select count(*)::bigint from public.clients where normalized_name='new client'$$,array[1::bigint],'create workflow creates exactly one Client');
select ok((select advertiser.id=client.id and advertiser.organization_id=client.organization_id and advertiser.name=client.name from public.advertisers as advertiser join public.clients as client on client.id=advertiser.id where advertiser.normalized_name='new client'),'create workflow uses one aligned UUID and canonical name');
select ok((select contact.client_id=contact.advertiser_id from public.advertiser_contacts as contact join public.advertisers as advertiser on advertiser.id=contact.advertiser_id where advertiser.normalized_name='new client' and contact.is_primary),'create workflow populates primary contact Client ownership');
select ok((select location.client_id=location.advertiser_id from public.advertiser_locations as location join public.advertisers as advertiser on advertiser.id=location.advertiser_id where advertiser.normalized_name='new client' and location.is_primary),'create workflow populates primary location Client ownership');
select results_eq($$select count(*)::bigint from public.audit_events where event_type='advertiser.created' and entity_id=(select id from public.advertisers where normalized_name='new client')$$,array[1::bigint],'create workflow retains one advertiser audit event');

set local role authenticated;
set local "request.jwt.claim.sub" = 'a1100000-0000-4000-8000-000000000001';
select throws_ok($$select public.create_advertiser_with_details('a1200000-0000-4000-8000-000000000001',pg_temp.advertiser_payload('Atomic Failure','bad @example.com'))$$,'22023','INVALID_CONTACT_EMAIL','create workflow failure is atomic');
reset role;
select results_eq($$select count(*)::bigint from public.clients where normalized_name='atomic failure'$$,array[0::bigint],'failed creation leaves no Client');
select results_eq($$select count(*)::bigint from public.advertisers where normalized_name='atomic failure'$$,array[0::bigint],'failed creation leaves no Advertiser');

set local role authenticated;
set local "request.jwt.claim.sub" = 'a1100000-0000-4000-8000-000000000001';
select lives_ok($$select public.update_advertiser_with_details('a1200000-0000-4000-8000-000000000001',(select id from public.advertisers where normalized_name='new client'),pg_temp.advertiser_payload(U&'\3000Renamed Client\3000','renamed@example.com','Retail'))$$,'Advertiser update atomically changes shared Client identity');
reset role;
select is((select name from public.clients where normalized_name='renamed client'),'Renamed Client','Client stores canonical updated name');
select is((select name from public.advertisers where normalized_name='renamed client'),'Renamed Client','Advertiser compatibility name stays synchronized');
select is((select category from public.advertisers where normalized_name='renamed client'),'Retail','advertising category remains on Advertiser');
select is((select status::text from public.clients where normalized_name='renamed client'),'active','category update does not mutate Client lifecycle');

set local role authenticated;
set local "request.jwt.claim.sub" = 'a1100000-0000-4000-8000-000000000001';
select throws_ok($$select public.update_advertiser_with_details('a1200000-0000-4000-8000-000000000001',(select id from public.advertisers where normalized_name='renamed client'),pg_temp.advertiser_payload('Active Advertiser'))$$,'23505','DUPLICATE_ADVERTISER','failed duplicate update is rejected');
reset role;
select ok((select client.name=advertiser.name and client.normalized_name=advertiser.normalized_name from public.advertisers as advertiser join public.clients as client on client.id=advertiser.id where advertiser.normalized_name='renamed client'),'failed update cannot drift Client and Advertiser names');

set local role authenticated;
set local "request.jwt.claim.sub" = 'a1100000-0000-4000-8000-000000000001';
select lives_ok($$select public.change_advertiser_status('a1200000-0000-4000-8000-000000000001',(select id from public.advertisers where normalized_name='renamed client'),'archived')$$,'Advertiser subtype status workflow remains operational');
reset role;
select is((select status::text from public.advertisers where normalized_name='renamed client'),'archived','Advertiser subtype becomes archived');
select is((select status::text from public.clients where normalized_name='renamed client'),'active','Advertiser archive does not couple Client status');

set local role authenticated;
set local "request.jwt.claim.sub" = 'a1100000-0000-4000-8000-000000000002';
select throws_ok($$select public.create_advertiser_with_details('a1200000-0000-4000-8000-000000000001',pg_temp.advertiser_payload('Unauthorized'))$$,'42501','NOT_AUTHORIZED','existing salesperson create denial is retained');
select throws_ok($$select public.update_advertiser_with_details('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001',pg_temp.advertiser_payload('Unauthorized'))$$,'42501','NOT_AUTHORIZED','existing salesperson update denial is retained');
select throws_ok($$select public.change_advertiser_status('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001','archived')$$,'42501','NOT_AUTHORIZED','existing salesperson status denial is retained');
reset role;

-- Existing advertising domains continue to reference Advertiser, not Client.
select fk_ok('public','opportunities',array['organization_id','advertiser_id'],'public','advertisers',array['organization_id','id'],'Opportunity FK remains Advertiser-scoped');
select fk_ok('public','placements',array['organization_id','advertiser_id'],'public','advertisers',array['organization_id','id'],'Placement FK remains Advertiser-scoped');
select fk_ok('public','placement_payment_requirements',array['organization_id','advertiser_id'],'public','advertisers',array['organization_id','id'],'Placement finance requirement remains Advertiser-scoped');
select fk_ok('public','payment_receipts',array['organization_id','advertiser_id'],'public','advertisers',array['organization_id','id'],'payment receipt remains Advertiser-scoped');
select has_function('public','confirm_reserved_placement',array['uuid','uuid','uuid'],'controlled Placement confirmation remains installed');
select has_function('public','get_campaign_production_readiness',array['uuid','uuid'],'production readiness read model remains installed');
select has_function('public','get_operational_attention',array['uuid','integer'],'F1 operational attention remains installed');
select ok(
  (select pg_catalog.strpos(pg_catalog.pg_get_constraintdef(constraint_row.oid), '''advertiser''') > 0
      and pg_catalog.strpos(pg_catalog.pg_get_constraintdef(constraint_row.oid), '''client''') > 0
      and pg_catalog.strpos(pg_catalog.pg_get_constraintdef(constraint_row.oid), '''client_service''') > 0
      and pg_catalog.strpos(pg_catalog.pg_get_constraintdef(constraint_row.oid), '''service_obligation''') > 0
   from pg_catalog.pg_constraint as constraint_row
   where constraint_row.conrelid='public.tasks'::regclass
     and constraint_row.conname='tasks_related_entity_pair_check'),
  'G3C Task relation taxonomy retains Advertiser and adds Client/service relations'
);
select ok(public.task_relation_permitted('a1200000-0000-4000-8000-000000000001','a1300000-0000-4000-8000-000000000001','owner','advertiser','a1400000-0000-4000-8000-000000000001'),'Task advertiser relation still resolves the same Advertiser ID');

insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('a1800000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','G1A Reservation','North','Postcard','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',1000,0,0,1,10000,false,'selling');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,standard_price_cents,currency) values
 ('a1900000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1800000-0000-4000-8000-000000000001','A1','Front',10000,'USD');
set local role authenticated;
set local "request.jwt.claim.sub" = 'a1100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.reserve_campaign_slot('a1200000-0000-4000-8000-000000000001','a1900000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001',10000)$$,'Campaign reservation still accepts the unchanged Advertiser ID');
select lives_ok($$select count(*) from public.get_operational_attention('a1200000-0000-4000-8000-000000000001',100)$$,'F1 attention read remains compatible with same-ID Client foundation');
reset role;
select ok((select placement.advertiser_id=advertiser.id and advertiser.id=client.id from public.placements as placement join public.advertisers as advertiser on advertiser.id=placement.advertiser_id join public.clients as client on client.id=advertiser.id where placement.campaign_id='a1800000-0000-4000-8000-000000000001'),'Campaign reservation preserves Advertiser identity through Placement and Client subtype');
select ok((select opportunity.advertiser_id=advertiser.id and advertiser.id=client.id from public.opportunities as opportunity join public.advertisers as advertiser on advertiser.id=opportunity.advertiser_id join public.clients as client on client.id=advertiser.id where opportunity.campaign_id='a1800000-0000-4000-8000-000000000001'),'Campaign reservation preserves Advertiser identity through Opportunity and Client subtype');

select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory is unchanged');
select * from finish();
rollback;

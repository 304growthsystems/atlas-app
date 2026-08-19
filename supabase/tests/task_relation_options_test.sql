begin;
create extension if not exists pgtap;
select plan(45);

select has_function('public','get_task_relation_options',array['uuid','text','integer'],
  'relation-options RPC exists');
select is(pg_catalog.pg_get_function_arguments(
  'public.get_task_relation_options(uuid,text,integer)'::regprocedure),
  'p_org_id uuid, p_relation_type text, p_limit integer DEFAULT 100',
  'relation-options signature is exact');
select is(pg_catalog.pg_get_function_result(
  'public.get_task_relation_options(uuid,text,integer)'::regprocedure),
  'TABLE(relation_type text, relation_id uuid, display_label text, secondary_label text)',
  'relation-options schema is minimal');
select is_definer('public','get_task_relation_options',array['uuid','text','integer'],
  'relation-options RPC is SECURITY DEFINER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc
  where oid='public.get_task_relation_options(uuid,text,integer)'::regprocedure),
  'postgres','relation-options owner is postgres');
select is((select proconfig from pg_catalog.pg_proc
  where oid='public.get_task_relation_options(uuid,text,integer)'::regprocedure),
  array['search_path=""']::text[],'relation-options search path is empty');
select is((select provolatile from pg_catalog.pg_proc
  where oid='public.get_task_relation_options(uuid,text,integer)'::regprocedure),
  's'::"char",'relation-options RPC is STABLE');
select ok((select prosrc !~* '\mexecute\M' from pg_catalog.pg_proc
  where oid='public.get_task_relation_options(uuid,text,integer)'::regprocedure),
  'relation-options RPC has no dynamic SQL');
select ok(not has_function_privilege('public',
  'public.get_task_relation_options(uuid,text,integer)','execute'),
  'PUBLIC cannot execute relation options');
select function_privs_are('public','get_task_relation_options',array['uuid','text','integer'],
  'anon',array[]::text[],'anon cannot execute relation options');
select function_privs_are('public','get_task_relation_options',array['uuid','text','integer'],
  'authenticated',array['EXECUTE'],'authenticated can execute relation options');
select function_privs_are('public','get_task_relation_options',array['uuid','text','integer'],
  'service_role',array[]::text[],'service role cannot execute relation options');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('f5000000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'f5-relation-'||n||'@example.com','x','{}',pg_catalog.now(),pg_catalog.now()
from pg_catalog.generate_series(1,11) as n;
insert into public.organizations(id,name,status) values
 ('f5100000-0000-0000-0000-000000000001','F5 Relation Primary','active'),
 ('f5100000-0000-0000-0000-000000000002','F5 Relation Foreign','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
select ('f5000000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'Relation Member '||n,'f5-relation-'||n||'@example.com',
  case when n=8 then 'f5100000-0000-0000-0000-000000000002'::uuid
    when n=11 then 'f5100000-0000-0000-0000-000000000002'::uuid
    else 'f5100000-0000-0000-0000-000000000001'::uuid end,
  case when n=9 then 'archived' else 'active' end::public.record_status
from pg_catalog.generate_series(1,11) as n;
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('f5200000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000001','owner','active'),
 ('f5200000-0000-0000-0000-000000000002','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000002','administrator','active'),
 ('f5200000-0000-0000-0000-000000000003','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000003','finance','active'),
 ('f5200000-0000-0000-0000-000000000004','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000004','sales_manager','active'),
 ('f5200000-0000-0000-0000-000000000005','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000005','designer','active'),
 ('f5200000-0000-0000-0000-000000000006','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000006','salesperson','active'),
 ('f5200000-0000-0000-0000-000000000007','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000007','advertiser','active'),
 ('f5200000-0000-0000-0000-000000000008','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000008','salesperson','active'),
 ('f5200000-0000-0000-0000-000000000009','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000009','salesperson','active'),
 ('f5200000-0000-0000-0000-000000000010','f5100000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000010','salesperson','archived'),
 ('f5200000-0000-0000-0000-000000000011','f5100000-0000-0000-0000-000000000002','f5000000-0000-0000-0000-000000000011','owner','active');

insert into public.advertisers(id,organization_id,name,normalized_name,category,status) values
 ('f5300000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','Acme Market','acme market','Retail','active'),
 ('f5300000-0000-0000-0000-000000000002','f5100000-0000-0000-0000-000000000001','Bravo Shop','bravo shop','Services','active');
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,
 publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,
 mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,
 configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('f5400000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','Autumn Atlas','North','Postcard','USD','2090-06-01','2090-01-01','2090-02-01','2090-03-01','2090-04-01',1000,100,100,1,100,false,'selling'),
 ('f5400000-0000-0000-0000-000000000002','f5100000-0000-0000-0000-000000000001','Winter Atlas','South','Postcard','USD','2091-06-01','2091-01-01','2091-02-01','2091-03-01','2091-04-01',1000,100,100,1,100,false,'selling');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
 ('f5410000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5400000-0000-0000-0000-000000000001','Slot 1','Front','reserved',100,'USD'),
 ('f5410000-0000-0000-0000-000000000002','f5100000-0000-0000-0000-000000000001','f5400000-0000-0000-0000-000000000002','Slot 1','Front','reserved',100,'USD');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
 ('f5500000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5300000-0000-0000-0000-000000000001','f5400000-0000-0000-0000-000000000001','f5200000-0000-0000-0000-000000000006','reserved'),
 ('f5500000-0000-0000-0000-000000000002','f5100000-0000-0000-0000-000000000001','f5300000-0000-0000-0000-000000000002','f5400000-0000-0000-0000-000000000002','f5200000-0000-0000-0000-000000000008','reserved');
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,
 opportunity_id,assigned_membership_id,status,sale_price_cents,currency) values
 ('f5600000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5400000-0000-0000-0000-000000000001','f5410000-0000-0000-0000-000000000001','f5300000-0000-0000-0000-000000000001','f5500000-0000-0000-0000-000000000001','f5200000-0000-0000-0000-000000000006','reserved',100,'USD');
insert into public.artwork_packages(id,organization_id,placement_id,requirement_summary,
 required_asset_count,due_at,requested_by_membership_id) values
 ('f5700000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5600000-0000-0000-0000-000000000001','Print ready artwork',1,'2090-01-01','f5200000-0000-0000-0000-000000000005');
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,
 received_at,payment_method,recorded_by_membership_id) values
 ('f5800000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5300000-0000-0000-0000-000000000001',1000,'USD','2026-08-08','ach','f5200000-0000-0000-0000-000000000003');
insert into public.campaign_production_releases(id,organization_id,campaign_id,operation_id,
 source_status,target_status,releasing_membership_id) values
 ('f5900000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5400000-0000-0000-0000-000000000001','f5910000-0000-0000-0000-000000000001','proofing','ready_for_print','f5200000-0000-0000-0000-000000000001');
insert into public.campaign_production_packages(id,organization_id,campaign_id,
 campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,
 manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,
 creating_membership_id) values
 ('f5920000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5400000-0000-0000-0000-000000000001','f5900000-0000-0000-0000-000000000001','f5930000-0000-0000-0000-000000000001',1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'f5200000-0000-0000-0000-000000000001');
-- This relation-label fixture deliberately omits package child/Storage evidence.
set local session_replication_role = replica;
insert into public.campaign_printer_submissions(id,organization_id,campaign_id,
 campaign_production_release_id,campaign_production_package_id,operation_id,source_status,
 target_status,submitting_membership_id,submission_method,printer_name,
 request_fingerprint_sha256_checksum) values
 ('f5940000-0000-0000-0000-000000000001','f5100000-0000-0000-0000-000000000001','f5400000-0000-0000-0000-000000000001','f5900000-0000-0000-0000-000000000001','f5920000-0000-0000-0000-000000000001','f5950000-0000-0000-0000-000000000001','ready_for_print','sent_to_printer','f5200000-0000-0000-0000-000000000001','email','Atlas Printer',repeat('c',64));
set local session_replication_role = origin;

set local role authenticated;
reset "request.jwt.claim.sub";
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')$$,
  '28000','AUTH_REQUIRED','unauthenticated caller is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000009',true);
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')$$,
  '42501','NOT_AUTHORIZED','inactive Profile is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000010',true);
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')$$,
  '42501','NOT_AUTHORIZED','inactive Membership is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000008',true);
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')$$,
  '42501','NOT_AUTHORIZED','wrong selected Organization is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000011',true);
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')$$,
  '42501','NOT_AUTHORIZED','foreign tenant caller is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000007',true);
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')$$,
  '42501','NOT_AUTHORIZED','Advertiser is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000001',true);
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')),2::bigint,'Owner sees campaigns');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','advertiser')),2::bigint,'Owner sees advertisers');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','opportunity')),2::bigint,'Owner sees opportunities');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','placement')),1::bigint,'Owner sees placements');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','artwork_package')),1::bigint,'Owner sees artwork packages');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','payment_receipt')),1::bigint,'Owner sees payment receipts');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','production_package')),1::bigint,'Owner sees production packages');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','printer_submission')),1::bigint,'Owner sees printer submissions');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000002',true);
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','printer_submission')),1::bigint,'Administrator has full projection');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000003',true);
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','payment_receipt')),1::bigint,'Finance receives precise receipt options');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','artwork_package')),0::bigint,'Finance is excluded from artwork options');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000004',true);
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','artwork_package')),1::bigint,'Sales Manager receives artwork options');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','payment_receipt')),0::bigint,'Sales Manager receipt exclusion reveals no cardinality');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','production_package')),0::bigint,'Sales Manager production exclusion reveals no cardinality');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000005',true);
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','production_package')),1::bigint,'Designer receives production evidence options');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','payment_receipt')),0::bigint,'Designer receives no Finance options');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000006',true);
select results_eq($$select display_label from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')$$,
  array['Autumn Atlas']::text[],'Salesperson campaign options are assignment scoped');
select results_eq($$select display_label from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','opportunity')$$,
  array['Acme Market — Autumn Atlas']::text[],'Salesperson opportunity options are assignment scoped');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','payment_receipt')),0::bigint,'Salesperson Finance exclusion is empty');
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','website')$$,
  '22023','TASK_INVALID_INPUT','unknown relation type is rejected');
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign',0)$$,
  '22023','TASK_INVALID_INPUT','zero limit is rejected');
select throws_ok($$select * from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign',201)$$,
  '22023','TASK_INVALID_INPUT','limit over 200 is rejected');
select is((select pg_catalog.count(*) from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign',1)),1::bigint,'limit is applied');
select pg_catalog.set_config('request.jwt.claim.sub','f5000000-0000-0000-0000-000000000001',true);
select results_eq($$select display_label from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','campaign')$$,
  array['Autumn Atlas','Winter Atlas']::text[],'ordering is deterministic by safe label');
select ok(not exists(select 1 from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','payment_receipt') where display_label ~* '[0-9a-f]{8}-[0-9a-f]{4}'),'labels never fall back to UUIDs');
select results_eq($$select display_label,secondary_label from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','payment_receipt')$$,
  $$select 'Acme Market — Payment receipt'::text,'2026-08-08'::text$$,'payment label omits amount and evidence ID');
select results_eq($$select display_label,secondary_label from public.get_task_relation_options('f5100000-0000-0000-0000-000000000001','production_package')$$,
  $$select 'Autumn Atlas — Production package'::text,'Version 1'::text$$,'production label omits Storage and hashes');

select * from finish();
rollback;

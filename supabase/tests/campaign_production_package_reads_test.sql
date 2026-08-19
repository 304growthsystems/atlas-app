begin;
create extension if not exists pgtap;
select no_plan();

-- Exact catalog and least-privilege contracts.
select has_function('public','get_campaign_production_package',array['uuid','uuid'],'safe package read exists');
select has_function('public','resolve_campaign_production_package_asset_access',array['uuid','uuid','integer','integer','uuid'],'exact asset resolver exists');
select has_function('public','resolve_campaign_production_package_manifest_access',array['uuid','uuid','uuid'],'service-only manifest resolver exists');
select is_definer('public','get_campaign_production_package',array['uuid','uuid'],'safe read is SECURITY DEFINER');
select is_definer('public','resolve_campaign_production_package_asset_access',array['uuid','uuid','integer','integer','uuid'],'asset resolver is SECURITY DEFINER');
select is_definer('public','resolve_campaign_production_package_manifest_access',array['uuid','uuid','uuid'],'manifest resolver is SECURITY DEFINER');
select is((select pg_get_userbyid(proowner) from pg_proc where oid='public.get_campaign_production_package(uuid,uuid)'::regprocedure),'postgres','safe read owner is postgres');
select is((select pg_get_userbyid(proowner) from pg_proc where oid='public.resolve_campaign_production_package_asset_access(uuid,uuid,integer,integer,uuid)'::regprocedure),'postgres','asset resolver owner is postgres');
select is((select proconfig from pg_proc where oid='public.get_campaign_production_package(uuid,uuid)'::regprocedure),array['search_path=""']::text[],'safe read search path is empty');
select is((select proconfig from pg_proc where oid='public.resolve_campaign_production_package_asset_access(uuid,uuid,integer,integer,uuid)'::regprocedure),array['search_path=""']::text[],'asset resolver search path is empty');
select is((select count(*)::integer from pg_proc where pronamespace='public'::regnamespace and proname='get_campaign_production_package'),1,'safe read has one overload');
select is((select count(*)::integer from pg_proc where pronamespace='public'::regnamespace and proname='resolve_campaign_production_package_asset_access'),1,'asset resolver has one overload');
select is(pg_get_function_result('public.get_campaign_production_package(uuid,uuid)'::regprocedure),'TABLE(campaign_id uuid, campaign_status campaign_status, package_present boolean, created_at timestamp with time zone, manifest_version text, package_contents_json jsonb, asset_count integer, total_asset_bytes bigint, package_integrity_verified boolean, submission_present boolean, submitted_at timestamp with time zone, submission_method text, printer_name text, external_reference text, submitted_by_display_name text)','safe handoff read result schema is exact and hash-free');
select is(pg_get_function_result('public.resolve_campaign_production_package_asset_access(uuid,uuid,integer,integer,uuid)'::regprocedure),'TABLE(package_path text, media_type text, byte_size bigint, sha256_checksum text, storage_bucket text, storage_path text, storage_object_id uuid, storage_object_version text)','asset resolver result schema is exact');
select is(pg_get_function_result('public.resolve_campaign_production_package_manifest_access(uuid,uuid,uuid)'::regprocedure),'TABLE(manifest_json jsonb, manifest_sha256_checksum text)','manifest resolver result schema is exact');
select function_privs_are('public','get_campaign_production_package',array['uuid','uuid'],'authenticated',array['EXECUTE'],'authenticated alone can execute safe read');
select function_privs_are('public','get_campaign_production_package',array['uuid','uuid'],'anon',array[]::text[],'anon cannot execute safe read');
select function_privs_are('public','get_campaign_production_package',array['uuid','uuid'],'service_role',array[]::text[],'service role cannot execute safe read');
select ok(not has_function_privilege('public','public.get_campaign_production_package(uuid,uuid)','execute'),'PUBLIC cannot execute safe read');
select function_privs_are('public','resolve_campaign_production_package_asset_access',array['uuid','uuid','integer','integer','uuid'],'service_role',array['EXECUTE'],'service role alone can execute asset resolver');
select function_privs_are('public','resolve_campaign_production_package_asset_access',array['uuid','uuid','integer','integer','uuid'],'authenticated',array[]::text[],'authenticated cannot execute asset resolver');
select function_privs_are('public','resolve_campaign_production_package_asset_access',array['uuid','uuid','integer','integer','uuid'],'anon',array[]::text[],'anon cannot execute asset resolver');
select ok(not has_function_privilege('public','public.resolve_campaign_production_package_asset_access(uuid,uuid,integer,integer,uuid)','execute'),'PUBLIC cannot execute asset resolver');
select function_privs_are('public','resolve_campaign_production_package_manifest_access',array['uuid','uuid','uuid'],'service_role',array['EXECUTE'],'service role alone can execute manifest resolver');
select function_privs_are('public','resolve_campaign_production_package_manifest_access',array['uuid','uuid','uuid'],'authenticated',array[]::text[],'authenticated cannot execute manifest resolver');
select function_privs_are('public','resolve_campaign_production_package_manifest_access',array['uuid','uuid','uuid'],'anon',array[]::text[],'anon cannot execute manifest resolver');
select ok(not has_function_privilege('public','public.resolve_campaign_production_package_manifest_access(uuid,uuid,uuid)','execute'),'PUBLIC cannot execute manifest resolver');
select table_privs_are('public','campaign_production_packages','authenticated',array[]::text[],'authenticated retains no package table privileges');
select table_privs_are('public','campaign_production_package_assets','authenticated',array[]::text[],'authenticated retains no child table privileges');
select table_privs_are('public','campaign_production_packages','service_role',array[]::text[],'service role retains no package table privileges');
select table_privs_are('public','campaign_production_package_assets','service_role',array[]::text[],'service role retains no child table privileges');
select policies_are('public','campaign_production_packages',array[]::text[],'parent has zero RLS policies');
select policies_are('public','campaign_production_package_assets',array[]::text[],'child has zero RLS policies');
select function_privs_are('public','resolve_campaign_production_package_source',array['uuid','uuid','uuid','uuid'],'service_role',array['EXECUTE'],'E2 source resolver grant is unchanged');
select function_privs_are('public','finalize_campaign_production_package',array['uuid','uuid','uuid','uuid','jsonb','text','text','jsonb'],'service_role',array['EXECUTE'],'E2 finalizer grant is unchanged');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory is unchanged');

-- Rolled-back fixtures with one exact released asset/package.
insert into storage.buckets(id,name,public) values('artwork-assets','artwork-assets',false) on conflict(id) do nothing;
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
('e3000000-0000-4000-8000-000000000001','e3-owner@example.com','x','{}',now(),now()),
('e3000000-0000-4000-8000-000000000002','e3-admin@example.com','x','{}',now(),now()),
('e3000000-0000-4000-8000-000000000003','e3-designer@example.com','x','{}',now(),now()),
('e3000000-0000-4000-8000-000000000004','e3-finance@example.com','x','{}',now(),now()),
('e3000000-0000-4000-8000-000000000005','e3-manager@example.com','x','{}',now(),now()),
('e3000000-0000-4000-8000-000000000006','e3-sales@example.com','x','{}',now(),now()),
('e3000000-0000-4000-8000-000000000007','e3-advertiser@example.com','x','{}',now(),now()),
('e3000000-0000-4000-8000-000000000008','e3-inactive@example.com','x','{}',now(),now()),
('e3000000-0000-4000-8000-000000000009','e3-foreign@example.com','x','{}',now(),now());
insert into public.organizations(id,name,status) values
('e3100000-0000-4000-8000-000000000001','E3 Primary','active'),
('e3100000-0000-4000-8000-000000000002','E3 Foreign','active');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
('e3200000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001','owner','active'),
('e3200000-0000-4000-8000-000000000002','e3100000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000002','administrator','active'),
('e3200000-0000-4000-8000-000000000003','e3100000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000003','designer','active'),
('e3200000-0000-4000-8000-000000000004','e3100000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000004','finance','active'),
('e3200000-0000-4000-8000-000000000005','e3100000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000005','sales_manager','active'),
('e3200000-0000-4000-8000-000000000006','e3100000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000006','salesperson','active'),
('e3200000-0000-4000-8000-000000000007','e3100000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000007','advertiser','active'),
('e3200000-0000-4000-8000-000000000008','e3100000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000008','owner','archived'),
('e3200000-0000-4000-8000-000000000009','e3100000-0000-4000-8000-000000000002','e3000000-0000-4000-8000-000000000009','owner','active');
insert into public.profiles(id,normalized_email,active_organization_id,status) values
('e3000000-0000-4000-8000-000000000001','e3-owner@example.com','e3100000-0000-4000-8000-000000000001','active'),
('e3000000-0000-4000-8000-000000000002','e3-admin@example.com','e3100000-0000-4000-8000-000000000001','active'),
('e3000000-0000-4000-8000-000000000003','e3-designer@example.com','e3100000-0000-4000-8000-000000000001','active'),
('e3000000-0000-4000-8000-000000000004','e3-finance@example.com','e3100000-0000-4000-8000-000000000001','active'),
('e3000000-0000-4000-8000-000000000005','e3-manager@example.com','e3100000-0000-4000-8000-000000000001','active'),
('e3000000-0000-4000-8000-000000000006','e3-sales@example.com','e3100000-0000-4000-8000-000000000001','active'),
('e3000000-0000-4000-8000-000000000007','e3-advertiser@example.com','e3100000-0000-4000-8000-000000000001','active'),
('e3000000-0000-4000-8000-000000000008','e3-inactive@example.com','e3100000-0000-4000-8000-000000000001','active'),
('e3000000-0000-4000-8000-000000000009','e3-foreign@example.com','e3100000-0000-4000-8000-000000000002','active');

set local session_replication_role=replica;
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
('e3300000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','E3 Package','North','Postcard','USD','2028-12-31','2028-12-01','2028-12-05','2028-12-10','2028-12-15',5000,10000,5000,1,25000,false,'ready_for_print'),
('e3300000-0000-4000-8000-000000000002','e3100000-0000-4000-8000-000000000001','E3 No Package','North','Postcard','USD','2028-12-31','2028-12-01','2028-12-05','2028-12-10','2028-12-15',5000,10000,5000,1,25000,false,'ready_for_print'),
('e3300000-0000-4000-8000-000000000003','e3100000-0000-4000-8000-000000000002','E3 Foreign','North','Postcard','USD','2028-12-31','2028-12-01','2028-12-05','2028-12-10','2028-12-15',5000,10000,5000,1,25000,false,'ready_for_print');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values('e3400000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','Front','Front','sold',25000,'USD');
insert into public.advertisers(id,organization_id,name,normalized_name,category) values('e3500000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','Advertiser','advertiser-e3','services');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents) values('e3600000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3500000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','e3200000-0000-4000-8000-000000000006','won',25000);
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category,artwork_status) values('e3700000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','e3400000-0000-4000-8000-000000000001','e3500000-0000-4000-8000-000000000001','e3600000-0000-4000-8000-000000000001','e3200000-0000-4000-8000-000000000006','confirmed',25000,'USD','services','print_ready');
insert into public.artwork_packages(id,organization_id,placement_id,requirement_summary,required_asset_count,current_version_id,due_at,requested_by_membership_id) values('e3800000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3700000-0000-4000-8000-000000000001','Artwork',1,'e3900000-0000-4000-8000-000000000001',now()+interval '1 day','e3200000-0000-4000-8000-000000000001');
insert into public.artwork_versions(id,organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values('e3900000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3800000-0000-4000-8000-000000000001',1,'designer_created','e3200000-0000-4000-8000-000000000003');
insert into public.artwork_review_decisions(id,organization_id,placement_id,artwork_package_id,artwork_version_id,reviewing_membership_id,decision) values('e3a00000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3700000-0000-4000-8000-000000000001','e3800000-0000-4000-8000-000000000001','e3900000-0000-4000-8000-000000000001','e3200000-0000-4000-8000-000000000003','approve');
insert into public.artwork_print_ready_releases(id,organization_id,placement_id,artwork_package_id,artwork_version_id,approval_review_decision_id,releasing_membership_id) values('e3b00000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3700000-0000-4000-8000-000000000001','e3800000-0000-4000-8000-000000000001','e3900000-0000-4000-8000-000000000001','e3a00000-0000-4000-8000-000000000001','e3200000-0000-4000-8000-000000000003');
insert into public.artwork_assets(id,organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size,metadata) values('e3c00000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3900000-0000-4000-8000-000000000001','front','artwork-assets','e3/exact-object','source.pdf','application/pdf',111,'{}');
insert into storage.objects(id,bucket_id,name,metadata,version) values('e3d00000-0000-4000-8000-000000000001','artwork-assets','e3/exact-object','{"size":"111","mimetype":"application/pdf"}','exact-v1');
insert into public.campaign_production_releases(id,organization_id,campaign_id,operation_id,source_status,target_status,released_at,releasing_membership_id) values
('e3e00000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','e3e00000-0000-4000-8000-000000000011','proofing','ready_for_print','2028-12-10 15:30:00+00','e3200000-0000-4000-8000-000000000001'),
('e3e00000-0000-4000-8000-000000000002','e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000002','e3e00000-0000-4000-8000-000000000012','proofing','ready_for_print','2028-12-10 15:30:00+00','e3200000-0000-4000-8000-000000000001');
insert into public.campaign_production_packages(id,organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,created_at,creating_membership_id) values('e3f00000-0000-4000-8000-000000000001','e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','e3e00000-0000-4000-8000-000000000001','e3f00000-0000-4000-8000-000000000011',1,'atlas.production-manifest.v1',jsonb_build_object('schema','atlas.production-manifest.v1','campaign',jsonb_build_object('name','E3 Package','territory','North','product_type','Postcard','publication_date','2028-12-31','print_deadline','2028-12-15','mailing_quantity',5000,'slot_count',1),'production',jsonb_build_object('finished_width','9','finished_height','12.25','dimension_unit','in','bleed','0.125','safe_margin','0.25','printed_sides',2,'color_mode','CMYK','minimum_resolution_dpi',300,'stock_substrate','Gloss','finish_coating','Aqueous','output_profile',null,'preferred_print_method',null,'proof_type',null,'quantity_tolerance_percent',null,'notes',null),'release',jsonb_build_object('released_at','2028-12-10T15:30:00.000000Z'),'slots',jsonb_build_array(jsonb_build_object('sequence',1,'label','Front','section','Front','advertiser_name','Advertiser','artwork',jsonb_build_array(jsonb_build_object('sequence',1,'role','front','path','artwork/slot-001-front/01-front.pdf','media_type','application/pdf','bytes',111,'sha256',repeat('a',64)))))),repeat('b',64),repeat('c',64),1,111,'2028-12-10 16:00:00+00','e3200000-0000-4000-8000-000000000001');
insert into public.campaign_production_package_assets(id,organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e3f00000-0000-4000-8000-000000000002','e3100000-0000-4000-8000-000000000001','e3f00000-0000-4000-8000-000000000001','e3c00000-0000-4000-8000-000000000001','e3d00000-0000-4000-8000-000000000001','exact-v1',1,1,'artwork/slot-001-front/01-front.pdf',repeat('a',64));
set local session_replication_role=origin;

-- Safe read authorization, projection, package absence, and status behavior.
set local role authenticated;
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'Owner can read');
select is((select package_present from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),true,'package is present');
select is((select package_integrity_verified from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),true,'browser projection reports current package integrity');
select is((select total_asset_bytes from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),111::bigint,'safe read returns exact bigint bytes');
select is((select package_present from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000002')),false,'released eligible Campaign without package returns false');
select is((select created_at from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000002')),null::timestamptz,'no-package values are null');
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000003')$$,'P0002','CAMPAIGN_NOT_FOUND','foreign Campaign is safe not found');
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000002';
select lives_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'Administrator can read');
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000003';
select lives_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'Designer can read');
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000004';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Finance denied');
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000005';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Sales Manager denied');
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000006';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Salesperson denied');
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Advertiser denied');
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000008';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID','inactive membership denied');
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000009';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID','wrong selected organization denied');
reset role;
update public.profiles set status='archived' where id='e3000000-0000-4000-8000-000000000001';
set local role authenticated; set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID','inactive profile denied');
reset role; update public.profiles set status='active' where id='e3000000-0000-4000-8000-000000000001';
update public.organizations set status='archived' where id='e3100000-0000-4000-8000-000000000001';
set local role authenticated; set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID','inactive organization denied');
reset role; update public.organizations set status='active' where id='e3100000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000001';
select is((select min(key) from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001') r cross join lateral jsonb_object_keys(to_jsonb(r)) key),'asset_count','safe projection begins with accepted schema only');
select is((select count(*)::integer from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001') r cross join lateral jsonb_object_keys(to_jsonb(r)) key where key ~ '(^id$|organization|membership|storage|source|operation|release_id|financial|sha256|fingerprint)'),0,'safe projection excludes internal evidence, hashes, and financial fields');
set local "request.jwt.claim.sub"='';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'28000','AUTH_REQUIRED','unauthenticated safe read denied');
reset role;

set local session_replication_role=replica;
insert into public.campaign_printer_submissions(id,organization_id,campaign_id,campaign_production_release_id,campaign_production_package_id,operation_id,source_status,target_status,submitted_at,submitting_membership_id,submission_method,printer_name,external_reference,request_fingerprint_sha256_checksum) values('e3f00000-0000-4000-8000-000000000003','e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','e3e00000-0000-4000-8000-000000000001','e3f00000-0000-4000-8000-000000000001','e3f00000-0000-4000-8000-000000000013','ready_for_print','sent_to_printer','2028-12-10 17:00:00+00','e3200000-0000-4000-8000-000000000001','printer_portal','E3 Printer','E3-42',repeat('d',64));
update public.campaigns set status='sent_to_printer' where id='e3300000-0000-4000-8000-000000000001';
set local session_replication_role=origin;
set local role authenticated; set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'sent_to_printer remains downloadable');
select is((select submission_present from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),true,'safe read reports immutable printer submission evidence');
select is((select submission_method from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),'printer_portal','safe read reports the submission method');
select is((select printer_name from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),'E3 Printer','safe read reports the printer label');
select is((select external_reference from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),'E3-42','safe read reports the external reference');
select is((select submitted_at from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),'2028-12-10 17:00:00+00'::timestamptz,'safe read reports the immutable submission time');
select is((select submitted_by_display_name from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),'Team member','safe read uses a safe submitter fallback');
select ok((select package_contents_json::text not like '%sha256%' from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),'nested package contents omit digest field names');
select ok((select package_contents_json::text !~ '[0-9a-f]{64}' from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')),'nested package contents omit digest values');
reset role;
set local session_replication_role=replica; update public.campaigns set status='mailed_or_published' where id='e3300000-0000-4000-8000-000000000001'; set local session_replication_role=origin;
set local role authenticated; set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'mailed_or_published remains downloadable');
reset role;
set local session_replication_role=replica; update public.campaigns set status='completed' where id='e3300000-0000-4000-8000-000000000001'; set local session_replication_role=origin;
set local role authenticated; set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'completed remains downloadable');
reset role;
set local session_replication_role=replica; update public.campaigns set status='canceled' where id='e3300000-0000-4000-8000-000000000001'; set local session_replication_role=origin;
set local role authenticated; set local "request.jwt.claim.sub"='e3000000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_campaign_production_package('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001')$$,'55000','CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE','canceled package is unavailable');
reset role;
select is((select count(*)::integer from public.campaign_production_packages where campaign_id='e3300000-0000-4000-8000-000000000001'),1,'cancellation preserves package evidence');
set local session_replication_role=replica; update public.campaigns set status='ready_for_print' where id='e3300000-0000-4000-8000-000000000001'; set local session_replication_role=origin;

-- Exact service resolver authorization and evidence checks.
set local role service_role;
select is((select manifest_sha256_checksum from public.resolve_campaign_production_package_manifest_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001')),repeat('b',64),'manifest resolver returns the exact digest only to the service boundary');
select is((select manifest_json->>'schema' from public.resolve_campaign_production_package_manifest_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001')),'atlas.production-manifest.v1','manifest resolver returns the exact immutable manifest');
select throws_ok($$select * from public.resolve_campaign_production_package_manifest_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000004')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Finance manifest resolution is denied');
select throws_ok($$select * from public.resolve_campaign_production_package_manifest_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000003','e3000000-0000-4000-8000-000000000001')$$,'P0002','CAMPAIGN_NOT_FOUND','foreign Campaign manifest resolution is safe not found');
select lives_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000001')$$,'Owner asset resolution succeeds');
select lives_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000002')$$,'Administrator asset resolution succeeds');
select lives_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000003')$$,'Designer asset resolution succeeds');
select is((select package_path from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000001')),'artwork/slot-001-front/01-front.pdf','resolver returns exact logical package path');
select is((select storage_path from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000001')),'e3/exact-object','resolver returns exact internal Storage path');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',0,1,'e3000000-0000-4000-8000-000000000001')$$,'22023','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID','bad slot rejected');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,51,'e3000000-0000-4000-8000-000000000001')$$,'22023','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID','bad asset sequence rejected');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,2,'e3000000-0000-4000-8000-000000000001')$$,'P0002','CAMPAIGN_PRODUCTION_PACKAGE_ASSET_NOT_FOUND','missing asset is safe not found');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000004')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Finance resolver denied');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000005')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Sales Manager resolver denied');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000006')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Salesperson resolver denied');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000007')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED','Advertiser resolver denied');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000008')$$,'42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID','inactive resolver actor denied');
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000003',1,1,'e3000000-0000-4000-8000-000000000001')$$,'P0002','CAMPAIGN_NOT_FOUND','foreign Campaign resolver is safe not found');
reset role;

set local session_replication_role=replica; update public.campaigns set status='canceled' where id='e3300000-0000-4000-8000-000000000001'; set local session_replication_role=origin;
set local role service_role;
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000001')$$,'55000','CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE','canceled Campaign asset resolver denied');
reset role;
set local session_replication_role=replica; update public.campaigns set status='ready_for_print' where id='e3300000-0000-4000-8000-000000000001'; set local session_replication_role=origin;

set local session_replication_role=replica; update storage.objects set id='e3d00000-0000-4000-8000-000000000002' where name='e3/exact-object'; set local session_replication_role=origin;
set local role service_role;
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000001')$$,'55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH','Storage object ID mismatch rejected');
reset role;
set local session_replication_role=replica; update storage.objects set id='e3d00000-0000-4000-8000-000000000001',version='wrong' where name='e3/exact-object'; set local session_replication_role=origin;
set local role service_role;
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000001')$$,'55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH','Storage version mismatch rejected');
reset role;
set local session_replication_role=replica; update storage.objects set version='exact-v1',metadata='{"size":"111","mimetype":"image/png"}' where name='e3/exact-object'; set local session_replication_role=origin;
set local role service_role;
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000001')$$,'55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH','Storage MIME mismatch rejected');
reset role;
set local session_replication_role=replica; update storage.objects set metadata='{"size":"112","mimetype":"application/pdf"}' where name='e3/exact-object'; set local session_replication_role=origin;
set local role service_role;
select throws_ok($$select * from public.resolve_campaign_production_package_asset_access('e3100000-0000-4000-8000-000000000001','e3300000-0000-4000-8000-000000000001',1,1,'e3000000-0000-4000-8000-000000000001')$$,'55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH','Storage byte-size mismatch rejected');
reset role;

select is((select count(*)::integer from public.campaign_production_packages),1,'all reads preserve package rows');
select is((select count(*)::integer from public.campaign_production_package_assets),1,'all reads preserve child evidence');
select is((select count(*)::integer from public.audit_events where event_type like 'campaign.production_package%'),0,'downloads create no audit evidence');

select * from finish();
rollback;

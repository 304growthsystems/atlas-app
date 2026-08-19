begin;
create extension if not exists pgtap;
select no_plan();

-- Exact immutable evidence catalog.
select has_table('public', 'campaign_printer_submissions', 'printer submission evidence table exists');
select columns_are(
  'public', 'campaign_printer_submissions',
  array[
    'id', 'organization_id', 'campaign_id',
    'campaign_production_release_id', 'campaign_production_package_id',
    'operation_id', 'source_status', 'target_status', 'submitted_at',
    'submitting_membership_id', 'submission_method', 'printer_name',
    'external_reference', 'request_fingerprint_sha256_checksum'
  ],
  'submission columns and order are exact'
);
select is(
  (
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'name', attribute.attname,
      'type', pg_catalog.format_type(attribute.atttypid, attribute.atttypmod),
      'not_null', attribute.attnotnull,
      'default', coalesce(pg_catalog.pg_get_expr(definition.adbin, definition.adrelid), '')
    ) order by attribute.attnum)
    from pg_catalog.pg_attribute as attribute
    left join pg_catalog.pg_attrdef as definition
      on definition.adrelid = attribute.attrelid
      and definition.adnum = attribute.attnum
    where attribute.attrelid = 'public.campaign_printer_submissions'::regclass
      and attribute.attnum > 0 and not attribute.attisdropped
  ),
  '[
    {"name":"id","type":"uuid","not_null":true,"default":"gen_random_uuid()"},
    {"name":"organization_id","type":"uuid","not_null":true,"default":""},
    {"name":"campaign_id","type":"uuid","not_null":true,"default":""},
    {"name":"campaign_production_release_id","type":"uuid","not_null":true,"default":""},
    {"name":"campaign_production_package_id","type":"uuid","not_null":true,"default":""},
    {"name":"operation_id","type":"uuid","not_null":true,"default":""},
    {"name":"source_status","type":"campaign_status","not_null":true,"default":""},
    {"name":"target_status","type":"campaign_status","not_null":true,"default":""},
    {"name":"submitted_at","type":"timestamp with time zone","not_null":true,"default":"transaction_timestamp()"},
    {"name":"submitting_membership_id","type":"uuid","not_null":true,"default":""},
    {"name":"submission_method","type":"text","not_null":true,"default":""},
    {"name":"printer_name","type":"text","not_null":true,"default":""},
    {"name":"external_reference","type":"text","not_null":false,"default":""},
    {"name":"request_fingerprint_sha256_checksum","type":"text","not_null":true,"default":""}
  ]'::jsonb,
  'submission types nullability and defaults are exact'
);
select is(
  (select array_agg(conname::text order by conname) from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_printer_submissions'::regclass and contype = 'p'),
  array['campaign_printer_submissions_pkey']::text[],
  'submission primary key is exact'
);
select is(
  (select array_agg(conname::text order by conname) from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_printer_submissions'::regclass and contype = 'u'),
  array[
    'campaign_printer_submissions_operation_key',
    'campaign_printer_submissions_organization_id_key',
    'campaign_printer_submissions_package_key',
    'campaign_printer_submissions_release_key'
  ]::text[],
  'submission uniqueness inventory is exact'
);
select is(
  (select array_agg(conname::text order by conname) from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_printer_submissions'::regclass and contype = 'c'),
  array[
    'campaign_printer_submissions_external_reference_check',
    'campaign_printer_submissions_method_check',
    'campaign_printer_submissions_printer_name_check',
    'campaign_printer_submissions_request_fingerprint_check',
    'campaign_printer_submissions_source_status_check',
    'campaign_printer_submissions_target_status_check'
  ]::text[],
  'submission check inventory is exact'
);
select is(
  (select array_agg(conname::text order by conname) from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_printer_submissions'::regclass and contype = 'f'),
  array[
    'campaign_printer_submissions_campaign_fk',
    'campaign_printer_submissions_membership_fk',
    'campaign_printer_submissions_organization_fk',
    'campaign_printer_submissions_package_fk',
    'campaign_printer_submissions_package_release_fk',
    'campaign_printer_submissions_release_campaign_fk',
    'campaign_printer_submissions_release_id_fk'
  ]::text[],
  'submission FK inventory is exact'
);
select fk_ok('public', 'campaign_printer_submissions', array['organization_id', 'campaign_id'],
  'public', 'campaigns', array['organization_id', 'id'], 'Campaign linkage is tenant-safe');
select is(
  (select pg_catalog.pg_get_constraintdef(oid) from pg_catalog.pg_constraint
   where conname = 'campaign_printer_submissions_release_campaign_fk'
     and conrelid = 'public.campaign_printer_submissions'::regclass),
  'FOREIGN KEY (organization_id, campaign_id) REFERENCES campaign_production_releases(organization_id, campaign_id)',
  'release Campaign linkage is tenant-safe'
);
select fk_ok('public', 'campaign_printer_submissions', array['organization_id', 'campaign_production_package_id'],
  'public', 'campaign_production_packages', array['organization_id', 'id'], 'package identity linkage is tenant-safe');
select fk_ok('public', 'campaign_printer_submissions', array['organization_id', 'campaign_production_release_id'],
  'public', 'campaign_production_packages', array['organization_id', 'campaign_production_release_id'], 'package release linkage is tenant-safe');
select fk_ok('public', 'campaign_printer_submissions', array['organization_id', 'submitting_membership_id'],
  'public', 'organization_memberships', array['organization_id', 'id'], 'submitting membership linkage is tenant-safe');
select ok((select relrowsecurity from pg_catalog.pg_class where oid = 'public.campaign_printer_submissions'::regclass), 'submission RLS is enabled');
select policies_are('public', 'campaign_printer_submissions', array[]::text[], 'submission table has zero policies');
select ok(not pg_catalog.has_table_privilege('public', 'public.campaign_printer_submissions', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'), 'PUBLIC has zero submission privileges');
select table_privs_are('public', 'campaign_printer_submissions', 'anon', array[]::text[], 'anon has zero submission privileges');
select table_privs_are('public', 'campaign_printer_submissions', 'authenticated', array[]::text[], 'authenticated has zero submission privileges');
select table_privs_are('public', 'campaign_printer_submissions', 'service_role', array[]::text[], 'service role has zero submission privileges');

-- Trigger and internal helper security.
select trigger_is('public', 'campaign_printer_submissions', 'campaign_printer_submissions_reject_mutation', 'public', 'reject_campaign_printer_submission_mutation', 'immutability trigger is installed');
select trigger_is('public', 'campaign_printer_submissions', 'campaign_printer_submissions_require_lineage', 'public', 'require_campaign_printer_submission_lineage', 'lineage trigger is installed');
select trigger_is('public', 'campaigns', 'campaigns_require_printer_submission', 'public', 'require_campaign_printer_submission_evidence', 'Campaign submission-evidence trigger is installed');
select trigger_is('public', 'campaigns', 'campaigns_require_production_release', 'public', 'require_campaign_production_release_evidence', 'Phase D release-evidence trigger remains installed');
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace = 'public'::regnamespace and proname = 'reject_campaign_printer_submission_mutation'), 1, 'immutability helper has one overload');
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace = 'public'::regnamespace and proname = 'require_campaign_printer_submission_lineage'), 1, 'lineage helper has one overload');
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace = 'public'::regnamespace and proname = 'require_campaign_printer_submission_evidence'), 1, 'evidence helper has one overload');
select ok(not (select prosecdef from pg_catalog.pg_proc where oid = 'public.reject_campaign_printer_submission_mutation()'::regprocedure), 'immutability helper is SECURITY INVOKER');
select is_definer('public', 'require_campaign_printer_submission_lineage', array[]::text[], 'lineage helper is SECURITY DEFINER');
select is_definer('public', 'require_campaign_printer_submission_evidence', array[]::text[], 'evidence helper is SECURITY DEFINER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid = 'public.reject_campaign_printer_submission_mutation()'::regprocedure), 'postgres', 'immutability helper owner is postgres');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid = 'public.require_campaign_printer_submission_lineage()'::regprocedure), 'postgres', 'lineage helper owner is postgres');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid = 'public.require_campaign_printer_submission_evidence()'::regprocedure), 'postgres', 'evidence helper owner is postgres');
select is((select proconfig from pg_catalog.pg_proc where oid = 'public.reject_campaign_printer_submission_mutation()'::regprocedure), array['search_path=""']::text[], 'immutability helper has empty search path');
select is((select proconfig from pg_catalog.pg_proc where oid = 'public.require_campaign_printer_submission_lineage()'::regprocedure), array['search_path=""']::text[], 'lineage helper has empty search path');
select is((select proconfig from pg_catalog.pg_proc where oid = 'public.require_campaign_printer_submission_evidence()'::regprocedure), array['search_path=""']::text[], 'evidence helper has empty search path');
select function_privs_are('public', 'reject_campaign_printer_submission_mutation', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute immutability helper');
select function_privs_are('public', 'require_campaign_printer_submission_lineage', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute lineage helper');
select function_privs_are('public', 'require_campaign_printer_submission_evidence', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute evidence helper');
select function_privs_are('public', 'canonicalize_campaign_printer_submission_request', array['text','text','text'], 'authenticated', array[]::text[], 'authenticated cannot execute canonical fingerprint helper');

-- Dedicated and generic RPC contracts.
select has_function('public', 'submit_campaign_to_printer', array['uuid','uuid','uuid','text','text','text'], 'dedicated printer submission RPC exists');
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace = 'public'::regnamespace and proname = 'submit_campaign_to_printer'), 1, 'dedicated RPC has one overload');
select is(pg_catalog.pg_get_function_identity_arguments('public.submit_campaign_to_printer(uuid,uuid,uuid,text,text,text)'::regprocedure), 'p_org_id uuid, p_campaign_id uuid, p_operation_id uuid, p_submission_method text, p_printer_name text, p_external_reference text', 'dedicated RPC arguments are exact');
select is(pg_catalog.pg_get_function_result('public.submit_campaign_to_printer(uuid,uuid,uuid,text,text,text)'::regprocedure), 'TABLE(campaign_id uuid, previous_status campaign_status, current_status campaign_status, submitted_at timestamp with time zone, submission_method text, printer_name text, external_reference text, replayed boolean)', 'dedicated RPC result is exact');
select is_definer('public', 'submit_campaign_to_printer', array['uuid','uuid','uuid','text','text','text'], 'dedicated RPC is SECURITY DEFINER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid = 'public.submit_campaign_to_printer(uuid,uuid,uuid,text,text,text)'::regprocedure), 'postgres', 'dedicated RPC owner is postgres');
select is((select proconfig from pg_catalog.pg_proc where oid = 'public.submit_campaign_to_printer(uuid,uuid,uuid,text,text,text)'::regprocedure), array['search_path=""']::text[], 'dedicated RPC has empty search path');
select function_privs_are('public', 'submit_campaign_to_printer', array['uuid','uuid','uuid','text','text','text'], 'authenticated', array['EXECUTE'], 'authenticated may execute dedicated RPC');
select function_privs_are('public', 'submit_campaign_to_printer', array['uuid','uuid','uuid','text','text','text'], 'anon', array[]::text[], 'anon cannot execute dedicated RPC');
select function_privs_are('public', 'submit_campaign_to_printer', array['uuid','uuid','uuid','text','text','text'], 'service_role', array[]::text[], 'service role cannot execute dedicated RPC');
select ok(not pg_catalog.has_function_privilege('public', 'public.submit_campaign_to_printer(uuid,uuid,uuid,text,text,text)', 'EXECUTE'), 'PUBLIC cannot execute dedicated RPC');
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace = 'public'::regnamespace and proname = 'transition_campaign_status'), 1, 'generic RPC still has one overload');
select is_definer('public', 'transition_campaign_status', array['uuid','uuid','campaign_status'], 'generic RPC remains SECURITY DEFINER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid = 'public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure), 'postgres', 'generic RPC owner remains postgres');
select is((select proconfig from pg_catalog.pg_proc where oid = 'public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure), array['search_path=""']::text[], 'generic RPC keeps empty search path');
select function_privs_are('public', 'transition_campaign_status', array['uuid','uuid','campaign_status'], 'authenticated', array['EXECUTE'], 'generic RPC remains authenticated-only');
select ok(position('CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED' in pg_catalog.pg_get_functiondef('public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure)) > 0, 'generic RPC preserves Phase D protected edge');
select ok(position('CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED' in pg_catalog.pg_get_functiondef('public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure)) > 0, 'generic RPC protects printer submission edge');

-- Earlier Phase E grants and Storage inventory remain exact.
select function_privs_are('public', 'resolve_campaign_production_package_source', array['uuid','uuid','uuid','uuid'], 'service_role', array['EXECUTE'], 'E2 source resolver grant is unchanged');
select function_privs_are('public', 'finalize_campaign_production_package', array['uuid','uuid','uuid','uuid','jsonb','text','text','jsonb'], 'service_role', array['EXECUTE'], 'E2 finalizer grant is unchanged');
select function_privs_are('public', 'get_campaign_production_package', array['uuid','uuid'], 'authenticated', array['EXECUTE'], 'E3 package read grant is unchanged');
select function_privs_are('public', 'resolve_campaign_production_package_asset_access', array['uuid','uuid','integer','integer','uuid'], 'service_role', array['EXECUTE'], 'E3 asset resolver grant is unchanged');
select policies_are('storage', 'objects', array['artwork_asset_intakes_exact_insert'], 'Storage policy inventory is unchanged');

-- Rolled-back identity, tenant, release, and package fixtures.
insert into public.organizations(id, name, status) values
  ('e4000000-0000-0000-0000-000000000001', 'E4 Primary', 'active'),
  ('e4000000-0000-0000-0000-000000000002', 'E4 Foreign', 'active'),
  ('e4000000-0000-0000-0000-000000000003', 'E4 Inactive', 'archived');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('e4100000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'e4-user-' || n || '@example.com', 'x', '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
from generate_series(1, 15) as n;

insert into public.organization_memberships(id, organization_id, user_id, role, status) values
  ('e4200000-0000-0000-0000-000000000001','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000001','owner','active'),
  ('e4200000-0000-0000-0000-000000000002','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000002','administrator','active'),
  ('e4200000-0000-0000-0000-000000000003','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000003','designer','active'),
  ('e4200000-0000-0000-0000-000000000004','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000004','finance','active'),
  ('e4200000-0000-0000-0000-000000000005','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000005','sales_manager','active'),
  ('e4200000-0000-0000-0000-000000000006','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000006','salesperson','active'),
  ('e4200000-0000-0000-0000-000000000007','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000007','salesperson','active'),
  ('e4200000-0000-0000-0000-000000000008','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000008','advertiser','active'),
  ('e4200000-0000-0000-0000-000000000009','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000009','owner','archived'),
  ('e4200000-0000-0000-0000-000000000010','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000010','owner','active'),
  ('e4200000-0000-0000-0000-000000000011','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000011','owner','active'),
  ('e4200000-0000-0000-0000-000000000012','e4000000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000012','owner','active'),
  ('e4200000-0000-0000-0000-000000000013','e4000000-0000-0000-0000-000000000002','e4100000-0000-0000-0000-000000000013','owner','active'),
  ('e4200000-0000-0000-0000-000000000014','e4000000-0000-0000-0000-000000000003','e4100000-0000-0000-0000-000000000014','owner','active'),
  ('e4200000-0000-0000-0000-000000000015','e4000000-0000-0000-0000-000000000002','e4100000-0000-0000-0000-000000000001','owner','active');

insert into public.profiles(id, normalized_email, active_organization_id, status)
select ('e4100000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'e4-user-' || n || '@example.com',
  case when n = 11 then 'e4000000-0000-0000-0000-000000000002'::uuid
    when n = 13 then 'e4000000-0000-0000-0000-000000000002'::uuid
    when n = 14 then 'e4000000-0000-0000-0000-000000000003'::uuid
    else 'e4000000-0000-0000-0000-000000000001'::uuid end,
  case when n = 10 then 'archived'::public.record_status else 'active'::public.record_status end
from generate_series(1, 14) as n;

create temporary table e4_cases(
  label text primary key,
  organization_id uuid not null,
  campaign_id uuid not null,
  release_id uuid not null,
  package_id uuid,
  source_asset_id uuid not null,
  storage_object_id uuid not null,
  storage_object_version text not null,
  status public.campaign_status not null
) on commit drop;
grant select on pg_temp.e4_cases to authenticated;

create function pg_temp.e4_make_case(
  p_label text,
  p_status public.campaign_status default 'ready_for_print',
  p_with_package boolean default true,
  p_org_id uuid default 'e4000000-0000-0000-0000-000000000001',
  p_membership_id uuid default 'e4200000-0000-0000-0000-000000000001'
)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_campaign_id uuid := pg_catalog.gen_random_uuid();
  v_release_id uuid := pg_catalog.gen_random_uuid();
  v_package_id uuid := case when p_with_package then pg_catalog.gen_random_uuid() else null end;
  v_slot_id uuid := pg_catalog.gen_random_uuid();
  v_advertiser_id uuid := pg_catalog.gen_random_uuid();
  v_opportunity_id uuid := pg_catalog.gen_random_uuid();
  v_placement_id uuid := pg_catalog.gen_random_uuid();
  v_artwork_package_id uuid := pg_catalog.gen_random_uuid();
  v_artwork_version_id uuid := pg_catalog.gen_random_uuid();
  v_review_id uuid := pg_catalog.gen_random_uuid();
  v_asset_id uuid := pg_catalog.gen_random_uuid();
  v_storage_object_id uuid := pg_catalog.gen_random_uuid();
  v_storage_object_version text := 'version-' || pg_catalog.gen_random_uuid()::text;
  v_package_path text := 'artwork/slot-001/01-front.pdf';
begin
  insert into public.campaigns(
    id,organization_id,name,territory,product_type,currency,
    publication_date,sales_deadline,artwork_deadline,proof_deadline,
    print_deadline,mailing_quantity,estimated_printing_cost_cents,
    estimated_postage_cost_cents,configured_slot_count,
    standard_slot_price_cents,category_exclusivity_enabled,status
  ) values (
    v_campaign_id,p_org_id,'E4 ' || p_label,'E4 Territory','Postcard','USD',
    date '2028-12-31',date '2028-12-01',date '2028-12-05',date '2028-12-10',
    date '2028-12-15',1000,10000,5000,1,25000,false,p_status
  );
  insert into public.advertisers(id,organization_id,name,normalized_name,category)
  values(v_advertiser_id,p_org_id,'E4 Advertiser '||p_label,
    pg_catalog.lower(v_advertiser_id::text),'services');
  insert into public.campaign_slots(
    id,organization_id,campaign_id,identifier,side_or_section,status,
    standard_price_cents,currency
  ) values(v_slot_id,p_org_id,v_campaign_id,'Slot-1','Front','sold',25000,'USD');
  insert into public.opportunities(
    id,organization_id,advertiser_id,campaign_id,assigned_membership_id,
    stage,estimated_value_cents
  ) values(v_opportunity_id,p_org_id,v_advertiser_id,v_campaign_id,
    p_membership_id,'won',25000);
  insert into public.placements(
    id,organization_id,campaign_id,campaign_slot_id,advertiser_id,
    opportunity_id,assigned_membership_id,status,sale_price_cents,currency,
    category,artwork_status
  ) values(v_placement_id,p_org_id,v_campaign_id,v_slot_id,v_advertiser_id,
    v_opportunity_id,p_membership_id,'confirmed',25000,'USD','services','print_ready');
  insert into public.artwork_packages(
    id,organization_id,placement_id,requirement_summary,required_asset_count,
    due_at,requested_by_membership_id
  ) values(v_artwork_package_id,p_org_id,v_placement_id,'Production artwork',1,
    now()+interval '1 day',p_membership_id);
  insert into public.artwork_versions(
    id,organization_id,artwork_package_id,version_number,submission_source,
    submitted_by_membership_id
  ) values(v_artwork_version_id,p_org_id,v_artwork_package_id,1,
    'designer_created',p_membership_id);
  update public.artwork_packages set current_version_id=v_artwork_version_id
  where id=v_artwork_package_id;
  insert into public.artwork_review_decisions(
    id,organization_id,placement_id,artwork_package_id,artwork_version_id,
    reviewing_membership_id,decision
  ) values(v_review_id,p_org_id,v_placement_id,v_artwork_package_id,
    v_artwork_version_id,p_membership_id,'approve');
  insert into public.artwork_assets(
    id,organization_id,artwork_version_id,asset_role,storage_bucket,
    storage_object_path,original_filename,mime_type,byte_size,metadata
  ) values(v_asset_id,p_org_id,v_artwork_version_id,'front','artwork-assets',
    'e4/'||v_asset_id::text,'source.pdf','application/pdf',1,'{}');
  insert into storage.objects(id,bucket_id,name,metadata,version)
  values(v_storage_object_id,'artwork-assets','e4/'||v_asset_id::text,
    '{"size":"1","mimetype":"application/pdf"}',v_storage_object_version);
  insert into public.artwork_print_ready_releases(
    organization_id,placement_id,artwork_package_id,artwork_version_id,
    approval_review_decision_id,releasing_membership_id
  ) values(p_org_id,v_placement_id,v_artwork_package_id,v_artwork_version_id,
    v_review_id,p_membership_id);
  insert into public.campaign_production_releases(
    id,organization_id,campaign_id,operation_id,source_status,target_status,
    releasing_membership_id
  ) values (
    v_release_id,p_org_id,v_campaign_id,pg_catalog.gen_random_uuid(),
    'proofing','ready_for_print',p_membership_id
  );
  if p_with_package then
    insert into public.campaign_production_packages(
      id,organization_id,campaign_id,campaign_production_release_id,
      operation_id,package_version,manifest_version,manifest_json,
      manifest_sha256_checksum,package_fingerprint_sha256_checksum,
      asset_count,total_asset_bytes,creating_membership_id
    ) values (
      v_package_id,p_org_id,v_campaign_id,v_release_id,pg_catalog.gen_random_uuid(),
      1,'atlas.production-manifest.v1',pg_catalog.jsonb_build_object(
        'slots',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
          'artwork',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
            'sequence',1,'path',v_package_path,'sha256',repeat('a',64),
            'media_type','application/pdf','bytes',1
          ))
        ))
      ),repeat('a',64),repeat('b',64),
      1,1,p_membership_id
    );
    insert into public.campaign_production_package_assets(
      organization_id,campaign_production_package_id,source_artwork_asset_id,
      storage_object_id,storage_object_version,slot_sequence,asset_sequence,
      package_path,sha256_checksum
    ) values(p_org_id,v_package_id,v_asset_id,v_storage_object_id,
      v_storage_object_version,1,1,v_package_path,repeat('a',64));
  end if;
  insert into pg_temp.e4_cases values (
    p_label,p_org_id,v_campaign_id,v_release_id,v_package_id,v_asset_id,
    v_storage_object_id,v_storage_object_version,p_status
  );
  return v_campaign_id;
end
$$;

select pg_temp.e4_make_case(label) from (values
  ('authorization'),('input'),('owner_email'),('admin_portal'),
  ('designer_sft'),('owner_other'),('replay_progress'),('cancel_owner'),
  ('cancel_admin'),('generic_guard'),('lineage_a'),('lineage_b'),
  ('empty_reference'),('stale_storage')
) as fixture(label);
select pg_temp.e4_make_case('retry_missing', 'ready_for_print', false);
select pg_temp.e4_make_case('inactive_org', 'ready_for_print', true,
  'e4000000-0000-0000-0000-000000000003',
  'e4200000-0000-0000-0000-000000000014');
select pg_temp.e4_make_case('foreign', 'ready_for_print', true,
  'e4000000-0000-0000-0000-000000000002',
  'e4200000-0000-0000-0000-000000000013');
select pg_temp.e4_make_case('source_' || status::text, status)
from unnest(array[
  'draft','selling','artwork_collection','proofing','sent_to_printer',
  'mailed_or_published','completed','canceled'
]::public.campaign_status[]) as status;

create function pg_temp.e4_denial(
  p_user_id uuid,
  p_org_id uuid,
  p_label text,
  p_expected text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_campaign_id uuid;
  v_before_submission bigint;
  v_before_audit bigint;
begin
  select campaign_id into v_campaign_id from pg_temp.e4_cases where label = p_label;
  select count(*) into v_before_submission from public.campaign_printer_submissions;
  select count(*) into v_before_audit from public.audit_events where event_type = 'campaign.printer_submitted';
  perform pg_catalog.set_config('request.jwt.claim.sub', coalesce(p_user_id::text, ''), true);
  begin
    perform public.submit_campaign_to_printer(
      p_org_id,v_campaign_id,pg_catalog.gen_random_uuid(),
      'email','Denied Printer',null
    );
    return false;
  exception when others then
    return sqlerrm = p_expected
      and (select status = 'ready_for_print' from public.campaigns where id = v_campaign_id)
      and (select count(*) from public.campaign_printer_submissions) = v_before_submission
      and (select count(*) from public.audit_events where event_type = 'campaign.printer_submitted') = v_before_audit;
  end;
end
$$;

-- Business authorization denials leave no evidence, state, or audit residue.
select ok(pg_temp.e4_denial(user_id, org_id, label, expected), description)
from (values
  ('e4100000-0000-0000-0000-000000000004'::uuid,'e4000000-0000-0000-0000-000000000001'::uuid,'authorization','CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED','Finance is denied'),
  ('e4100000-0000-0000-0000-000000000005','e4000000-0000-0000-0000-000000000001','authorization','CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED','Sales Manager is denied'),
  ('e4100000-0000-0000-0000-000000000006','e4000000-0000-0000-0000-000000000001','authorization','CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED','assigned Salesperson is denied'),
  ('e4100000-0000-0000-0000-000000000007','e4000000-0000-0000-0000-000000000001','authorization','CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED','unassigned Salesperson is denied'),
  ('e4100000-0000-0000-0000-000000000008','e4000000-0000-0000-0000-000000000001','authorization','CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED','Advertiser is denied'),
  ('e4100000-0000-0000-0000-000000000009','e4000000-0000-0000-0000-000000000001','authorization','CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID','inactive membership is denied'),
  ('e4100000-0000-0000-0000-000000000010','e4000000-0000-0000-0000-000000000001','authorization','CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID','inactive profile is denied'),
  ('e4100000-0000-0000-0000-000000000011','e4000000-0000-0000-0000-000000000001','authorization','CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID','wrong selected organization is denied'),
  ('e4100000-0000-0000-0000-000000000014','e4000000-0000-0000-0000-000000000003','inactive_org','CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID','inactive organization is denied'),
  ('e4100000-0000-0000-0000-000000000001','e4000000-0000-0000-0000-000000000002','foreign','CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID','foreign organization is denied'),
  (null::uuid,'e4000000-0000-0000-0000-000000000001','authorization','AUTH_REQUIRED','unauthenticated caller is denied')
) as denial(user_id,org_id,label,expected,description);

-- First submission fails closed if the immutable package no longer matches Storage.
update storage.objects as object
set version = 'changed-after-package'
from e4_cases as fixture
where fixture.label = 'stale_storage'
  and object.id = fixture.storage_object_id;
select pg_catalog.set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,gen_random_uuid(),''email'',''Stale Printer'',null)',
  'e4000000-0000-0000-0000-000000000001',
  (select campaign_id from e4_cases where label='stale_storage')
), '55000', 'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE',
  'stale Storage evidence blocks the first printer submission');
select is((select status from public.campaigns where id=(select campaign_id from e4_cases where label='stale_storage')),'ready_for_print'::public.campaign_status,'stale package leaves Campaign ready for print');
select is((select count(*) from public.campaign_printer_submissions where campaign_id=(select campaign_id from e4_cases where label='stale_storage')),0::bigint,'stale package creates no printer evidence');
select is((select count(*) from public.audit_events where event_type='campaign.printer_submitted' and entity_id=(select campaign_id from e4_cases where label='stale_storage')),0::bigint,'stale package creates no printer audit');
set local role authenticated;
select results_eq(
  pg_catalog.format(
    'select condition_code||''|''||severity||''|''||action_code||''|''||can_act::text from public.get_command_center_operational_attention(%L::uuid,200) where campaign_id=%L::uuid and condition_code=''campaign_production_blocked''',
    'e4000000-0000-0000-0000-000000000001',
    (select campaign_id from e4_cases where label='stale_storage')
  ),
  array['campaign_production_blocked|critical|campaign_production_review|false']::text[],
  'Command Center projects stale package evidence as a non-actionable review blocker'
);
select is((
  select pg_catalog.count(*)
  from public.get_command_center_operational_attention(
    'e4000000-0000-0000-0000-000000000001', 200
  )
  where campaign_id=(select campaign_id from e4_cases where label='stale_storage')
    and condition_code='printer_submission_required'
),0::bigint,'Command Center never advertises stale package evidence as printer-submittable');
reset role;

-- Invalid request shapes produce no evidence or audit residue.
select pg_catalog.set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,gen_random_uuid(),%s,%s,%s)',
  'e4000000-0000-0000-0000-000000000001', fixture_case.campaign_id,
  fixture.method_sql, fixture.printer_sql, fixture.reference_sql
), '22023', 'CAMPAIGN_PRINTER_SUBMISSION_INVALID', fixture.description)
from (select campaign_id from e4_cases where label = 'input') as fixture_case
cross join lateral (values
  ('null','''Printer''','null','null method is rejected'),
  ('''unknown''','''Printer''','null','unknown method is rejected'),
  ('''Email''','''Printer''','null','noncanonical method is rejected'),
  ('''email''','''''','null','blank printer name is rejected'),
  ('''email''','''   ''','null','whitespace-only printer name is rejected'),
  ('''email''','repeat(''x'',161)','null','overlong printer name is rejected'),
  ('''email''','(''Printer''||chr(10)||''Name'')','null','printer control character is rejected'),
  ('''email''','''<Printer>''','null','printer HTML delimiters are rejected'),
  ('''email''','''Printer''','repeat(''x'',201)','overlong external reference is rejected'),
  ('''email''','''Printer''','(''JOB''||chr(10)||''42'')','external reference control character is rejected'),
  ('''email''','''Printer''','''<JOB-42>''','external reference HTML delimiters are rejected'),
  ('''email''','''Printer''','''https://printer.example/job/42''','external reference URL is rejected')
) as fixture(method_sql,printer_sql,reference_sql,description);
select is((select count(*) from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label = 'input')), 0::bigint, 'invalid inputs create no submission evidence');
select is((select count(*) from public.audit_events where entity_id = (select campaign_id from e4_cases where label = 'input')), 0::bigint, 'invalid inputs create no audit');

-- Every accepted method and every accepted role succeeds exactly once.
create temporary table e4_success_results as
select fixture.label, result.*
from (values
  ('owner_email','e4100000-0000-0000-0000-000000000001'::uuid,'email',U&'\3000Example Printer\3000',U&'\3000JOB-42\3000',pg_catalog.gen_random_uuid()),
  ('admin_portal','e4100000-0000-0000-0000-000000000002','printer_portal','Portal Printer',null,pg_catalog.gen_random_uuid()),
  ('designer_sft','e4100000-0000-0000-0000-000000000003','secure_file_transfer','SFT Printer','CONF-7',pg_catalog.gen_random_uuid()),
  ('owner_other','e4100000-0000-0000-0000-000000000001','other','Other Printer','OTHER-9',pg_catalog.gen_random_uuid())
) as fixture(label,user_id,method,printer,reference,operation_id)
join e4_cases as case_row using (label)
cross join lateral pg_catalog.set_config('request.jwt.claim.sub',fixture.user_id::text,true) as claim
cross join lateral public.submit_campaign_to_printer(
  'e4000000-0000-0000-0000-000000000001',case_row.campaign_id,
  fixture.operation_id,fixture.method,fixture.printer,fixture.reference
) as result;
select is((select count(*) from e4_success_results), 4::bigint, 'Owner Administrator and Designer succeed across all four methods');
select is((select count(*) from e4_success_results where previous_status = 'ready_for_print' and current_status = 'sent_to_printer' and not replayed), 4::bigint, 'first successes return the exact historical transition');
select is((select count(*) from public.campaigns where id in (select campaign_id from e4_success_results) and status = 'sent_to_printer'), 4::bigint, 'first successes advance all Campaigns');
select is((select count(*) from public.campaign_printer_submissions where campaign_id in (select campaign_id from e4_success_results)), 4::bigint, 'first successes create one submission each');
select is((select count(*) from public.audit_events where event_type = 'campaign.printer_submitted' and entity_id in (select campaign_id from e4_success_results)), 4::bigint, 'first successes create one dedicated audit each');
select is((select count(*) from public.audit_events where event_type = 'campaign.status_changed' and entity_id in (select campaign_id from e4_success_results)), 0::bigint, 'first successes create no generic status audit');
select is((select printer_name from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label = 'owner_email')), 'Example Printer', 'printer name is NFKC normalized and trimmed');
select is((select external_reference from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label = 'owner_email')), 'JOB-42', 'external reference is NFKC normalized and trimmed');
select is((select submitting_membership_id from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label = 'admin_portal')), 'e4200000-0000-0000-0000-000000000002'::uuid, 'trusted submitting membership is recorded');
select ok((select submission.campaign_production_release_id = fixture.release_id and submission.campaign_production_package_id = fixture.package_id from public.campaign_printer_submissions submission join e4_cases fixture on fixture.campaign_id = submission.campaign_id where fixture.label = 'owner_email'), 'submission records exact trusted release and package lineage');
select is((select source_status::text || '|' || target_status from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label = 'owner_email')), 'ready_for_print|sent_to_printer', 'submission source and target are fixed');
select is((select request_fingerprint_sha256_checksum from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label = 'owner_email')),
  pg_catalog.encode(extensions.digest(pg_catalog.convert_to('{"external_reference":"JOB-42","printer_name":"Example Printer","submission_method":"email"}','UTF8'),'sha256'),'hex'),
  'request fingerprint is SHA-256 of exact canonical normalized request JSON');
select ok((select submitted_at = pg_catalog.transaction_timestamp() from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label = 'owner_email')), 'submission timestamp is transaction time');
select is((select details from public.audit_events where event_type = 'campaign.printer_submitted' and entity_id = (select campaign_id from e4_cases where label = 'owner_email')),
  '{"current_status":"sent_to_printer","external_reference":"JOB-42","previous_status":"ready_for_print","printer_name":"Example Printer","submission_method":"email"}'::jsonb,
  'audit details contain only normalized safe printer-facing values and statuses');

-- Empty external references canonicalize to null and replay equivalently.
select pg_catalog.set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
create temporary table e4_empty_operation as select pg_catalog.gen_random_uuid() operation_id;
select lives_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Null Printer'',''   '')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='empty_reference'),(select operation_id from e4_empty_operation)
), 'empty external reference is accepted');
select is((select external_reference from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label='empty_reference')), null::text, 'empty external reference is stored as null');
select results_eq(pg_catalog.format(
  'select previous_status::text||''|''||current_status||''|''||coalesce(external_reference,''NULL'')||''|''||replayed from public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Null Printer'',null)',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='empty_reference'),(select operation_id from e4_empty_operation)
), array['ready_for_print|sent_to_printer|NULL|true']::text[], 'null and normalized empty reference replay identically');

-- Exact replay, changed-request conflicts, and one-submission semantics.
create temporary table e4_replay_operation as select pg_catalog.gen_random_uuid() operation_id;
grant select on e4_replay_operation to authenticated;
select lives_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Replay Printer'',''R-1'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress'),(select operation_id from e4_replay_operation)
), 'first replay case submission succeeds');
select throws_ok(pg_catalog.format(
  'select public.transition_campaign_status(%L::uuid,%L::uuid,''sent_to_printer'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress')
), '55000', 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED',
  'generic printer edge keeps its protected token after dedicated submission wins');
select results_eq(pg_catalog.format(
  'select previous_status::text||''|''||current_status||''|''||replayed from public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Replay Printer'',''R-1'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress'),(select operation_id from e4_replay_operation)
), array['ready_for_print|sent_to_printer|true']::text[], 'exact immediate replay returns historical result');
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''other'',''Replay Printer'',''R-1'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress'),(select operation_id from e4_replay_operation)
), '55000', 'CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT', 'changed method conflicts with same operation');
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Changed Printer'',''R-1'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress'),(select operation_id from e4_replay_operation)
), '55000', 'CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT', 'changed printer conflicts with same operation');
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Replay Printer'',''R-2'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress'),(select operation_id from e4_replay_operation)
), '55000', 'CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT', 'changed external reference conflicts with same operation');
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Replay Printer'',''R-1'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='generic_guard'),(select operation_id from e4_replay_operation)
), '55000', 'CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT', 'same operation for another Campaign conflicts');
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,gen_random_uuid(),''email'',''Replay Printer'',''R-1'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress')
), '55000', 'CAMPAIGN_ALREADY_SUBMITTED_TO_PRINTER', 'different operation cannot resubmit one package');

-- Historical replay survives all later progression.
reset role;
set local session_replication_role = replica;
update public.campaigns set status='mailed_or_published'
where id=(select campaign_id from e4_cases where label='replay_progress');
set local session_replication_role = origin;
set local role authenticated;
select results_eq(pg_catalog.format(
  'select current_status::text||''|''||replayed from public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Replay Printer'',''R-1'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress'),(select operation_id from e4_replay_operation)
), array['sent_to_printer|true']::text[], 'replay after mailed_or_published returns historical sent status');
reset role;
set local session_replication_role = replica;
update public.campaigns set status='completed'
where id=(select campaign_id from e4_cases where label='replay_progress');
set local session_replication_role = origin;
set local role authenticated;
select results_eq(pg_catalog.format(
  'select previous_status::text||''|''||current_status||''|''||replayed from public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Replay Printer'',''R-1'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='replay_progress'),(select operation_id from e4_replay_operation)
), array['ready_for_print|sent_to_printer|true']::text[], 'replay after completed returns exact historical operation result');
reset role;
select is((select count(*) from public.campaign_printer_submissions where campaign_id = (select campaign_id from e4_cases where label='replay_progress')), 1::bigint, 'replay and conflicts retain one immutable submission');
select is((select count(*) from public.audit_events where event_type='campaign.printer_submitted' and entity_id = (select campaign_id from e4_cases where label='replay_progress')), 1::bigint, 'replay and conflicts retain one printer audit');

-- Missing-package failure does not consume the operation and is retryable.
create temporary table e4_retry_operation as select pg_catalog.gen_random_uuid() operation_id;
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Retry Printer'',null)',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='retry_missing'),(select operation_id from e4_retry_operation)
), '55000', 'CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED', 'missing package fails safely');
select is((select count(*) from public.campaign_printer_submissions where operation_id = (select operation_id from e4_retry_operation)), 0::bigint, 'failed missing-package operation leaves no evidence');
update e4_cases set package_id = pg_catalog.gen_random_uuid() where label = 'retry_missing';
insert into public.campaign_production_packages(
  id,organization_id,campaign_id,campaign_production_release_id,operation_id,
  package_version,manifest_version,manifest_json,manifest_sha256_checksum,
  package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id
)
select package_id,organization_id,campaign_id,release_id,pg_catalog.gen_random_uuid(),
  1,'atlas.production-manifest.v1',pg_catalog.jsonb_build_object(
    'slots',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'artwork',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
        'sequence',1,'path','artwork/slot-001/01-front.pdf',
        'sha256',repeat('a',64),'media_type','application/pdf','bytes',1
      ))
    ))
  ),repeat('a',64),repeat('b',64),1,1,
  'e4200000-0000-0000-0000-000000000001'
from e4_cases where label='retry_missing';
insert into public.campaign_production_package_assets(
  organization_id,campaign_production_package_id,source_artwork_asset_id,
  storage_object_id,storage_object_version,slot_sequence,asset_sequence,
  package_path,sha256_checksum
)
select organization_id,package_id,source_asset_id,storage_object_id,
  storage_object_version,1,1,'artwork/slot-001/01-front.pdf',repeat('a',64)
from e4_cases where label='retry_missing';
select results_eq(pg_catalog.format(
  'select previous_status::text||''|''||current_status||''|''||replayed from public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Retry Printer'',null)',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='retry_missing'),(select operation_id from e4_retry_operation)
), array['ready_for_print|sent_to_printer|false']::text[], 'same failed operation succeeds after package correction');

-- Every invalid first-submission source state is denied without residue.
select throws_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,gen_random_uuid(),''email'',''Source Printer'',null)',
  'e4000000-0000-0000-0000-000000000001',fixture.campaign_id
), '55000', 'CAMPAIGN_PRINTER_SUBMISSION_SOURCE_STATUS_INVALID', 'first submission rejects source ' || fixture.status)
from e4_cases as fixture where fixture.label like 'source_%';
select is((select count(*) from public.campaign_printer_submissions submission join e4_cases fixture using (campaign_id) where fixture.label like 'source_%'), 0::bigint, 'invalid source states create no submission evidence');

-- Direct and generic bypass paths fail closed.
select throws_ok(pg_catalog.format(
  'update public.campaigns set status=''sent_to_printer'' where id=%L::uuid',
  (select campaign_id from e4_cases where label='generic_guard')
), '55000', 'CAMPAIGN_PRINTER_SUBMISSION_REQUIRED', 'privileged direct Campaign update requires submission evidence');
select throws_ok(pg_catalog.format(
  'select public.transition_campaign_status(%L::uuid,%L::uuid,''sent_to_printer'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='generic_guard')
), '55000', 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED', 'generic ready_for_print transition requires dedicated RPC');
select pg_temp.e4_make_case('generic_proofing', 'proofing');
select throws_ok(pg_catalog.format(
  'select public.transition_campaign_status(%L::uuid,%L::uuid,''ready_for_print'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='generic_proofing')
), '55000', 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED', 'generic proofing transition remains protected');
set local role authenticated;
select throws_ok($$insert into public.campaign_printer_submissions(organization_id,campaign_id,campaign_production_release_id,campaign_production_package_id,operation_id,source_status,target_status,submitting_membership_id,submission_method,printer_name,request_fingerprint_sha256_checksum) select organization_id,campaign_id,release_id,package_id,gen_random_uuid(),'ready_for_print','sent_to_printer','e4200000-0000-0000-0000-000000000001','email','Fake Printer',repeat('a',64) from e4_cases where label='generic_guard'$$, '42501', null, 'authenticated caller cannot insert valid-looking evidence');
reset role;

-- Hardened lineage guard binds separately FK-backed accepted identities.
select throws_ok($$
  insert into public.campaign_printer_submissions(
    organization_id,campaign_id,campaign_production_release_id,
    campaign_production_package_id,operation_id,source_status,target_status,
    submitting_membership_id,submission_method,printer_name,
    request_fingerprint_sha256_checksum
  )
  select a.organization_id,a.campaign_id,a.release_id,b.package_id,
    pg_catalog.gen_random_uuid(),'ready_for_print','sent_to_printer',
    'e4200000-0000-0000-0000-000000000001','email','Mismatch Printer',repeat('a',64)
  from e4_cases a cross join e4_cases b
  where a.label='lineage_a' and b.label='lineage_b'
$$, '55000', 'CAMPAIGN_PRINTER_SUBMISSION_INVARIANT_FAILURE', 'lineage guard rejects a mismatched package identity');

-- Evidence immutability applies even to postgres.
select throws_ok($$update public.campaign_printer_submissions set printer_name='Changed' where campaign_id=(select campaign_id from e4_cases where label='owner_email')$$, '55000', 'CAMPAIGN_PRINTER_SUBMISSION_IMMUTABLE', 'submission UPDATE is rejected');
select throws_ok($$delete from public.campaign_printer_submissions where campaign_id=(select campaign_id from e4_cases where label='owner_email')$$, '55000', 'CAMPAIGN_PRINTER_SUBMISSION_IMMUTABLE', 'submission DELETE is rejected');

-- Controlled cancellation remains compatible and exact replay remains valid.
create temporary table e4_cancel_operations(label text primary key, operation_id uuid not null);
insert into e4_cancel_operations values ('cancel_owner',pg_catalog.gen_random_uuid()),('cancel_admin',pg_catalog.gen_random_uuid());
select lives_ok(pg_catalog.format(
  'select public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Cancel Printer'',%L)',
  'e4000000-0000-0000-0000-000000000001',fixture.campaign_id,operation.operation_id,fixture.label
), 'submission before cancellation succeeds: ' || fixture.label)
from e4_cases fixture join e4_cancel_operations operation using(label);
select pg_catalog.set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000003',true);
select throws_ok(pg_catalog.format(
  'select public.cancel_campaign(%L::uuid,%L::uuid,''Designer denied'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='cancel_admin')
), '42501', 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED', 'Designer cannot cancel after printer submission');
select pg_catalog.set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select lives_ok(pg_catalog.format(
  'select public.cancel_campaign(%L::uuid,%L::uuid,''Owner cancellation'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='cancel_owner')
), 'Owner may cancel after printer submission');
select pg_catalog.set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000002',true);
select lives_ok(pg_catalog.format(
  'select public.cancel_campaign(%L::uuid,%L::uuid,''Administrator cancellation'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='cancel_admin')
), 'Administrator may cancel after printer submission');
select is((select count(*) from public.campaigns where id in (select campaign_id from e4_cases where label in ('cancel_owner','cancel_admin')) and status='canceled'), 2::bigint, 'controlled cancellations reach canceled');
select is((select count(*) from public.campaign_printer_submissions where campaign_id in (select campaign_id from e4_cases where label in ('cancel_owner','cancel_admin'))), 2::bigint, 'cancellation preserves immutable submission evidence');
select is((select count(*) from public.audit_events where event_type='campaign.status_changed' and entity_id in (select campaign_id from e4_cases where label in ('cancel_owner','cancel_admin'))), 2::bigint, 'each cancellation creates one established cancellation audit');
select results_eq(pg_catalog.format(
  'select previous_status::text||''|''||current_status||''|''||replayed from public.submit_campaign_to_printer(%L::uuid,%L::uuid,%L::uuid,''email'',''Cancel Printer'',''cancel_owner'')',
  'e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='cancel_owner'),(select operation_id from e4_cancel_operations where label='cancel_owner')
), array['ready_for_print|sent_to_printer|true']::text[], 'exact submission replay remains valid after cancellation');
select is((select count(*) from public.audit_events where event_type='campaign.printer_submitted' and entity_id in (select campaign_id from e4_cases where label in ('cancel_owner','cancel_admin'))), 2::bigint, 'cancellation and replay create no extra printer audit');

-- Remaining generic transitions continue to work with the established roles.
select pg_temp.e4_make_case('generic_draft','draft');
select pg_temp.e4_make_case('generic_selling','selling');
select pg_temp.e4_make_case('generic_artwork','artwork_collection');
select pg_temp.e4_make_case('generic_sent','sent_to_printer');
select pg_temp.e4_make_case('generic_mailed','mailed_or_published');
select pg_catalog.set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select lives_ok(pg_catalog.format('select public.transition_campaign_status(%L::uuid,%L::uuid,''selling'')','e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='generic_draft')), 'draft to selling remains generic');
select lives_ok(pg_catalog.format('select public.transition_campaign_status(%L::uuid,%L::uuid,''artwork_collection'')','e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='generic_selling')), 'selling to artwork_collection remains generic');
select lives_ok(pg_catalog.format('select public.transition_campaign_status(%L::uuid,%L::uuid,''proofing'')','e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='generic_artwork')), 'artwork_collection to proofing remains generic');
select throws_ok(pg_catalog.format('select public.transition_campaign_status(%L::uuid,%L::uuid,''mailed_or_published'')','e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='generic_sent')), '55000', 'CAMPAIGN_FULFILLMENT_RPC_REQUIRED', 'sent_to_printer to mailed_or_published requires fulfillment RPC');
select throws_ok(pg_catalog.format('select public.transition_campaign_status(%L::uuid,%L::uuid,''completed'')','e4000000-0000-0000-0000-000000000001',(select campaign_id from e4_cases where label='generic_mailed')), '55000', 'CAMPAIGN_CLOSEOUT_RPC_REQUIRED', 'mailed_or_published to completed requires closeout RPC');

select * from finish();
rollback;

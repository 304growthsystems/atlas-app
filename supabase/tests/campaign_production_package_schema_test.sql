begin;
create extension if not exists pgtap;
select no_plan();

-- Exact catalog contract.
select has_table('public', 'campaign_production_packages', 'production packages table exists');
select has_table('public', 'campaign_production_package_assets', 'production package assets table exists');

select columns_are(
  'public', 'campaign_production_packages',
  array[
    'id', 'organization_id', 'campaign_id',
    'campaign_production_release_id', 'operation_id', 'package_version',
    'manifest_version', 'manifest_json', 'manifest_sha256_checksum',
    'package_fingerprint_sha256_checksum', 'asset_count',
    'total_asset_bytes', 'created_at', 'creating_membership_id'
  ],
  'parent columns and order are exact'
);
select columns_are(
  'public', 'campaign_production_package_assets',
  array[
    'id', 'organization_id', 'campaign_production_package_id',
    'source_artwork_asset_id', 'storage_object_id',
    'storage_object_version', 'slot_sequence', 'asset_sequence',
    'package_path', 'sha256_checksum'
  ],
  'child columns and order are exact'
);

select is(
  (
    select pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'name', attribute.attname,
        'type', pg_catalog.format_type(attribute.atttypid, attribute.atttypmod),
        'not_null', attribute.attnotnull,
        'default', coalesce(
          pg_catalog.pg_get_expr(definition.adbin, definition.adrelid), ''
        )
      ) order by attribute.attnum
    )
    from pg_catalog.pg_attribute as attribute
    left join pg_catalog.pg_attrdef as definition
      on definition.adrelid = attribute.attrelid
      and definition.adnum = attribute.attnum
    where attribute.attrelid = 'public.campaign_production_packages'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
  ),
  '[
    {"name":"id","type":"uuid","not_null":true,"default":"gen_random_uuid()"},
    {"name":"organization_id","type":"uuid","not_null":true,"default":""},
    {"name":"campaign_id","type":"uuid","not_null":true,"default":""},
    {"name":"campaign_production_release_id","type":"uuid","not_null":true,"default":""},
    {"name":"operation_id","type":"uuid","not_null":true,"default":""},
    {"name":"package_version","type":"integer","not_null":true,"default":""},
    {"name":"manifest_version","type":"text","not_null":true,"default":""},
    {"name":"manifest_json","type":"jsonb","not_null":true,"default":""},
    {"name":"manifest_sha256_checksum","type":"text","not_null":true,"default":""},
    {"name":"package_fingerprint_sha256_checksum","type":"text","not_null":true,"default":""},
    {"name":"asset_count","type":"integer","not_null":true,"default":""},
    {"name":"total_asset_bytes","type":"bigint","not_null":true,"default":""},
    {"name":"created_at","type":"timestamp with time zone","not_null":true,"default":"transaction_timestamp()"},
    {"name":"creating_membership_id","type":"uuid","not_null":true,"default":""}
  ]'::jsonb,
  'parent types nullability and defaults are exact'
);
select is(
  (
    select pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'name', attribute.attname,
        'type', pg_catalog.format_type(attribute.atttypid, attribute.atttypmod),
        'not_null', attribute.attnotnull,
        'default', coalesce(
          pg_catalog.pg_get_expr(definition.adbin, definition.adrelid), ''
        )
      ) order by attribute.attnum
    )
    from pg_catalog.pg_attribute as attribute
    left join pg_catalog.pg_attrdef as definition
      on definition.adrelid = attribute.attrelid
      and definition.adnum = attribute.attnum
    where attribute.attrelid =
        'public.campaign_production_package_assets'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
  ),
  '[
    {"name":"id","type":"uuid","not_null":true,"default":"gen_random_uuid()"},
    {"name":"organization_id","type":"uuid","not_null":true,"default":""},
    {"name":"campaign_production_package_id","type":"uuid","not_null":true,"default":""},
    {"name":"source_artwork_asset_id","type":"uuid","not_null":true,"default":""},
    {"name":"storage_object_id","type":"uuid","not_null":true,"default":""},
    {"name":"storage_object_version","type":"text","not_null":true,"default":""},
    {"name":"slot_sequence","type":"integer","not_null":true,"default":""},
    {"name":"asset_sequence","type":"integer","not_null":true,"default":""},
    {"name":"package_path","type":"text","not_null":true,"default":""},
    {"name":"sha256_checksum","type":"text","not_null":true,"default":""}
  ]'::jsonb,
  'child types nullability and defaults are exact'
);

select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_production_packages'::regclass
     and contype = 'p'),
  array['campaign_production_packages_pkey']::text[],
  'parent primary key is exact'
);
select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_production_package_assets'::regclass
     and contype = 'p'),
  array['campaign_production_package_assets_pkey']::text[],
  'child primary key is exact'
);
select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_production_packages'::regclass
     and contype = 'u'),
  array[
    'campaign_production_packages_operation_key',
    'campaign_production_packages_organization_id_key',
    'campaign_production_packages_release_key'
  ]::text[],
  'parent uniqueness inventory is exact'
);
select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_production_package_assets'::regclass
     and contype = 'u'),
  array[
    'campaign_production_package_assets_path_key',
    'campaign_production_package_assets_sequence_key',
    'campaign_production_package_assets_source_key'
  ]::text[],
  'child uniqueness inventory is exact'
);
select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_production_packages'::regclass
     and contype = 'c'),
  array[
    'campaign_production_packages_asset_count_check',
    'campaign_production_packages_fingerprint_checksum_check',
    'campaign_production_packages_manifest_checksum_check',
    'campaign_production_packages_manifest_object_check',
    'campaign_production_packages_manifest_version_check',
    'campaign_production_packages_package_version_check',
    'campaign_production_packages_total_asset_bytes_check'
  ]::text[],
  'parent check inventory is exact'
);
select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.campaign_production_package_assets'::regclass
     and contype = 'c'),
  array[
    'campaign_production_package_assets_asset_sequence_check',
    'campaign_production_package_assets_checksum_check',
    'campaign_production_package_assets_package_path_check',
    'campaign_production_package_assets_slot_sequence_check',
    'campaign_production_package_assets_storage_version_check'
  ]::text[],
  'child check inventory is exact'
);

select fk_ok('public', 'campaign_production_packages', array['organization_id'],
  'public', 'organizations', array['id'], 'parent organization FK is exact');
select fk_ok(
  'public', 'campaign_production_packages',
  array['organization_id', 'campaign_id'],
  'public', 'campaign_production_releases',
  array['organization_id', 'campaign_id'],
  'release campaign linkage is tenant-safe'
);
select fk_ok(
  'public', 'campaign_production_packages',
  array['campaign_production_release_id'],
  'public', 'campaign_production_releases', array['id'],
  'package links directly to immutable release identity'
);
select fk_ok(
  'public', 'campaign_production_packages',
  array['organization_id', 'creating_membership_id'],
  'public', 'organization_memberships', array['organization_id', 'id'],
  'creating membership FK is tenant-safe'
);
select fk_ok(
  'public', 'campaign_production_package_assets',
  array['organization_id', 'campaign_production_package_id'],
  'public', 'campaign_production_packages', array['organization_id', 'id'],
  'child package FK is tenant-safe'
);
select fk_ok(
  'public', 'campaign_production_package_assets',
  array['organization_id', 'source_artwork_asset_id'],
  'public', 'artwork_assets', array['organization_id', 'id'],
  'source artwork FK is tenant-safe'
);
select ok(
  exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.artwork_assets'::regclass
      and conname = 'artwork_assets_organization_id_key'
      and contype = 'u'
  ),
  'artwork assets have the narrow supporting tenant identity key'
);

select is(
  (select array_agg(indexname::text order by indexname)
   from pg_catalog.pg_indexes
   where schemaname = 'public'
     and tablename = 'campaign_production_packages'),
  array[
    'campaign_production_packages_campaign_release_idx',
    'campaign_production_packages_membership_idx',
    'campaign_production_packages_operation_key',
    'campaign_production_packages_organization_id_key',
    'campaign_production_packages_pkey',
    'campaign_production_packages_release_id_idx',
    'campaign_production_packages_release_key'
  ]::text[],
  'parent index inventory is exact'
);
select is(
  (select array_agg(indexname::text order by indexname)
   from pg_catalog.pg_indexes
   where schemaname = 'public'
     and tablename = 'campaign_production_package_assets'),
  array[
    'campaign_production_package_assets_path_key',
    'campaign_production_package_assets_pkey',
    'campaign_production_package_assets_sequence_key',
    'campaign_production_package_assets_source_asset_idx',
    'campaign_production_package_assets_source_key'
  ]::text[],
  'child index inventory is exact'
);
select is(
  (select count(*)::integer
   from pg_catalog.pg_indexes as index_row
   where index_row.schemaname = 'public'
     and index_row.tablename in (
       'campaign_production_packages',
       'campaign_production_package_assets'
     )
     and pg_catalog.obj_description(
       (pg_catalog.quote_ident(index_row.schemaname) || '.' ||
        pg_catalog.quote_ident(index_row.indexname))::regclass,
       'pg_class'
     ) is not null),
  12,
  'every package index documents its purpose'
);

-- Internal evidence boundary and immutable trigger security.
select is(
  (select pg_catalog.pg_get_userbyid(relowner)
   from pg_catalog.pg_class
   where oid = 'public.campaign_production_packages'::regclass),
  'postgres', 'parent owner is postgres'
);
select is(
  (select pg_catalog.pg_get_userbyid(relowner)
   from pg_catalog.pg_class
   where oid = 'public.campaign_production_package_assets'::regclass),
  'postgres', 'child owner is postgres'
);
select ok((select relrowsecurity from pg_catalog.pg_class
  where oid='public.campaign_production_packages'::regclass), 'parent RLS is enabled');
select ok((select relrowsecurity from pg_catalog.pg_class
  where oid='public.campaign_production_package_assets'::regclass), 'child RLS is enabled');
select policies_are('public', 'campaign_production_packages', array[]::text[], 'parent has zero policies');
select policies_are('public', 'campaign_production_package_assets', array[]::text[], 'child has zero policies');
select ok(not pg_catalog.has_table_privilege('public', 'public.campaign_production_packages', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'), 'PUBLIC has no parent privileges');
select ok(not pg_catalog.has_table_privilege('public', 'public.campaign_production_package_assets', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'), 'PUBLIC has no child privileges');
select table_privs_are('public', 'campaign_production_packages', 'anon', array[]::text[], 'anon has no parent privileges');
select table_privs_are('public', 'campaign_production_packages', 'authenticated', array[]::text[], 'authenticated has no parent privileges');
select table_privs_are('public', 'campaign_production_packages', 'service_role', array[]::text[], 'service role has no parent privileges');
select table_privs_are('public', 'campaign_production_package_assets', 'anon', array[]::text[], 'anon has no child privileges');
select table_privs_are('public', 'campaign_production_package_assets', 'authenticated', array[]::text[], 'authenticated has no child privileges');
select table_privs_are('public', 'campaign_production_package_assets', 'service_role', array[]::text[], 'service role has no child privileges');

select has_function('public', 'reject_campaign_production_package_mutation', array[]::text[], 'immutability function exists');
select function_returns('public', 'reject_campaign_production_package_mutation', array[]::text[], 'trigger', 'immutability function returns trigger');
select function_lang_is('public', 'reject_campaign_production_package_mutation', array[]::text[], 'plpgsql', 'immutability function uses plpgsql');
select ok(not (select prosecdef from pg_catalog.pg_proc where oid='public.reject_campaign_production_package_mutation()'::regprocedure), 'immutability function is SECURITY INVOKER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid='public.reject_campaign_production_package_mutation()'::regprocedure), 'postgres', 'immutability function owner is postgres');
select is((select proconfig from pg_catalog.pg_proc where oid='public.reject_campaign_production_package_mutation()'::regprocedure), array['search_path=""']::text[], 'immutability function has empty search path');
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace='public'::regnamespace and proname='reject_campaign_production_package_mutation'), 1, 'immutability function has one overload');
select function_privs_are('public', 'reject_campaign_production_package_mutation', array[]::text[], 'anon', array[]::text[], 'anon cannot execute immutability function');
select function_privs_are('public', 'reject_campaign_production_package_mutation', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute immutability function');
select function_privs_are('public', 'reject_campaign_production_package_mutation', array[]::text[], 'service_role', array[]::text[], 'service role cannot execute immutability function');
select ok(not pg_catalog.has_function_privilege('public', 'public.reject_campaign_production_package_mutation()', 'EXECUTE'), 'PUBLIC cannot execute immutability function');
select trigger_is('public', 'campaign_production_packages', 'campaign_production_packages_reject_mutation', 'public', 'reject_campaign_production_package_mutation', 'parent immutable trigger is installed');
select trigger_is('public', 'campaign_production_package_assets', 'campaign_production_package_assets_reject_mutation', 'public', 'reject_campaign_production_package_mutation', 'child immutable trigger is installed');

select has_function('public', 'require_campaign_production_package_release_link', array[]::text[], 'exact release-link guard exists');
select is_definer('public', 'require_campaign_production_package_release_link', array[]::text[], 'release-link guard can read internal release evidence');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid='public.require_campaign_production_package_release_link()'::regprocedure), 'postgres', 'release-link guard owner is postgres');
select is((select proconfig from pg_catalog.pg_proc where oid='public.require_campaign_production_package_release_link()'::regprocedure), array['search_path=""']::text[], 'release-link guard has empty search path');
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace='public'::regnamespace and proname='require_campaign_production_package_release_link'), 1, 'release-link guard has one overload');
select function_privs_are('public', 'require_campaign_production_package_release_link', array[]::text[], 'anon', array[]::text[], 'anon cannot execute release-link guard');
select function_privs_are('public', 'require_campaign_production_package_release_link', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute release-link guard');
select function_privs_are('public', 'require_campaign_production_package_release_link', array[]::text[], 'service_role', array[]::text[], 'service role cannot execute release-link guard');
select ok(not pg_catalog.has_function_privilege('public', 'public.require_campaign_production_package_release_link()', 'EXECUTE'), 'PUBLIC cannot execute release-link guard');
select trigger_is('public', 'campaign_production_packages', 'campaign_production_packages_require_release_link', 'public', 'require_campaign_production_package_release_link', 'parent exact release-link trigger is installed');

select is(
  (select array_agg(attname::text order by attnum)
   from pg_catalog.pg_attribute
   where attrelid in (
     'public.campaign_production_packages'::regclass,
     'public.campaign_production_package_assets'::regclass
   )
   and attnum > 0 and not attisdropped
   and attname ~ '(amount|paid|balance|payment|receipt|clearance|allocation|reversal|waiver|financial|contact|email|phone|address|opportunity|notes)'),
  null::text[],
  'package schema contains no financial or customer-detail fields'
);
select is(
  (select array_agg(attname::text order by attnum)
   from pg_catalog.pg_attribute
   where attrelid = 'public.campaign_production_package_assets'::regclass
     and attnum > 0 and not attisdropped
     and attname in ('storage_bucket', 'storage_object_path')),
  null::text[],
  'child stores no source Storage bucket or path'
);
select policies_are('storage', 'objects', array['artwork_asset_intakes_exact_insert'], 'Storage policy inventory is unchanged');

-- Privileged rolled-back evidence fixtures.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
  ('e1000000-0000-0000-0000-000000000001','e1-primary@example.com','x','{}',pg_catalog.now(),pg_catalog.now()),
  ('e1000000-0000-0000-0000-000000000002','e1-foreign@example.com','x','{}',pg_catalog.now(),pg_catalog.now());
insert into public.organizations(id,name,status) values
  ('e1100000-0000-0000-0000-000000000001','E1 Primary','active'),
  ('e1100000-0000-0000-0000-000000000002','E1 Foreign','active');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('e1200000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1000000-0000-0000-0000-000000000001','owner','active'),
  ('e1200000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000002','e1000000-0000-0000-0000-000000000002','owner','active');

insert into public.campaigns(
  id,organization_id,name,territory,product_type,currency,
  publication_date,sales_deadline,artwork_deadline,proof_deadline,
  print_deadline,mailing_quantity,estimated_printing_cost_cents,
  estimated_postage_cost_cents,configured_slot_count,
  standard_slot_price_cents,category_exclusivity_enabled,status
)
select campaign_id, organization_id, campaign_name, 'E1 Territory',
  'Postcard', 'USD', date '2028-12-31', date '2028-12-01',
  date '2028-12-05', date '2028-12-10', date '2028-12-15',
  1000, 10000, 5000, 1, 25000, false, campaign_status
from (values
  ('e1500000-0000-0000-0000-000000000001'::uuid,'e1100000-0000-0000-0000-000000000001'::uuid,'E1 Release One','proofing'::public.campaign_status),
  ('e1500000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000001','E1 Release Two','proofing'),
  ('e1500000-0000-0000-0000-000000000003','e1100000-0000-0000-0000-000000000001','E1 Release Three','proofing'),
  ('e1500000-0000-0000-0000-000000000004','e1100000-0000-0000-0000-000000000001','E1 Artwork','selling'),
  ('e1500000-0000-0000-0000-000000000005','e1100000-0000-0000-0000-000000000002','E1 Foreign Release','proofing'),
  ('e1500000-0000-0000-0000-000000000006','e1100000-0000-0000-0000-000000000002','E1 Foreign Artwork','selling'),
  ('e1500000-0000-0000-0000-000000000007','e1100000-0000-0000-0000-000000000001','E1 Replay Check','proofing')
) as fixture(campaign_id,organization_id,campaign_name,campaign_status);

insert into public.campaign_production_releases(
  id,organization_id,campaign_id,operation_id,source_status,target_status,
  releasing_membership_id
) values
  ('e1600000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000001','e1610000-0000-0000-0000-000000000001','proofing','ready_for_print','e1200000-0000-0000-0000-000000000001'),
  ('e1600000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000002','e1610000-0000-0000-0000-000000000002','proofing','ready_for_print','e1200000-0000-0000-0000-000000000001'),
  ('e1600000-0000-0000-0000-000000000003','e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000003','e1610000-0000-0000-0000-000000000003','proofing','ready_for_print','e1200000-0000-0000-0000-000000000001'),
  ('e1600000-0000-0000-0000-000000000005','e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1610000-0000-0000-0000-000000000005','proofing','ready_for_print','e1200000-0000-0000-0000-000000000002'),
  ('e1600000-0000-0000-0000-000000000007','e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000007','e1610000-0000-0000-0000-000000000007','proofing','ready_for_print','e1200000-0000-0000-0000-000000000001');

insert into public.advertisers(id,organization_id,name,normalized_name,category) values
  ('e1700000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','E1 Advertiser','e1 advertiser','services'),
  ('e1700000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000002','E1 Foreign Advertiser','e1 foreign advertiser','services');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
  ('e1800000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000004','A-01','front','sold',25000,'USD'),
  ('e1800000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000006','A-01','front','sold',25000,'USD');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
  ('e1900000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1700000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000004','e1200000-0000-0000-0000-000000000001','won'),
  ('e1900000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000002','e1700000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000006','e1200000-0000-0000-0000-000000000002','won');
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency) values
  ('e1a00000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000004','e1800000-0000-0000-0000-000000000001','e1700000-0000-0000-0000-000000000001','e1900000-0000-0000-0000-000000000001','e1200000-0000-0000-0000-000000000001','confirmed',25000,'USD'),
  ('e1a00000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000006','e1800000-0000-0000-0000-000000000002','e1700000-0000-0000-0000-000000000002','e1900000-0000-0000-0000-000000000002','e1200000-0000-0000-0000-000000000002','confirmed',25000,'USD');
insert into public.artwork_packages(id,organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id) values
  ('e1b00000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1a00000-0000-0000-0000-000000000001','E1 artwork',2,pg_catalog.now(),'e1200000-0000-0000-0000-000000000001'),
  ('e1b00000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000002','e1a00000-0000-0000-0000-000000000002','E1 foreign artwork',1,pg_catalog.now(),'e1200000-0000-0000-0000-000000000002');
insert into public.artwork_versions(id,organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values
  ('e1c00000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1b00000-0000-0000-0000-000000000001',1,'designer_created','e1200000-0000-0000-0000-000000000001'),
  ('e1c00000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000002','e1b00000-0000-0000-0000-000000000002',1,'designer_created','e1200000-0000-0000-0000-000000000002');
insert into public.artwork_assets(id,organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values
  ('e1d00000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1c00000-0000-0000-0000-000000000001','front','artwork-assets','e1/source-1.pdf','source-1.pdf','application/pdf',100),
  ('e1d00000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000001','e1c00000-0000-0000-0000-000000000001','back','artwork-assets','e1/source-2.pdf','source-2.pdf','application/pdf',200),
  ('e1d00000-0000-0000-0000-000000000003','e1100000-0000-0000-0000-000000000002','e1c00000-0000-0000-0000-000000000002','front','artwork-assets','e1/foreign.pdf','foreign.pdf','application/pdf',100);

-- Parent value and tenant linkage behavior.
select lives_ok($$
  insert into public.campaign_production_packages(
    id,organization_id,campaign_id,campaign_production_release_id,
    operation_id,package_version,manifest_version,manifest_json,
    manifest_sha256_checksum,package_fingerprint_sha256_checksum,
    asset_count,total_asset_bytes,creating_membership_id
  ) values (
    'e1e00000-0000-0000-0000-000000000001',
    'e1100000-0000-0000-0000-000000000001',
    'e1500000-0000-0000-0000-000000000001',
    'e1600000-0000-0000-0000-000000000001',
    'e1e10000-0000-0000-0000-000000000001',1,
    'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),
    1,100,'e1200000-0000-0000-0000-000000000001'
  )
$$, 'valid minimal parent evidence is accepted');
select ok((select created_at=pg_catalog.transaction_timestamp() from public.campaign_production_packages where id='e1e00000-0000-0000-0000-000000000001'), 'parent timestamp is database transaction time');

select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000001','e1e10000-0000-0000-0000-000000000010',1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23503', null, 'package organization mismatch with release is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000002','e1600000-0000-0000-0000-000000000003','e1e10000-0000-0000-0000-000000000011',1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000001')$$, '23503', null, 'package campaign mismatch with release is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000002','e1600000-0000-0000-0000-000000000002','e1e10000-0000-0000-0000-000000000012',1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23503', null, 'creating membership from another organization is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000001','e1600000-0000-0000-0000-000000000001','e1e10000-0000-0000-0000-000000000013',1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000001')$$, '23505', null, 'duplicate package for one release is rejected');

select lives_ok($$insert into public.campaign_production_packages(id,organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1e00000-0000-0000-0000-000000000002','e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000002','e1600000-0000-0000-0000-000000000002','e1e10000-0000-0000-0000-000000000002',1,'atlas.production-manifest.v1','{"schema":"atlas.production-manifest.v1","campaign":{},"production":{},"release":{},"slots":[]}',repeat('c',64),repeat('d',64),2,300,'e1200000-0000-0000-0000-000000000001')$$, 'second valid parent is accepted');
select lives_ok($$insert into public.campaign_production_packages(id,organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1e00000-0000-0000-0000-000000000003','e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000003','e1600000-0000-0000-0000-000000000003','e1e10000-0000-0000-0000-000000000003',1,'atlas.production-manifest.v1','{}',repeat('e',64),repeat('f',64),1,100,'e1200000-0000-0000-0000-000000000001')$$, 'third valid parent is accepted');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000001','e1500000-0000-0000-0000-000000000007','e1600000-0000-0000-0000-000000000007','e1e10000-0000-0000-0000-000000000001',1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000001')$$, '23505', null, 'duplicate organization operation is rejected');

-- Reuse the unused foreign release for independent parent check failures.
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),2,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'package version other than one is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v2','{}',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'wrong manifest version is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1',null,repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23502', null, 'SQL null manifest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','null',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'JSON null manifest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','[]',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'array manifest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','"x"',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'string manifest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','1',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'number manifest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','true',repeat('a',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'boolean manifest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('A',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'uppercase manifest digest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}','abc',repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'short manifest digest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('g',64),repeat('b',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'nonhex manifest digest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('A',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'uppercase fingerprint digest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('a',64),'abc',1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'short fingerprint digest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('g',64),1,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'nonhex fingerprint digest is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),0,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'zero asset count is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),25001,1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'asset count above 25000 is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,0,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'zero total bytes is rejected');
select throws_ok($$insert into public.campaign_production_packages(organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values('e1100000-0000-0000-0000-000000000002','e1500000-0000-0000-0000-000000000005','e1600000-0000-0000-0000-000000000005',gen_random_uuid(),1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,-1,'e1200000-0000-0000-0000-000000000002')$$, '23514', null, 'negative total bytes is rejected');

-- Child evidence constraints, tenant linkage, uniqueness, and immutability.
select lives_ok($$insert into public.campaign_production_package_assets(id,organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1f00000-0000-0000-0000-000000000001','e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000001','e1d00000-0000-0000-0000-000000000001','e1f10000-0000-0000-0000-000000000001','storage-version-1',1,1,'slots/001/front.pdf',repeat('1',64))$$, 'valid child evidence is accepted');
select ok((select id is not null from public.campaign_production_package_assets where id='e1f00000-0000-0000-0000-000000000001'), 'valid child evidence persists');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000002','e1e00000-0000-0000-0000-000000000001','e1d00000-0000-0000-0000-000000000003',gen_random_uuid(),'v',1,1,'foreign/package.pdf',repeat('1',64))$$, '23503', null, 'child organization mismatch with package is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000003',gen_random_uuid(),'v',1,1,'foreign/source.pdf',repeat('1',64))$$, '23503', null, 'source asset from another organization is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000001','e1d00000-0000-0000-0000-000000000001',gen_random_uuid(),'v',1,2,'slots/001/front-copy.pdf',repeat('1',64))$$, '23505', null, 'duplicate source asset within package is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000001','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,2,'slots/001/front.pdf',repeat('1',64))$$, '23505', null, 'duplicate package path is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000001','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'slots/001/back.pdf',repeat('1',64))$$, '23505', null, 'duplicate slot and asset sequence is rejected');

select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',0,1,'bad/slot-zero.pdf',repeat('1',64))$$, '23514', null, 'slot sequence zero is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',501,1,'bad/slot-high.pdf',repeat('1',64))$$, '23514', null, 'slot sequence above 500 is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,0,'bad/asset-zero.pdf',repeat('1',64))$$, '23514', null, 'asset sequence zero is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,51,'bad/asset-high.pdf',repeat('1',64))$$, '23514', null, 'asset sequence above 50 is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'',1,1,'bad/version-empty.pdf',repeat('1',64))$$, '23514', null, 'empty Storage version is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),' v ',1,1,'bad/version-trim.pdf',repeat('1',64))$$, '23514', null, 'untrimmed Storage version is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),repeat('v',256),1,1,'bad/version-long.pdf',repeat('1',64))$$, '23514', null, 'Storage version above 255 characters is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'bad/digest.pdf',repeat('A',64))$$, '23514', null, 'uppercase child digest is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'bad/digest.pdf','abc')$$, '23514', null, 'short child digest is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'bad/digest.pdf',repeat('g',64))$$, '23514', null, 'nonhex child digest is rejected');

select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'',repeat('1',64))$$, '23514', null, 'empty package path is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'/absolute.pdf',repeat('1',64))$$, '23514', null, 'leading slash is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,E'bad\\path.pdf',repeat('1',64))$$, '23514', null, 'backslash is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,E'bad\npath.pdf',repeat('1',64))$$, '23514', null, 'control character is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'../escape.pdf',repeat('1',64))$$, '23514', null, 'leading traversal component is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'safe/../escape.pdf',repeat('1',64))$$, '23514', null, 'nested traversal component is rejected');
select throws_ok($$insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum) values('e1100000-0000-0000-0000-000000000001','e1e00000-0000-0000-0000-000000000002','e1d00000-0000-0000-0000-000000000002',gen_random_uuid(),'v',1,1,'bad//empty.pdf',repeat('1',64))$$, '23514', null, 'empty path component is rejected');
select throws_ok($$select pg_catalog.convert_from(pg_catalog.decode('00','hex'),'UTF8')$$, '22021', null, 'PostgreSQL text rejects NUL before package path storage');

select throws_ok($$update public.campaign_production_packages set asset_count=2 where id='e1e00000-0000-0000-0000-000000000001'$$, '55000', 'CAMPAIGN_PRODUCTION_PACKAGE_IMMUTABLE', 'parent UPDATE is rejected with stable token');
select throws_ok($$delete from public.campaign_production_packages where id='e1e00000-0000-0000-0000-000000000001'$$, '55000', 'CAMPAIGN_PRODUCTION_PACKAGE_IMMUTABLE', 'parent DELETE is rejected with stable token');
select throws_ok($$update public.campaign_production_package_assets set package_path='changed.pdf' where id='e1f00000-0000-0000-0000-000000000001'$$, '55000', 'CAMPAIGN_PRODUCTION_PACKAGE_ASSET_IMMUTABLE', 'child UPDATE is rejected with stable token');
select throws_ok($$delete from public.campaign_production_package_assets where id='e1f00000-0000-0000-0000-000000000001'$$, '55000', 'CAMPAIGN_PRODUCTION_PACKAGE_ASSET_IMMUTABLE', 'child DELETE is rejected with stable token');

set local role authenticated;
select throws_ok($$select * from public.campaign_production_packages$$, '42501', null, 'authenticated cannot read parent directly');
select throws_ok($$select * from public.campaign_production_package_assets$$, '42501', null, 'authenticated cannot read child directly');
reset role;

select * from finish();
rollback;

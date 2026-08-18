begin;
create extension if not exists pgtap;

select plan(106);

-- Schema shape, keys, indexes, triggers, grants, and policies.
select has_table('public', 'artwork_packages', 'artwork packages table exists');
select has_table('public', 'artwork_versions', 'artwork versions table exists');
select has_table('public', 'artwork_assets', 'artwork assets table exists');

select is(
  (
    select jsonb_agg(
      jsonb_build_object(
        'name', attribute.attname,
        'type', pg_catalog.format_type(attribute.atttypid, attribute.atttypmod),
        'not_null', attribute.attnotnull,
        'default', coalesce(
          pg_catalog.pg_get_expr(default_value.adbin, default_value.adrelid),
          ''
        )
      )
      order by attribute.attnum
    )
    from pg_catalog.pg_attribute as attribute
    left join pg_catalog.pg_attrdef as default_value
      on default_value.adrelid = attribute.attrelid
      and default_value.adnum = attribute.attnum
    where attribute.attrelid = 'public.artwork_packages'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
  ),
  '[
    {"name":"id","type":"uuid","not_null":true,"default":"gen_random_uuid()"},
    {"name":"organization_id","type":"uuid","not_null":true,"default":""},
    {"name":"placement_id","type":"uuid","not_null":true,"default":""},
    {"name":"requirement_summary","type":"text","not_null":true,"default":""},
    {"name":"required_asset_count","type":"integer","not_null":true,"default":""},
    {"name":"due_at","type":"timestamp with time zone","not_null":true,"default":""},
    {"name":"requested_at","type":"timestamp with time zone","not_null":true,"default":"now()"},
    {"name":"requested_by_membership_id","type":"uuid","not_null":true,"default":""},
    {"name":"current_version_id","type":"uuid","not_null":false,"default":""},
    {"name":"created_at","type":"timestamp with time zone","not_null":true,"default":"now()"},
    {"name":"updated_at","type":"timestamp with time zone","not_null":true,"default":"now()"}
  ]'::jsonb,
  'artwork package columns, types, nullability, and defaults are exact'
);

select is(
  (
    select jsonb_agg(
      jsonb_build_object(
        'name', attribute.attname,
        'type', pg_catalog.format_type(attribute.atttypid, attribute.atttypmod),
        'not_null', attribute.attnotnull,
        'default', coalesce(
          pg_catalog.pg_get_expr(default_value.adbin, default_value.adrelid),
          ''
        )
      )
      order by attribute.attnum
    )
    from pg_catalog.pg_attribute as attribute
    left join pg_catalog.pg_attrdef as default_value
      on default_value.adrelid = attribute.attrelid
      and default_value.adnum = attribute.attnum
    where attribute.attrelid = 'public.artwork_versions'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
  ),
  '[
    {"name":"id","type":"uuid","not_null":true,"default":"gen_random_uuid()"},
    {"name":"organization_id","type":"uuid","not_null":true,"default":""},
    {"name":"artwork_package_id","type":"uuid","not_null":true,"default":""},
    {"name":"version_number","type":"integer","not_null":true,"default":""},
    {"name":"submission_source","type":"text","not_null":true,"default":""},
    {"name":"submitted_by_membership_id","type":"uuid","not_null":true,"default":""},
    {"name":"submitted_at","type":"timestamp with time zone","not_null":true,"default":"now()"},
    {"name":"notes","type":"text","not_null":false,"default":""},
    {"name":"created_at","type":"timestamp with time zone","not_null":true,"default":"now()"}
  ]'::jsonb,
  'artwork version columns, types, nullability, and defaults are exact'
);

select is(
  (
    select jsonb_agg(
      jsonb_build_object(
        'name', attribute.attname,
        'type', pg_catalog.format_type(attribute.atttypid, attribute.atttypmod),
        'not_null', attribute.attnotnull,
        'default', coalesce(
          pg_catalog.pg_get_expr(default_value.adbin, default_value.adrelid),
          ''
        )
      )
      order by attribute.attnum
    )
    from pg_catalog.pg_attribute as attribute
    left join pg_catalog.pg_attrdef as default_value
      on default_value.adrelid = attribute.attrelid
      and default_value.adnum = attribute.attnum
    where attribute.attrelid = 'public.artwork_assets'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
  ),
  '[
    {"name":"id","type":"uuid","not_null":true,"default":"gen_random_uuid()"},
    {"name":"organization_id","type":"uuid","not_null":true,"default":""},
    {"name":"artwork_version_id","type":"uuid","not_null":true,"default":""},
    {"name":"asset_role","type":"text","not_null":true,"default":""},
    {"name":"storage_bucket","type":"text","not_null":true,"default":""},
    {"name":"storage_object_path","type":"text","not_null":true,"default":""},
    {"name":"original_filename","type":"text","not_null":true,"default":""},
    {"name":"mime_type","type":"text","not_null":true,"default":""},
    {"name":"byte_size","type":"bigint","not_null":true,"default":""},
    {"name":"sha256_checksum","type":"text","not_null":false,"default":""},
    {"name":"metadata","type":"jsonb","not_null":true,"default":"''{}''::jsonb"},
    {"name":"created_at","type":"timestamp with time zone","not_null":true,"default":"now()"}
  ]'::jsonb,
  'artwork asset columns, types, nullability, and defaults are exact'
);

select ok(
  exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.placements'::regclass
      and conname = 'placements_organization_id_id_key'
  ),
  'placements has the organization and id tenant key'
);
select ok(
  exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.artwork_packages'::regclass
      and conname = 'artwork_packages_organization_placement_key'
  ),
  'one artwork package exists per organization and placement'
);
select ok(
  exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.artwork_packages'::regclass
      and conname = 'artwork_packages_organization_id_key'
  ),
  'artwork packages expose a tenant composite key'
);
select ok(
  exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.artwork_versions'::regclass
      and conname = 'artwork_versions_organization_package_number_key'
  ),
  'version numbers are unique within a tenant package'
);
select ok(
  exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.artwork_versions'::regclass
      and conname = 'artwork_versions_organization_id_key'
  ),
  'artwork versions expose a tenant composite key'
);
select ok(
  exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.artwork_versions'::regclass
      and conname = 'artwork_versions_current_package_key'
  ),
  'artwork versions expose the current-package ownership key'
);
select ok(
  exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.artwork_assets'::regclass
      and conname = 'artwork_assets_organization_version_object_key'
  ),
  'asset object references are unique within a tenant version'
);
select is(
  (
    select count(*)::bigint
    from pg_catalog.pg_constraint as constraint_record
    where constraint_record.conrelid = 'public.artwork_packages'::regclass
      and constraint_record.contype = 'u'
      and pg_catalog.pg_get_constraintdef(constraint_record.oid)
        = 'UNIQUE (placement_id)'
  ),
  0::bigint,
  'artwork packages do not add a redundant global placement unique key'
);

select fk_ok(
  'public', 'artwork_packages', 'organization_id',
  'public', 'organizations', 'id',
  'artwork package organization foreign key'
);
select fk_ok(
  'public', 'artwork_packages', array['organization_id', 'placement_id'],
  'public', 'placements', array['organization_id', 'id'],
  'artwork package placement belongs to its organization'
);
select fk_ok(
  'public', 'artwork_packages',
  array['organization_id', 'requested_by_membership_id'],
  'public', 'organization_memberships', array['organization_id', 'id'],
  'artwork package requester belongs to its organization'
);
select fk_ok(
  'public', 'artwork_versions', 'organization_id',
  'public', 'organizations', 'id',
  'artwork version organization foreign key'
);
select fk_ok(
  'public', 'artwork_versions',
  array['organization_id', 'artwork_package_id'],
  'public', 'artwork_packages', array['organization_id', 'id'],
  'artwork version package belongs to its organization'
);
select fk_ok(
  'public', 'artwork_versions',
  array['organization_id', 'submitted_by_membership_id'],
  'public', 'organization_memberships', array['organization_id', 'id'],
  'artwork version submitter belongs to its organization'
);
select fk_ok(
  'public', 'artwork_assets', 'organization_id',
  'public', 'organizations', 'id',
  'artwork asset organization foreign key'
);
select fk_ok(
  'public', 'artwork_assets',
  array['organization_id', 'artwork_version_id'],
  'public', 'artwork_versions', array['organization_id', 'id'],
  'artwork asset version belongs to its organization'
);
select fk_ok(
  'public', 'artwork_packages',
  array['organization_id', 'current_version_id', 'id'],
  'public', 'artwork_versions',
  array['organization_id', 'id', 'artwork_package_id'],
  'current artwork version belongs to the exact tenant package'
);

select has_index(
  'public', 'artwork_packages',
  'artwork_packages_organization_due_idx',
  'artwork package organization and due date index exists'
);
select has_index(
  'public', 'artwork_packages',
  'artwork_packages_current_version_idx',
  'artwork package current version partial index exists'
);
select has_index(
  'public', 'artwork_versions',
  'artwork_versions_organization_package_created_idx',
  'artwork version package history index exists'
);
select has_index(
  'public', 'artwork_assets',
  'artwork_assets_organization_version_idx',
  'artwork asset version index exists'
);
select ok(
  (
    select index_record.indpred is not null
    from pg_catalog.pg_index as index_record
    where index_record.indexrelid
      = 'public.artwork_packages_current_version_idx'::regclass
  ),
  'current version index is partial'
);

select has_trigger(
  'public', 'artwork_packages',
  'artwork_packages_set_updated_at',
  'artwork packages reuse the updated-at trigger'
);
select has_trigger(
  'public', 'artwork_versions',
  'artwork_versions_reject_mutation',
  'artwork versions have a defensive immutability trigger'
);
select has_trigger(
  'public', 'artwork_assets',
  'artwork_assets_reject_mutation',
  'artwork assets have a defensive immutability trigger'
);

select ok(
  (
    select table_record.relrowsecurity
    from pg_catalog.pg_class as table_record
    where table_record.oid = 'public.artwork_packages'::regclass
  ),
  'artwork packages have RLS enabled'
);
select ok(
  (
    select table_record.relrowsecurity
    from pg_catalog.pg_class as table_record
    where table_record.oid = 'public.artwork_versions'::regclass
  ),
  'artwork versions have RLS enabled'
);
select ok(
  (
    select table_record.relrowsecurity
    from pg_catalog.pg_class as table_record
    where table_record.oid = 'public.artwork_assets'::regclass
  ),
  'artwork assets have RLS enabled'
);
select policies_are(
  'public', 'artwork_packages',
  array['artwork_packages_select_authorized'],
  'artwork packages have only the authorized read policy'
);
select policies_are(
  'public', 'artwork_versions',
  array['artwork_versions_select_authorized'],
  'artwork versions have only the authorized read policy'
);
select policies_are(
  'public', 'artwork_assets',
  array['artwork_assets_select_authorized'],
  'artwork assets have only the authorized read policy'
);

select is(
  (
    select array_agg(grant_record.privilege_type::text order by grant_record.privilege_type)
    from information_schema.role_table_grants as grant_record
    where grant_record.table_schema = 'public'
      and grant_record.table_name = 'artwork_packages'
      and grant_record.grantee = 'authenticated'
  ),
  array['SELECT'],
  'authenticated receives only package select privilege'
);
select is(
  (
    select array_agg(grant_record.privilege_type::text order by grant_record.privilege_type)
    from information_schema.role_table_grants as grant_record
    where grant_record.table_schema = 'public'
      and grant_record.table_name = 'artwork_versions'
      and grant_record.grantee = 'authenticated'
  ),
  array['SELECT'],
  'authenticated receives only version select privilege'
);
select table_privs_are(
  'public',
  'artwork_assets',
  'authenticated',
  array[]::text[],
  'authenticated receives no whole-table artwork asset privileges'
);
select is(
  (
    select array_agg(attribute.attname::text order by attribute.attnum)
    from pg_catalog.pg_attribute as attribute
    where attribute.attrelid = 'public.artwork_assets'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
      and has_column_privilege(
        'authenticated',
        'public.artwork_assets',
        attribute.attname,
        'SELECT'
      )
  ),
  array[
    'id',
    'organization_id',
    'artwork_version_id',
    'asset_role',
    'original_filename',
    'mime_type',
    'byte_size',
    'metadata'
  ],
  'authenticated receives exactly the Artwork presentation query columns'
);
select is(
  (
    select count(*)::bigint
    from information_schema.role_table_grants as grant_record
    where grant_record.table_schema = 'public'
      and grant_record.table_name in (
        'artwork_packages',
        'artwork_versions',
        'artwork_assets'
      )
      and grant_record.grantee in ('PUBLIC', 'anon')
  ),
  0::bigint,
  'PUBLIC and anon receive no artwork table privileges'
);
select function_privs_are(
  'public',
  'reject_artwork_immutable_mutation',
  array[]::text[],
  'authenticated',
  array[]::text[],
  'authenticated cannot execute the immutability trigger function'
);

-- Deterministic fixtures independent of other database test files.
insert into auth.users(
  id, aud, role, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('13000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'b1-owner@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'b1-admin@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'b1-manager@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'b1-designer@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000005', 'authenticated', 'authenticated', 'b1-placement-sales@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000006', 'authenticated', 'authenticated', 'b1-opportunity-sales@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000007', 'authenticated', 'authenticated', 'b1-unassigned-sales@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000008', 'authenticated', 'authenticated', 'b1-finance@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000009', 'authenticated', 'authenticated', 'b1-advertiser@example.test', 'x', '{}', now(), now()),
  ('13000000-0000-0000-0000-000000000010', 'authenticated', 'authenticated', 'b1-other-sales@example.test', 'x', '{}', now(), now());

insert into public.organizations(id, name) values
  ('23000000-0000-0000-0000-000000000001', 'B1 Atlas A'),
  ('23000000-0000-0000-0000-000000000002', 'B1 Atlas B');

insert into public.organization_memberships(
  id, organization_id, user_id, role
) values
  ('33000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000001', 'owner'),
  ('33000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000002', 'administrator'),
  ('33000000-0000-0000-0000-000000000003', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000003', 'sales_manager'),
  ('33000000-0000-0000-0000-000000000004', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000004', 'designer'),
  ('33000000-0000-0000-0000-000000000005', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000005', 'salesperson'),
  ('33000000-0000-0000-0000-000000000006', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000006', 'salesperson'),
  ('33000000-0000-0000-0000-000000000007', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000007', 'salesperson'),
  ('33000000-0000-0000-0000-000000000008', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000008', 'finance'),
  ('33000000-0000-0000-0000-000000000009', '23000000-0000-0000-0000-000000000001', '13000000-0000-0000-0000-000000000009', 'advertiser'),
  ('33000000-0000-0000-0000-000000000010', '23000000-0000-0000-0000-000000000002', '13000000-0000-0000-0000-000000000010', 'salesperson');

insert into public.profiles(
  id, normalized_email, active_organization_id
) values
  ('13000000-0000-0000-0000-000000000001', 'b1-owner@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000002', 'b1-admin@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000003', 'b1-manager@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000004', 'b1-designer@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000005', 'b1-placement-sales@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000006', 'b1-opportunity-sales@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000007', 'b1-unassigned-sales@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000008', 'b1-finance@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000009', 'b1-advertiser@example.test', '23000000-0000-0000-0000-000000000001'),
  ('13000000-0000-0000-0000-000000000010', 'b1-other-sales@example.test', '23000000-0000-0000-0000-000000000002');

insert into public.advertisers(
  id, organization_id, name, normalized_name, category
) values
  ('43000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', 'B1 Advertiser A', 'b1 advertiser a', 'Dental'),
  ('43000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000002', 'B1 Advertiser B', 'b1 advertiser b', 'Retail');

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, category_exclusivity_enabled, status
) values
  ('53000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', 'B1 Campaign A', 'A', 'Postcard', 'USD', '2028-03-05', '2028-03-01', '2028-03-02', '2028-03-03', '2028-03-04', 100, 0, 0, 4, 10000, false, 'selling'),
  ('53000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000002', 'B1 Campaign B', 'B', 'Postcard', 'USD', '2028-03-05', '2028-03-01', '2028-03-02', '2028-03-03', '2028-03-04', 100, 0, 0, 1, 10000, false, 'selling');

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values
  ('63000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', 'B1-1', 'Front', 'reserved', 10000, 'USD'),
  ('63000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', 'B1-2', 'Back', 'reserved', 10000, 'USD'),
  ('63000000-0000-0000-0000-000000000003', '23000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', 'B1-3', 'Inside', 'reserved', 10000, 'USD'),
  ('63000000-0000-0000-0000-000000000004', '23000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', 'B1-4', 'Insert', 'reserved', 10000, 'USD'),
  ('63000000-0000-0000-0000-000000000005', '23000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000002', 'B1-5', 'Front', 'reserved', 10000, 'USD');

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage
) values
  ('73000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '33000000-0000-0000-0000-000000000001', 'reserved'),
  ('73000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '33000000-0000-0000-0000-000000000006', 'reserved'),
  ('73000000-0000-0000-0000-000000000003', '23000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '33000000-0000-0000-0000-000000000001', 'reserved'),
  ('73000000-0000-0000-0000-000000000004', '23000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '33000000-0000-0000-0000-000000000001', 'reserved'),
  ('73000000-0000-0000-0000-000000000005', '23000000-0000-0000-0000-000000000002', '43000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000002', '33000000-0000-0000-0000-000000000010', 'reserved');

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category
) values
  ('83000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '63000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000001', '73000000-0000-0000-0000-000000000001', '33000000-0000-0000-0000-000000000005', 'reserved', 10000, 'USD', 'Dental'),
  ('83000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '63000000-0000-0000-0000-000000000002', '43000000-0000-0000-0000-000000000001', '73000000-0000-0000-0000-000000000002', '33000000-0000-0000-0000-000000000001', 'reserved', 10000, 'USD', 'Dental'),
  ('83000000-0000-0000-0000-000000000003', '23000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '63000000-0000-0000-0000-000000000003', '43000000-0000-0000-0000-000000000001', '73000000-0000-0000-0000-000000000003', '33000000-0000-0000-0000-000000000001', 'reserved', 10000, 'USD', 'Dental'),
  ('83000000-0000-0000-0000-000000000004', '23000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '63000000-0000-0000-0000-000000000004', '43000000-0000-0000-0000-000000000001', '73000000-0000-0000-0000-000000000004', '33000000-0000-0000-0000-000000000001', 'reserved', 10000, 'USD', 'Dental'),
  ('83000000-0000-0000-0000-000000000005', '23000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000002', '63000000-0000-0000-0000-000000000005', '43000000-0000-0000-0000-000000000002', '73000000-0000-0000-0000-000000000005', '33000000-0000-0000-0000-000000000010', 'reserved', 10000, 'USD', 'Retail');

insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
) values
  ('93000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', '83000000-0000-0000-0000-000000000001', 'Placement-assigned package', 1, '2028-03-02 17:00:00+00', '33000000-0000-0000-0000-000000000001'),
  ('93000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000001', '83000000-0000-0000-0000-000000000002', 'Opportunity-assigned package', 1, '2028-03-02 17:00:00+00', '33000000-0000-0000-0000-000000000001'),
  ('93000000-0000-0000-0000-000000000003', '23000000-0000-0000-0000-000000000001', '83000000-0000-0000-0000-000000000003', 'Unassigned package', 1, '2028-03-02 17:00:00+00', '33000000-0000-0000-0000-000000000001'),
  ('93000000-0000-0000-0000-000000000004', '23000000-0000-0000-0000-000000000002', '83000000-0000-0000-0000-000000000005', 'Other tenant package', 1, '2028-03-02 17:00:00+00', '33000000-0000-0000-0000-000000000010');

insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id, notes
) values
  ('a3000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', '93000000-0000-0000-0000-000000000001', 1, 'staff_entered', '33000000-0000-0000-0000-000000000001', 'First package version'),
  ('a3000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000001', '93000000-0000-0000-0000-000000000002', 1, 'advertiser_supplied', '33000000-0000-0000-0000-000000000006', null),
  ('a3000000-0000-0000-0000-000000000003', '23000000-0000-0000-0000-000000000001', '93000000-0000-0000-0000-000000000003', 1, 'designer_created', '33000000-0000-0000-0000-000000000004', 'Designer version'),
  ('a3000000-0000-0000-0000-000000000004', '23000000-0000-0000-0000-000000000002', '93000000-0000-0000-0000-000000000004', 1, 'staff_entered', '33000000-0000-0000-0000-000000000010', 'Other tenant version');

insert into public.artwork_assets(
  id, organization_id, artwork_version_id, asset_role, storage_bucket,
  storage_object_path, original_filename, mime_type, byte_size,
  sha256_checksum, metadata
) values
  ('b3000000-0000-0000-0000-000000000001', '23000000-0000-0000-0000-000000000001', 'a3000000-0000-0000-0000-000000000001', 'front', 'artwork-assets', 'org-a/package-1/front.pdf', 'front.pdf', 'application/pdf', 1024, repeat('a', 64), '{"page_count":1,"color_space":"CMYK"}'),
  ('b3000000-0000-0000-0000-000000000002', '23000000-0000-0000-0000-000000000001', 'a3000000-0000-0000-0000-000000000002', 'logo', 'artwork', 'org-a/package-2/logo.png', 'logo.png', 'image/png', 2048, null, '{"width_px":100,"height_px":100}'),
  ('b3000000-0000-0000-0000-000000000003', '23000000-0000-0000-0000-000000000001', 'a3000000-0000-0000-0000-000000000003', 'proof', 'artwork', 'org-a/package-3/proof.webp', 'proof.webp', 'image/webp', 4096, repeat('b', 64), '{}'),
  ('b3000000-0000-0000-0000-000000000004', '23000000-0000-0000-0000-000000000002', 'a3000000-0000-0000-0000-000000000004', 'front', 'artwork', 'org-b/package-4/front.jpg', 'front.jpg', 'image/jpeg', 1024, null, '{}');

update public.artwork_packages
set current_version_id = case id
  when '93000000-0000-0000-0000-000000000001' then 'a3000000-0000-0000-0000-000000000001'::uuid
  when '93000000-0000-0000-0000-000000000002' then 'a3000000-0000-0000-0000-000000000002'::uuid
  when '93000000-0000-0000-0000-000000000003' then 'a3000000-0000-0000-0000-000000000003'::uuid
  when '93000000-0000-0000-0000-000000000004' then 'a3000000-0000-0000-0000-000000000004'::uuid
end;

insert into storage.objects(bucket_id, name, metadata) values (
  'artwork-assets',
  'org-a/package-1/front.pdf',
  '{"size":"1024","mimetype":"application/pdf"}'
);

set local role service_role;
select results_eq(
  $$select storage_bucket,storage_object_path,original_filename from public.resolve_artwork_asset_access('13000000-0000-0000-0000-000000000001','23000000-0000-0000-0000-000000000001','83000000-0000-0000-0000-000000000001','b3000000-0000-0000-0000-000000000001','download')$$,
  $$values ('artwork-assets'::text,'org-a/package-1/front.pdf'::text,'front.pdf'::text)$$,
  'service role can use the authoritative SECURITY DEFINER locator workflow'
);
reset role;

-- Constraint validation.
select throws_ok(
  $$insert into public.artwork_packages(organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id) values('23000000-0000-0000-0000-000000000001','83000000-0000-0000-0000-000000000004','   ',1,now(),'33000000-0000-0000-0000-000000000001')$$,
  '23514', null, 'empty artwork requirement summary is rejected'
);
select throws_ok(
  $$insert into public.artwork_packages(organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id) values('23000000-0000-0000-0000-000000000001','83000000-0000-0000-0000-000000000004','Valid',0,now(),'33000000-0000-0000-0000-000000000001')$$,
  '23514', null, 'artwork required asset count below one is rejected'
);
select throws_ok(
  $$insert into public.artwork_packages(organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id) values('23000000-0000-0000-0000-000000000001','83000000-0000-0000-0000-000000000004','Valid',51,now(),'33000000-0000-0000-0000-000000000001')$$,
  '23514', null, 'artwork required asset count above fifty is rejected'
);
select throws_ok(
  $$insert into public.artwork_versions(organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values('23000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000003',0,'staff_entered','33000000-0000-0000-0000-000000000001')$$,
  '23514', null, 'artwork version number below one is rejected'
);
select throws_ok(
  $$insert into public.artwork_versions(organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values('23000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000003',2,'email','33000000-0000-0000-0000-000000000001')$$,
  '23514', null, 'unsupported artwork submission source is rejected'
);
select throws_ok(
  $$insert into public.artwork_versions(organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id,notes) values('23000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000003',2,'staff_entered','33000000-0000-0000-0000-000000000001','   ')$$,
  '23514', null, 'empty artwork version notes are rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','Front','artwork','invalid/role.png','role.png','image/png',1)$$,
  '23514', null, 'invalid artwork asset role is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','Bad Bucket','invalid/bucket.png','bucket.png','image/png',1)$$,
  '23514', null, 'invalid storage bucket name is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','/absolute/path.png','path.png','image/png',1)$$,
  '23514', null, 'absolute artwork storage path is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','double//path.png','path.png','image/png',1)$$,
  '23514', null, 'double-separator artwork storage path is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','folder/../path.png','path.png','image/png',1)$$,
  '23514', null, 'parent-segment artwork storage path is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','invalid/filename-a.png','folder/file.png','image/png',1)$$,
  '23514', null, 'forward-slash artwork filename is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','invalid/filename-b.png',E'folder\\file.png','image/png',1)$$,
  '23514', null, 'backslash artwork filename is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','invalid/type.txt','type.txt','text/plain',1)$$,
  '23514', null, 'unsupported artwork MIME type is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','invalid/empty.png','empty.png','image/png',0)$$,
  '23514', null, 'empty artwork asset is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','invalid/large.png','large.png','image/png',104857601)$$,
  '23514', null, 'oversized artwork asset is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size,sha256_checksum) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','invalid/checksum.png','checksum.png','image/png',1,repeat('A',64))$$,
  '23514', null, 'malformed artwork checksum is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size,metadata) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','invalid/metadata-array.png','metadata.png','image/png',1,'[]')$$,
  '23514', null, 'non-object artwork metadata is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size,metadata) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','invalid/metadata-key.png','metadata.png','image/png',1,'{"signed_url":"https://example.test/secret"}')$$,
  '23514', null, 'unapproved artwork metadata key is rejected'
);

-- Tenant-safe links and package/version ownership.
select throws_ok(
  $$insert into public.artwork_packages(organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id) values('23000000-0000-0000-0000-000000000001','83000000-0000-0000-0000-000000000005','Cross placement',1,now(),'33000000-0000-0000-0000-000000000001')$$,
  '23503', null, 'cross-organization placement package link is rejected'
);
select throws_ok(
  $$insert into public.artwork_packages(organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id) values('23000000-0000-0000-0000-000000000001','83000000-0000-0000-0000-000000000004','Cross requester',1,now(),'33000000-0000-0000-0000-000000000010')$$,
  '23503', null, 'cross-organization requester package link is rejected'
);
select throws_ok(
  $$insert into public.artwork_packages(organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id) values('23000000-0000-0000-0000-000000000001','83000000-0000-0000-0000-000000000001','Duplicate',1,now(),'33000000-0000-0000-0000-000000000001')$$,
  '23505', null, 'second package for the same organization placement is rejected'
);
select throws_ok(
  $$insert into public.artwork_versions(organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values('23000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000004',10,'staff_entered','33000000-0000-0000-0000-000000000001')$$,
  '23503', null, 'cross-organization package version link is rejected'
);
select throws_ok(
  $$insert into public.artwork_versions(organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values('23000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000003',10,'staff_entered','33000000-0000-0000-0000-000000000010')$$,
  '23503', null, 'cross-organization submitter version link is rejected'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000004','front','artwork','cross/version.png','version.png','image/png',1)$$,
  '23503', null, 'cross-organization version asset link is rejected'
);
select throws_ok(
  $$update public.artwork_packages set current_version_id='a3000000-0000-0000-0000-000000000002' where id='93000000-0000-0000-0000-000000000001'$$,
  '23503', null, 'current version from another package is rejected'
);
select throws_ok(
  $$update public.artwork_packages set current_version_id='a3000000-0000-0000-0000-000000000004' where id='93000000-0000-0000-0000-000000000001'$$,
  '23503', null, 'current version from another organization is rejected'
);
select results_eq(
  $$select current_version_id from public.artwork_packages where id='93000000-0000-0000-0000-000000000001'$$,
  array['a3000000-0000-0000-0000-000000000001'::uuid],
  'failed current-version changes preserve the valid current version'
);

-- Defensive immutability.
select throws_ok(
  $$update public.artwork_versions set notes='Changed' where id='a3000000-0000-0000-0000-000000000001'$$,
  '55000', 'ARTWORK_VERSION_IMMUTABLE',
  'artwork version updates are rejected with a stable error'
);
select throws_ok(
  $$delete from public.artwork_versions where id='a3000000-0000-0000-0000-000000000001'$$,
  '55000', 'ARTWORK_VERSION_IMMUTABLE',
  'artwork version deletes are rejected with a stable error'
);
select throws_ok(
  $$update public.artwork_assets set original_filename='changed.pdf' where id='b3000000-0000-0000-0000-000000000001'$$,
  '55000', 'ARTWORK_ASSET_IMMUTABLE',
  'artwork asset updates are rejected with a stable error'
);
select throws_ok(
  $$delete from public.artwork_assets where id='b3000000-0000-0000-0000-000000000001'$$,
  '55000', 'ARTWORK_ASSET_IMMUTABLE',
  'artwork asset deletes are rejected with a stable error'
);
select lives_ok(
  $$update public.artwork_packages set requirement_summary='Updated package',updated_at='2000-01-01' where id='93000000-0000-0000-0000-000000000003'$$,
  'artwork package metadata remains mutable for future RPC use'
);
select ok(
  (
    select updated_at > '2000-01-01'::timestamptz
    from public.artwork_packages
    where id = '93000000-0000-0000-0000-000000000003'
  ),
  'artwork package updated-at trigger overwrites stale timestamps'
);

-- Authenticated users receive no direct mutation privileges.
set local role authenticated;
set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000001';

select results_eq(
  $$select id,organization_id,artwork_version_id,asset_role,original_filename,mime_type,byte_size,metadata from public.artwork_assets where organization_id='23000000-0000-0000-0000-000000000001' and artwork_version_id='a3000000-0000-0000-0000-000000000001' order by asset_role$$,
  $$values ('b3000000-0000-0000-0000-000000000001'::uuid,'23000000-0000-0000-0000-000000000001'::uuid,'a3000000-0000-0000-0000-000000000001'::uuid,'front'::text,'front.pdf'::text,'application/pdf'::text,1024::bigint,'{"page_count":1,"color_space":"CMYK"}'::jsonb)$$,
  'authorized authenticated query can select every required Artwork presentation column'
);
select throws_ok(
  $$select storage_bucket from public.artwork_assets where id='b3000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot select artwork asset storage bucket'
);
select throws_ok(
  $$select storage_object_path from public.artwork_assets where id='b3000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot select artwork asset storage object path'
);
select throws_ok(
  $$select sha256_checksum from public.artwork_assets where id='b3000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot select artwork asset SHA-256 checksum'
);

select throws_ok(
  $$insert into public.artwork_packages(organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id) values('23000000-0000-0000-0000-000000000001','83000000-0000-0000-0000-000000000004','Direct',1,now(),'33000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'authenticated cannot directly insert artwork packages'
);
select throws_ok(
  $$update public.artwork_packages set requirement_summary='Direct' where id='93000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot directly update artwork packages'
);
select throws_ok(
  $$delete from public.artwork_packages where id='93000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot directly delete artwork packages'
);
select throws_ok(
  $$insert into public.artwork_versions(organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values('23000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000003',2,'staff_entered','33000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'authenticated cannot directly insert artwork versions'
);
select throws_ok(
  $$update public.artwork_versions set notes='Direct' where id='a3000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot directly update artwork versions'
);
select throws_ok(
  $$delete from public.artwork_versions where id='a3000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot directly delete artwork versions'
);
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('23000000-0000-0000-0000-000000000001','a3000000-0000-0000-0000-000000000003','front','artwork','direct/file.png','file.png','image/png',1)$$,
  '42501', null, 'authenticated cannot directly insert artwork assets'
);
select throws_ok(
  $$update public.artwork_assets set original_filename='direct.png' where id='b3000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot directly update artwork assets'
);
select throws_ok(
  $$delete from public.artwork_assets where id='b3000000-0000-0000-0000-000000000001'$$,
  '42501', null, 'authenticated cannot directly delete artwork assets'
);

-- Read-only RLS role matrix across the complete asset-to-placement chain.
select results_eq(
  $$select concat((select count(*) from public.artwork_packages where organization_id='23000000-0000-0000-0000-000000000001'),'|',(select count(*) from public.artwork_versions where organization_id='23000000-0000-0000-0000-000000000001'),'|',(select count(*) from public.artwork_assets where organization_id='23000000-0000-0000-0000-000000000001'))$$,
  array['3|3|3'],
  'owner can select same-organization artwork'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000002';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages),'|',(select count(*) from public.artwork_versions),'|',(select count(*) from public.artwork_assets))$$,
  array['3|3|3'],
  'administrator can select same-organization artwork only'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000003';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages),'|',(select count(*) from public.artwork_versions),'|',(select count(*) from public.artwork_assets))$$,
  array['3|3|3'],
  'sales manager can select same-organization artwork only'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000004';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages),'|',(select count(*) from public.artwork_versions),'|',(select count(*) from public.artwork_assets))$$,
  array['3|3|3'],
  'designer can select same-organization artwork only'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000005';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages),'|',(select count(*) from public.artwork_versions),'|',(select count(*) from public.artwork_assets))$$,
  array['1|1|1'],
  'placement-assigned salesperson can select the linked artwork chain'
);
select results_eq(
  $$select placement_id from public.artwork_packages$$,
  array['83000000-0000-0000-0000-000000000001'::uuid],
  'placement-assigned salesperson sees only their placement package'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000006';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages),'|',(select count(*) from public.artwork_versions),'|',(select count(*) from public.artwork_assets))$$,
  array['1|1|1'],
  'opportunity-assigned salesperson can select the linked artwork chain'
);
select results_eq(
  $$select placement_id from public.artwork_packages$$,
  array['83000000-0000-0000-0000-000000000002'::uuid],
  'opportunity-assigned salesperson sees only their opportunity placement package'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000007';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages),'|',(select count(*) from public.artwork_versions),'|',(select count(*) from public.artwork_assets))$$,
  array['0|0|0'],
  'unassigned salesperson cannot select artwork'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000010';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages where organization_id='23000000-0000-0000-0000-000000000001'),'|',(select count(*) from public.artwork_versions where organization_id='23000000-0000-0000-0000-000000000001'),'|',(select count(*) from public.artwork_assets where organization_id='23000000-0000-0000-0000-000000000001'))$$,
  array['0|0|0'],
  'cross-organization salesperson cannot select artwork'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000008';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages),'|',(select count(*) from public.artwork_versions),'|',(select count(*) from public.artwork_assets))$$,
  array['0|0|0'],
  'finance cannot select artwork'
);

set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000009';
select results_eq(
  $$select concat((select count(*) from public.artwork_packages),'|',(select count(*) from public.artwork_versions),'|',(select count(*) from public.artwork_assets))$$,
  array['0|0|0'],
  'advertiser cannot select artwork'
);

reset role;
update public.profiles
set status = 'archived'
where id = '13000000-0000-0000-0000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub" = '13000000-0000-0000-0000-000000000001';
select results_eq(
  $$select count(*)::bigint from public.artwork_packages$$,
  array[0::bigint],
  'inactive profile cannot select artwork'
);

reset role;
update public.profiles
set status = 'active',
    active_organization_id = '23000000-0000-0000-0000-000000000002'
where id = '13000000-0000-0000-0000-000000000001';
set local role authenticated;
select results_eq(
  $$select count(*)::bigint from public.artwork_packages$$,
  array[0::bigint],
  'profile outside its active organization cannot select artwork'
);

reset role;
update public.profiles
set active_organization_id = '23000000-0000-0000-0000-000000000001'
where id = '13000000-0000-0000-0000-000000000001';
update public.organization_memberships
set status = 'archived'
where id = '33000000-0000-0000-0000-000000000001';
set local role authenticated;
select results_eq(
  $$select count(*)::bigint from public.artwork_packages$$,
  array[0::bigint],
  'inactive membership cannot select artwork'
);

reset role;

select * from finish();
rollback;

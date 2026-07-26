begin;
create extension if not exists pgtap;

select plan(149);

-- Schema and direct-access contract.
select has_table(
  'public',
  'artwork_asset_intakes',
  'trusted artwork asset intake table exists'
);

select columns_are(
  'public',
  'artwork_asset_intakes',
  array[
    'id',
    'organization_id',
    'placement_id',
    'artwork_package_id',
    'created_by_membership_id',
    'status',
    'asset_role',
    'original_filename',
    'expected_mime_type',
    'expected_byte_size',
    'metadata',
    'storage_bucket',
    'storage_object_path',
    'uploaded_mime_type',
    'uploaded_byte_size',
    'created_at',
    'uploaded_at',
    'expires_at',
    'abandoned_at',
    'consumed_by_version_id',
    'consumed_at'
  ],
  'intake columns are exact and non-speculative'
);

select is(
  (
    select jsonb_object_agg(
      attribute.attname,
      pg_catalog.format_type(attribute.atttypid, attribute.atttypmod)
      order by attribute.attnum
    )
    from pg_catalog.pg_attribute as attribute
    where attribute.attrelid = 'public.artwork_asset_intakes'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
  ),
  '{
    "id": "uuid",
    "organization_id": "uuid",
    "placement_id": "uuid",
    "artwork_package_id": "uuid",
    "created_by_membership_id": "uuid",
    "status": "text",
    "asset_role": "text",
    "original_filename": "text",
    "expected_mime_type": "text",
    "expected_byte_size": "bigint",
    "metadata": "jsonb",
    "storage_bucket": "text",
    "storage_object_path": "text",
    "uploaded_mime_type": "text",
    "uploaded_byte_size": "bigint",
    "created_at": "timestamp with time zone",
    "uploaded_at": "timestamp with time zone",
    "expires_at": "timestamp with time zone",
    "abandoned_at": "timestamp with time zone",
    "consumed_by_version_id": "uuid",
    "consumed_at": "timestamp with time zone"
  }'::jsonb,
  'intake column types are exact'
);

select col_is_pk(
  'public',
  'artwork_asset_intakes',
  'id',
  'intake id is the primary key'
);

select is(
  (
    select jsonb_agg(
      jsonb_build_object(
        'name', constraint_record.conname,
        'definition', pg_get_constraintdef(constraint_record.oid)
      )
      order by constraint_record.conname
    )
    from pg_catalog.pg_constraint as constraint_record
    where constraint_record.conrelid =
      'public.artwork_asset_intakes'::regclass
      and constraint_record.contype = 'f'
  ),
  '[
    {
      "name": "artwork_asset_intakes_consumed_version_fk",
      "definition": "FOREIGN KEY (organization_id, consumed_by_version_id, artwork_package_id) REFERENCES artwork_versions(organization_id, id, artwork_package_id)"
    },
    {
      "name": "artwork_asset_intakes_organization_creator_fk",
      "definition": "FOREIGN KEY (organization_id, created_by_membership_id) REFERENCES organization_memberships(organization_id, id)"
    },
    {
      "name": "artwork_asset_intakes_organization_id_fkey",
      "definition": "FOREIGN KEY (organization_id) REFERENCES organizations(id)"
    },
    {
      "name": "artwork_asset_intakes_organization_package_placement_fk",
      "definition": "FOREIGN KEY (organization_id, artwork_package_id, placement_id) REFERENCES artwork_packages(organization_id, id, placement_id)"
    },
    {
      "name": "artwork_asset_intakes_organization_placement_fk",
      "definition": "FOREIGN KEY (organization_id, placement_id) REFERENCES placements(organization_id, id)"
    }
  ]'::jsonb,
  'intake foreign keys enforce organization and placement/package integrity'
);

select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as constraint_record
    where constraint_record.conrelid =
      'public.artwork_asset_intakes'::regclass
      and constraint_record.conname =
        'artwork_asset_intakes_storage_object_key'
      and constraint_record.contype = 'u'
  ),
  'bucket and object path are unique'
);

select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as constraint_record
    where constraint_record.conrelid =
      'public.artwork_asset_intakes'::regclass
      and constraint_record.conname =
        'artwork_asset_intakes_server_path_check'
      and constraint_record.contype = 'c'
  ),
  'server-generated path shape is enforced by a table constraint'
);

select ok(
  (
    select relation.relrowsecurity
    from pg_catalog.pg_class as relation
    where relation.oid = 'public.artwork_asset_intakes'::regclass
  ),
  'intake table has RLS enabled'
);

select policies_are(
  'public',
  'artwork_asset_intakes',
  array[]::text[],
  'intake table exposes no direct row policies'
);

select table_privs_are(
  'public',
  'artwork_asset_intakes',
  'anon',
  array[]::text[],
  'anon has no intake table privileges'
);

select table_privs_are(
  'public',
  'artwork_asset_intakes',
  'authenticated',
  array[]::text[],
  'authenticated has no direct intake table privileges'
);

select table_privs_are(
  'public',
  'artwork_asset_intakes',
  'service_role',
  array[
    'SELECT',
    'INSERT',
    'UPDATE',
    'DELETE',
    'TRUNCATE',
    'REFERENCES',
    'TRIGGER'
  ],
  'service role retains explicit intake DML access'
);

-- Private bucket contract.
select is(
  (
    select bucket.name
    from storage.buckets as bucket
    where bucket.id = 'artwork-assets'
  ),
  'artwork-assets'::text,
  'private artwork asset bucket exists with the expected name'
);

select is(
  (
    select bucket.public
    from storage.buckets as bucket
    where bucket.id = 'artwork-assets'
  ),
  false,
  'artwork asset bucket is private'
);

select is(
  (
    select bucket.file_size_limit
    from storage.buckets as bucket
    where bucket.id = 'artwork-assets'
  ),
  104857600::bigint,
  'bucket file-size limit matches the accepted 100 MiB maximum'
);

select is(
  (
    select to_jsonb(bucket.allowed_mime_types)
    from storage.buckets as bucket
    where bucket.id = 'artwork-assets'
  ),
  to_jsonb(array[
    'image/png',
    'image/jpeg',
    'image/webp',
    'image/svg+xml',
    'application/pdf'
  ]::text[]),
  'bucket MIME allowlist matches the accepted asset contract'
);

-- Reservation RPC contract.
select has_function(
  'public',
  'reserve_artwork_asset_intake',
  array['uuid', 'uuid', 'text', 'text', 'text', 'bigint', 'jsonb'],
  'reservation RPC has the exact overload'
);

select function_returns(
  'public',
  'reserve_artwork_asset_intake',
  array['uuid', 'uuid', 'text', 'text', 'text', 'bigint', 'jsonb'],
  'setof record',
  'reservation RPC returns a record set'
);

select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[8:10]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[8:10])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.reserve_artwork_asset_intake(uuid,uuid,text,text,text,bigint,jsonb)'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'intake_id',
      'storage_bucket',
      'storage_object_path'
    ]::text[]),
    'types',
    to_jsonb(array['uuid', 'text', 'text']::text[])
  ),
  'reservation return columns and types are exact and minimal'
);

select is_definer(
  'public',
  'reserve_artwork_asset_intake',
  array['uuid', 'uuid', 'text', 'text', 'text', 'bigint', 'jsonb'],
  'reservation RPC is security definer'
);

select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.reserve_artwork_asset_intake(uuid,uuid,text,text,text,bigint,jsonb)'::regprocedure
  ),
  array['search_path=""']::text[],
  'reservation RPC has an empty search path'
);

select ok(
  not has_function_privilege(
    'public',
    'public.reserve_artwork_asset_intake(uuid,uuid,text,text,text,bigint,jsonb)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute reservation RPC'
);

select function_privs_are(
  'public',
  'reserve_artwork_asset_intake',
  array['uuid', 'uuid', 'text', 'text', 'text', 'bigint', 'jsonb'],
  'anon',
  array[]::text[],
  'anon cannot execute reservation RPC'
);

select function_privs_are(
  'public',
  'reserve_artwork_asset_intake',
  array['uuid', 'uuid', 'text', 'text', 'text', 'bigint', 'jsonb'],
  'authenticated',
  array['EXECUTE'],
  'authenticated can execute reservation RPC'
);

-- Finalization RPC contract.
select has_function(
  'public',
  'finalize_artwork_asset_intake',
  array['uuid', 'uuid'],
  'finalization RPC has the exact overload'
);

select function_returns(
  'public',
  'finalize_artwork_asset_intake',
  array['uuid', 'uuid'],
  'setof record',
  'finalization RPC returns a record set'
);

select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[3:6]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[3:6])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.finalize_artwork_asset_intake(uuid,uuid)'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'intake_id',
      'status',
      'uploaded_byte_size',
      'uploaded_mime_type'
    ]::text[]),
    'types',
    to_jsonb(array['uuid', 'text', 'bigint', 'text']::text[])
  ),
  'finalization return columns and types are exact and minimal'
);

select is_definer(
  'public',
  'finalize_artwork_asset_intake',
  array['uuid', 'uuid'],
  'finalization RPC is security definer'
);

select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.finalize_artwork_asset_intake(uuid,uuid)'::regprocedure
  ),
  array['search_path=""']::text[],
  'finalization RPC has an empty search path'
);

select ok(
  not has_function_privilege(
    'public',
    'public.finalize_artwork_asset_intake(uuid,uuid)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute finalization RPC'
);

select function_privs_are(
  'public',
  'finalize_artwork_asset_intake',
  array['uuid', 'uuid'],
  'anon',
  array[]::text[],
  'anon cannot execute finalization RPC'
);

select function_privs_are(
  'public',
  'finalize_artwork_asset_intake',
  array['uuid', 'uuid'],
  'authenticated',
  array['EXECUTE'],
  'authenticated can execute finalization RPC'
);

select is_definer(
  'public',
  'can_insert_reserved_artwork_asset',
  array['text', 'text'],
  'storage authorization helper is security definer'
);

select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.can_insert_reserved_artwork_asset(text,text)'::regprocedure
  ),
  array['search_path=""']::text[],
  'storage authorization helper has an empty search path'
);

select policies_are(
  'storage',
  'objects',
  array['artwork_asset_intakes_exact_insert'],
  'storage objects has only the exact-reservation intake policy'
);

select is(
  (
    select jsonb_build_object(
      'command', policy.cmd,
      'roles', to_jsonb(policy.roles),
      'qual', policy.qual,
      'with_check', policy.with_check
    )
    from pg_catalog.pg_policies as policy
    where policy.schemaname = 'storage'
      and policy.tablename = 'objects'
      and policy.policyname = 'artwork_asset_intakes_exact_insert'
  ),
  jsonb_build_object(
    'command', 'INSERT',
    'roles', to_jsonb(array['authenticated']::name[]),
    'qual', null,
    'with_check',
    'can_insert_reserved_artwork_asset(bucket_id, name)'
  ),
  'storage policy is INSERT-only and delegates the exact row check'
);

-- Fixtures.
insert into auth.users(
  id,
  email,
  encrypted_password,
  raw_user_meta_data,
  created_at,
  updated_at
)
select
  ('16000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b5c1-user-' || user_no || '@example.com',
  'x',
  '{}',
  now(),
  now()
from generate_series(1, 15) as user_no;

insert into public.organizations(id, name, status)
values
  ('26000000-0000-0000-0000-000000000001', 'Atlas B5C1', 'active'),
  ('26000000-0000-0000-0000-000000000002', 'Atlas B5C1 Other', 'active'),
  ('26000000-0000-0000-0000-000000000003', 'Atlas B5C1 Archived', 'archived');

insert into public.organization_memberships(
  id,
  organization_id,
  user_id,
  role,
  status
)
values
  ('36000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000002', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('36000000-0000-0000-0000-000000000003', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000003', 'sales_manager', 'active'),
  ('36000000-0000-0000-0000-000000000004', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000004', 'designer', 'active'),
  ('36000000-0000-0000-0000-000000000005', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000005', 'salesperson', 'active'),
  ('36000000-0000-0000-0000-000000000006', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000006', 'salesperson', 'active'),
  ('36000000-0000-0000-0000-000000000007', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000007', 'salesperson', 'active'),
  ('36000000-0000-0000-0000-000000000008', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000008', 'finance', 'active'),
  ('36000000-0000-0000-0000-000000000009', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000009', 'owner', 'archived'),
  ('36000000-0000-0000-0000-000000000010', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000010', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000011', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000011', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000013', '26000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-000000000013', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000014', '26000000-0000-0000-0000-000000000003', '16000000-0000-0000-0000-000000000014', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000015', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000015', 'owner', 'active');

insert into public.profiles(
  id,
  normalized_email,
  active_organization_id,
  status
)
select
  ('16000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b5c1-user-' || user_no || '@example.com',
  case
    when user_no in (11, 13) then
      '26000000-0000-0000-0000-000000000002'::uuid
    when user_no = 14 then
      '26000000-0000-0000-0000-000000000003'::uuid
    else
      '26000000-0000-0000-0000-000000000001'::uuid
  end,
  case
    when user_no = 10 then 'archived'
    else 'active'
  end::public.record_status
from generate_series(1, 15) as user_no;

insert into public.advertisers(
  id,
  organization_id,
  name,
  normalized_name,
  category
)
values
  ('46000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000001', 'B5C1 Advertiser', 'b5c1 advertiser', 'Dental'),
  ('46000000-0000-0000-0000-000000000002', '26000000-0000-0000-0000-000000000002', 'B5C1 Other Advertiser', 'b5c1 other advertiser', 'Retail'),
  ('46000000-0000-0000-0000-000000000003', '26000000-0000-0000-0000-000000000003', 'B5C1 Archived Advertiser', 'b5c1 archived advertiser', 'Retail');

insert into public.campaigns(
  id,
  organization_id,
  name,
  territory,
  product_type,
  currency,
  publication_date,
  sales_deadline,
  artwork_deadline,
  proof_deadline,
  print_deadline,
  mailing_quantity,
  estimated_printing_cost_cents,
  estimated_postage_cost_cents,
  configured_slot_count,
  standard_slot_price_cents,
  category_exclusivity_enabled,
  status
)
values
  ('56000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000001', 'B5C1 Campaign', 'A', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 40, 10000, false, 'selling'),
  ('56000000-0000-0000-0000-000000000002', '26000000-0000-0000-0000-000000000002', 'B5C1 Other Campaign', 'B', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 1, 10000, false, 'selling'),
  ('56000000-0000-0000-0000-000000000003', '26000000-0000-0000-0000-000000000003', 'B5C1 Archived Campaign', 'C', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 1, 10000, false, 'selling');

insert into public.opportunities(
  id,
  organization_id,
  advertiser_id,
  campaign_id,
  assigned_membership_id,
  stage
)
values
  ('76000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000001', '46000000-0000-0000-0000-000000000001', '56000000-0000-0000-0000-000000000001', '36000000-0000-0000-0000-000000000006', 'reserved'),
  ('76000000-0000-0000-0000-000000000002', '26000000-0000-0000-0000-000000000002', '46000000-0000-0000-0000-000000000002', '56000000-0000-0000-0000-000000000002', '36000000-0000-0000-0000-000000000013', 'reserved'),
  ('76000000-0000-0000-0000-000000000003', '26000000-0000-0000-0000-000000000003', '46000000-0000-0000-0000-000000000003', '56000000-0000-0000-0000-000000000003', '36000000-0000-0000-0000-000000000014', 'reserved');

insert into public.campaign_slots(
  id,
  organization_id,
  campaign_id,
  identifier,
  side_or_section,
  status,
  standard_price_cents,
  currency
)
select
  ('66000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '26000000-0000-0000-0000-000000000001',
  '56000000-0000-0000-0000-000000000001',
  'B5C1 Slot ' || case_no,
  'B5C1',
  'reserved',
  10000,
  'USD'
from generate_series(1, 40) as case_no;

insert into public.campaign_slots(
  id,
  organization_id,
  campaign_id,
  identifier,
  side_or_section,
  status,
  standard_price_cents,
  currency
)
values
  ('66000000-0000-0000-0000-000000000098', '26000000-0000-0000-0000-000000000002', '56000000-0000-0000-0000-000000000002', 'B5C1 Other Slot', 'B5C1', 'reserved', 10000, 'USD'),
  ('66000000-0000-0000-0000-000000000099', '26000000-0000-0000-0000-000000000003', '56000000-0000-0000-0000-000000000003', 'B5C1 Archived Slot', 'B5C1', 'reserved', 10000, 'USD');

insert into public.placements(
  id,
  organization_id,
  campaign_id,
  campaign_slot_id,
  advertiser_id,
  opportunity_id,
  assigned_membership_id,
  status,
  sale_price_cents,
  currency,
  category,
  artwork_status
)
select
  ('86000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '26000000-0000-0000-0000-000000000001',
  '56000000-0000-0000-0000-000000000001',
  ('66000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '46000000-0000-0000-0000-000000000001',
  '76000000-0000-0000-0000-000000000001',
  '36000000-0000-0000-0000-000000000005',
  case
    when case_no = 8 then 'canceled'
    else 'reserved'
  end::public.placement_status,
  10000,
  'USD',
  'Dental',
  case
    when case_no = 9 then 'not_requested'
    when case_no in (12, 13) then 'revision_required'
    else 'requested'
  end::public.artwork_status
from generate_series(1, 40) as case_no;

insert into public.placements(
  id,
  organization_id,
  campaign_id,
  campaign_slot_id,
  advertiser_id,
  opportunity_id,
  assigned_membership_id,
  status,
  sale_price_cents,
  currency,
  category,
  artwork_status
)
values
  ('86000000-0000-0000-0000-000000000098', '26000000-0000-0000-0000-000000000002', '56000000-0000-0000-0000-000000000002', '66000000-0000-0000-0000-000000000098', '46000000-0000-0000-0000-000000000002', '76000000-0000-0000-0000-000000000002', '36000000-0000-0000-0000-000000000013', 'reserved', 10000, 'USD', 'Retail', 'requested'),
  ('86000000-0000-0000-0000-000000000099', '26000000-0000-0000-0000-000000000003', '56000000-0000-0000-0000-000000000003', '66000000-0000-0000-0000-000000000099', '46000000-0000-0000-0000-000000000003', '76000000-0000-0000-0000-000000000003', '36000000-0000-0000-0000-000000000014', 'reserved', 10000, 'USD', 'Retail', 'requested');

insert into public.artwork_packages(
  id,
  organization_id,
  placement_id,
  requirement_summary,
  required_asset_count,
  due_at,
  requested_by_membership_id
)
select
  ('96000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '26000000-0000-0000-0000-000000000001',
  ('86000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  'B5C1 requirement ' || case_no,
  1,
  '2028-05-02 12:00:00+00',
  '36000000-0000-0000-0000-000000000001'
from generate_series(1, 40) as case_no
where case_no <> 10;

insert into public.artwork_packages(
  id,
  organization_id,
  placement_id,
  requirement_summary,
  required_asset_count,
  due_at,
  requested_by_membership_id
)
values
  ('96000000-0000-0000-0000-000000000098', '26000000-0000-0000-0000-000000000002', '86000000-0000-0000-0000-000000000098', 'Other requirement', 1, '2028-05-02 12:00:00+00', '36000000-0000-0000-0000-000000000013'),
  ('96000000-0000-0000-0000-000000000099', '26000000-0000-0000-0000-000000000003', '86000000-0000-0000-0000-000000000099', 'Archived requirement', 1, '2028-05-02 12:00:00+00', '36000000-0000-0000-0000-000000000014');

insert into public.artwork_versions(
  id,
  organization_id,
  artwork_package_id,
  version_number,
  submission_source,
  submitted_by_membership_id,
  notes
)
values
  ('a6000000-0000-0000-0000-000000000011', '26000000-0000-0000-0000-000000000001', '96000000-0000-0000-0000-000000000011', 1, 'staff_entered', '36000000-0000-0000-0000-000000000001', 'Inconsistent requested history'),
  ('a6000000-0000-0000-0000-000000000012', '26000000-0000-0000-0000-000000000001', '96000000-0000-0000-0000-000000000012', 1, 'staff_entered', '36000000-0000-0000-0000-000000000001', 'Valid revision history');

update public.artwork_packages
set current_version_id = 'a6000000-0000-0000-0000-000000000012'
where id = '96000000-0000-0000-0000-000000000012';

-- Authentication and authorization denials.
set local role authenticated;

select throws_ok(
  $$select * from public.reserve_artwork_asset_intake(
    '26000000-0000-0000-0000-000000000001',
    '86000000-0000-0000-0000-000000000001',
    'front',
    'artwork.png',
    'image/png',
    1024,
    '{}'::jsonb
  )$$,
  '28000',
  'AUTH_REQUIRED',
  'reservation requires an authenticated subject'
);

create temporary table b5c1_reservation_denials(
  user_id uuid,
  org_id uuid,
  placement_id uuid,
  expected_message text,
  label text
);

insert into b5c1_reservation_denials
values
  ('16000000-0000-0000-0000-000000000010', '26000000-0000-0000-0000-000000000001', '86000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'inactive profile is denied'),
  ('16000000-0000-0000-0000-000000000014', '26000000-0000-0000-0000-000000000003', '86000000-0000-0000-0000-000000000099', 'NOT_AUTHORIZED', 'inactive organization is denied'),
  ('16000000-0000-0000-0000-000000000011', '26000000-0000-0000-0000-000000000001', '86000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'active organization mismatch is denied'),
  ('16000000-0000-0000-0000-000000000009', '26000000-0000-0000-0000-000000000001', '86000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'inactive membership is denied'),
  ('16000000-0000-0000-0000-000000000012', '26000000-0000-0000-0000-000000000001', '86000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'user without organization membership is denied'),
  ('16000000-0000-0000-0000-000000000008', '26000000-0000-0000-0000-000000000001', '86000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'unauthorized finance role is denied'),
  ('16000000-0000-0000-0000-000000000007', '26000000-0000-0000-0000-000000000001', '86000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'unassigned salesperson is denied');

select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select *
      from public.reserve_artwork_asset_intake(
        (select %L::uuid from auth_context),
        %L::uuid,
        'front',
        'artwork.png',
        'image/png',
        1024,
        '{}'::jsonb
      )
    $sql$,
    denial.user_id::text,
    denial.org_id::text,
    denial.placement_id::text
  ),
  '42501',
  denial.expected_message,
  denial.label
)
from b5c1_reservation_denials as denial;

-- Role/assignment eligibility and package-state eligibility.
create temporary table b5c1_reservation_allowed(
  user_id uuid,
  placement_id uuid,
  label text
);

insert into b5c1_reservation_allowed
values
  ('16000000-0000-0000-0000-000000000001', '86000000-0000-0000-0000-000000000001', 'owner may reserve an intake'),
  ('16000000-0000-0000-0000-000000000002', '86000000-0000-0000-0000-000000000002', 'administrator may reserve an intake'),
  ('16000000-0000-0000-0000-000000000003', '86000000-0000-0000-0000-000000000003', 'sales manager may reserve an intake'),
  ('16000000-0000-0000-0000-000000000004', '86000000-0000-0000-0000-000000000004', 'designer may reserve an intake'),
  ('16000000-0000-0000-0000-000000000005', '86000000-0000-0000-0000-000000000005', 'placement-assigned salesperson may reserve an intake'),
  ('16000000-0000-0000-0000-000000000006', '86000000-0000-0000-0000-000000000006', 'linked-opportunity-assigned salesperson may reserve an intake'),
  ('16000000-0000-0000-0000-000000000001', '86000000-0000-0000-0000-000000000012', 'valid revision-required state may reserve an intake');

select lives_ok(
  format(
    $sql$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select *
      from public.reserve_artwork_asset_intake(
        (select '26000000-0000-0000-0000-000000000001'::uuid from auth_context),
        %L::uuid,
        'front',
        'eligible.png',
        'image/png',
        1024,
        '{}'::jsonb
      )
    $sql$,
    allowed.user_id::text,
    allowed.placement_id::text
  ),
  allowed.label
)
from b5c1_reservation_allowed as allowed;

create temporary table b5c1_eligibility_denials(
  placement_id uuid,
  expected_message text,
  label text
);

insert into b5c1_eligibility_denials
values
  ('86000000-0000-0000-0000-000000000008', 'PLACEMENT_CANCELED', 'canceled placement is denied'),
  ('86000000-0000-0000-0000-000000000009', 'ARTWORK_VERSION_STATE_CONFLICT', 'wrong artwork status is denied'),
  ('86000000-0000-0000-0000-000000000010', 'ARTWORK_VERSION_STATE_CONFLICT', 'missing artwork package is denied'),
  ('86000000-0000-0000-0000-000000000011', 'ARTWORK_VERSION_STATE_CONFLICT', 'inconsistent requested state is denied'),
  ('86000000-0000-0000-0000-000000000013', 'ARTWORK_VERSION_STATE_CONFLICT', 'inconsistent revision state is denied');

select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '16000000-0000-0000-0000-000000000001',
          true
        )
      )
      select *
      from public.reserve_artwork_asset_intake(
        (select '26000000-0000-0000-0000-000000000001'::uuid from auth_context),
        %L::uuid,
        'front',
        'ineligible.png',
        'image/png',
        1024,
        '{}'::jsonb
      )
    $sql$,
    denial.placement_id::text
  ),
  '55000',
  denial.expected_message,
  denial.label
)
from b5c1_eligibility_denials as denial;

-- Reservation validation and opaque return values.
create temporary table b5c1_valid_reservation(
  intake_id uuid,
  storage_bucket text,
  storage_object_path text
);
grant select, insert on b5c1_valid_reservation to authenticated;

select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

insert into b5c1_valid_reservation
select *
from public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  '86000000-0000-0000-0000-000000000014',
  'front_panel',
  'Client Final Artwork.png',
  'image/png',
  1024,
  '{"width_px":1200,"height_px":600,"color_space":"  CMYK  "}'::jsonb
);

select is(
  (select storage_bucket from b5c1_valid_reservation),
  'artwork-assets'::text,
  'valid reservation returns the exact private bucket'
);

select is(
  (select storage_object_path from b5c1_valid_reservation),
  (
    select
      'organizations/26000000-0000-0000-0000-000000000001/artwork-intakes/'
      || intake_id::text
    from b5c1_valid_reservation
  ),
  'reservation returns the deterministic server-generated opaque path'
);

select ok(
  position(
    'Client Final Artwork.png'
    in (select storage_object_path from b5c1_valid_reservation)
  ) = 0,
  'original filename is not embedded in the object path'
);

reset role;

select is(
  (
    select intake.metadata->>'color_space'
    from public.artwork_asset_intakes as intake
    join b5c1_valid_reservation as result
      on result.intake_id = intake.id
  ),
  'CMYK'::text,
  'accepted metadata normalization matches version recording'
);

create temporary table b5c1_validation_snapshot(row_count bigint);
insert into b5c1_validation_snapshot
select count(*) from public.artwork_asset_intakes;

create temporary table b5c1_invalid_inputs(
  asset_role text,
  original_filename text,
  mime_type text,
  byte_size bigint,
  metadata jsonb,
  label text
);
grant select on b5c1_invalid_inputs to authenticated;

insert into b5c1_invalid_inputs
values
  ('Front', 'artwork.png', 'image/png', 1024, '{}'::jsonb, 'invalid asset role is denied'),
  ('front', 'folder/artwork.png', 'image/png', 1024, '{}'::jsonb, 'path-bearing original filename is denied'),
  ('front', 'artwork.txt', 'text/plain', 1024, '{}'::jsonb, 'invalid MIME type is denied'),
  ('front', 'empty.png', 'image/png', 0, '{}'::jsonb, 'zero byte size is denied'),
  ('front', 'large.png', 'image/png', 104857601, '{}'::jsonb, 'oversized byte size is denied'),
  ('front', 'array.png', 'image/png', 1024, '[]'::jsonb, 'non-object metadata is denied'),
  ('front', 'secret.png', 'image/png', 1024, '{"signed_url":"secret"}'::jsonb, 'arbitrary metadata keys are denied'),
  ('front', 'width.png', 'image/png', 1024, '{"width_px":100001}'::jsonb, 'out-of-range pixel metadata is denied'),
  ('front', 'pages.pdf', 'application/pdf', 1024, '{"page_count":1.5}'::jsonb, 'fractional page metadata is denied'),
  ('front', 'color.png', 'image/png', 1024, '{"color_space":"   "}'::jsonb, 'blank normalized color space is denied');

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

select throws_ok(
  format(
    $sql$
      select *
      from public.reserve_artwork_asset_intake(
        '26000000-0000-0000-0000-000000000001',
        '86000000-0000-0000-0000-000000000015',
        %L,
        %L,
        %L,
        %s,
        %L::jsonb
      )
    $sql$,
    invalid.asset_role,
    invalid.original_filename,
    invalid.mime_type,
    invalid.byte_size,
    invalid.metadata::text
  ),
  '22023',
  'ARTWORK_INTAKE_INVALID',
  invalid.label
)
from b5c1_invalid_inputs as invalid;

reset role;

select is(
  (select count(*) from public.artwork_asset_intakes),
  (select row_count from b5c1_validation_snapshot),
  'invalid reservations create no intake rows'
);

select is(
  (
    select count(distinct intake.storage_object_path)
    from public.artwork_asset_intakes as intake
  ),
  (
    select count(*)
    from public.artwork_asset_intakes as intake
  ),
  'all generated intake object paths are unique'
);

-- Reserve focused policy/finalization cases.
reset role;

create temporary table b5c1_cases(
  label text primary key,
  intake_id uuid,
  storage_bucket text,
  storage_object_path text
);
grant select, insert on b5c1_cases to authenticated;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

insert into b5c1_cases
select 'storage_exact', reservation.*
from public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  '86000000-0000-0000-0000-000000000016',
  'front', 'storage-exact.png', 'image/png', 1024, '{}'::jsonb
) as reservation;

insert into b5c1_cases
select 'storage_uploaded', reservation.*
from public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  '86000000-0000-0000-0000-000000000017',
  'front', 'storage-uploaded.png', 'image/png', 1024, '{}'::jsonb
) as reservation;

insert into b5c1_cases
select 'storage_consumed', reservation.*
from public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  '86000000-0000-0000-0000-000000000018',
  'front', 'storage-consumed.png', 'image/png', 1024, '{}'::jsonb
) as reservation;

insert into b5c1_cases
select case_data.label, reservation.*
from (
  values
    ('final_success', '86000000-0000-0000-0000-000000000019'::uuid),
    ('final_missing', '86000000-0000-0000-0000-000000000020'::uuid),
    ('final_wrong_path', '86000000-0000-0000-0000-000000000021'::uuid),
    ('final_size', '86000000-0000-0000-0000-000000000022'::uuid),
    ('final_mime', '86000000-0000-0000-0000-000000000023'::uuid),
    ('final_other_member', '86000000-0000-0000-0000-000000000024'::uuid),
    ('final_canceled', '86000000-0000-0000-0000-000000000025'::uuid),
    ('final_stale', '86000000-0000-0000-0000-000000000026'::uuid),
    ('final_repeat', '86000000-0000-0000-0000-000000000027'::uuid)
) as case_data(label, placement_id)
cross join lateral public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  case_data.placement_id,
  'front',
  case_data.label || '.png',
  'image/png',
  1024,
  '{}'::jsonb
) as reservation;

reset role;

insert into public.artwork_versions(
  id,
  organization_id,
  artwork_package_id,
  version_number,
  submission_source,
  submitted_by_membership_id
)
values (
  'a6000000-0000-0000-0000-000000000018',
  '26000000-0000-0000-0000-000000000001',
  '96000000-0000-0000-0000-000000000018',
  1,
  'staff_entered',
  '36000000-0000-0000-0000-000000000001'
);
update public.artwork_packages
set current_version_id = 'a6000000-0000-0000-0000-000000000018'
where id = '96000000-0000-0000-0000-000000000018';
update public.placements
set artwork_status = 'received'
where id = '86000000-0000-0000-0000-000000000018';

update public.artwork_asset_intakes as intake
set
  status = 'uploaded',
  uploaded_mime_type = 'image/png',
  uploaded_byte_size = 1024,
  uploaded_at = now()
from b5c1_cases as test_case
where test_case.label = 'storage_uploaded'
  and intake.id = test_case.intake_id;

update public.artwork_asset_intakes as intake
set
  status = 'consumed',
  uploaded_mime_type = 'image/png',
  uploaded_byte_size = 1024,
  uploaded_at = now(),
  consumed_by_version_id =
    'a6000000-0000-0000-0000-000000000018',
  consumed_at = now()
from b5c1_cases as test_case
where test_case.label = 'storage_consumed'
  and intake.id = test_case.intake_id;

-- Actual storage.objects RLS behavior.
set local role authenticated;

select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '16000000-0000-0000-0000-000000000015',
          true
        )
      )
      insert into storage.objects(bucket_id, name, metadata)
      select %L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb
      from auth_context
    $sql$,
    test_case.storage_bucket,
    test_case.storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'another same-organization member cannot use the reservation'
)
from b5c1_cases as test_case
where test_case.label = 'storage_exact';

select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '16000000-0000-0000-0000-000000000013',
          true
        )
      )
      insert into storage.objects(bucket_id, name, metadata)
      select %L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb
      from auth_context
    $sql$,
    test_case.storage_bucket,
    test_case.storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'another organization cannot use the reservation'
)
from b5c1_cases as test_case
where test_case.label = 'storage_exact';

select throws_ok(
  $$with auth_context as (
      select set_config(
        'request.jwt.claim.sub',
        '16000000-0000-0000-0000-000000000001',
        true
      )
    )
    insert into storage.objects(bucket_id, name, metadata)
    select
      'artwork-assets',
      'organizations/26000000-0000-0000-0000-000000000001/artwork-intakes/arbitrary',
      '{"size":1024,"mimetype":"image/png"}'::jsonb
    from auth_context$$,
  '42501',
  'new row violates row-level security policy for table "objects"',
  'arbitrary path under the same organization prefix is denied'
);

select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '16000000-0000-0000-0000-000000000001',
          true
        )
      )
      insert into storage.objects(bucket_id, name, metadata)
      select 'not-artwork-assets', %L, '{"size":1024,"mimetype":"image/png"}'::jsonb
      from auth_context
    $sql$,
    test_case.storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'a different bucket is denied'
)
from b5c1_cases as test_case
where test_case.label = 'storage_exact';

select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '16000000-0000-0000-0000-000000000001',
          true
        )
      )
      insert into storage.objects(bucket_id, name, metadata)
      select %L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb
      from auth_context
    $sql$,
    test_case.storage_bucket,
    test_case.storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'already-uploaded intake cannot authorize another insert'
)
from b5c1_cases as test_case
where test_case.label = 'storage_uploaded';

select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '16000000-0000-0000-0000-000000000001',
          true
        )
      )
      insert into storage.objects(bucket_id, name, metadata)
      select %L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb
      from auth_context
    $sql$,
    test_case.storage_bucket,
    test_case.storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'consumed intake cannot authorize another insert'
)
from b5c1_cases as test_case
where test_case.label = 'storage_consumed';

select lives_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '16000000-0000-0000-0000-000000000001',
          true
        )
      )
      insert into storage.objects(bucket_id, name, metadata)
      select %L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb
      from auth_context
    $sql$,
    test_case.storage_bucket,
    test_case.storage_object_path
  ),
  'reservation creator can insert the exact reserved object'
)
from b5c1_cases as test_case
where test_case.label = 'storage_exact';

select is(
  (
    select count(*)
    from storage.objects
    where bucket_id = 'artwork-assets'
  ),
  0::bigint,
  'authenticated SELECT and object listing expose no rows'
);

with target as (
  select storage_bucket, storage_object_path
  from b5c1_cases
  where label = 'storage_exact'
),
changed as (
    update storage.objects as object
    set metadata = '{"size":2048,"mimetype":"image/png"}'::jsonb
    from target
    where object.bucket_id = target.storage_bucket
      and object.name = target.storage_object_path
    returning 1
)
select is(
  (select count(*) from changed),
  0::bigint,
  'authenticated UPDATE cannot see or mutate the reserved object'
);

select throws_ok(
  $$delete from storage.objects
    where bucket_id = 'artwork-assets'$$,
  '42501',
  'Direct deletion from storage tables is not allowed. Use the Storage API instead.',
  'authenticated DELETE cannot see or remove the reserved object'
);

select throws_ok(
  format(
    $sql$
      insert into storage.objects(bucket_id, name, metadata)
      values (%L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb)
      on conflict (bucket_id, name)
      do update set metadata = excluded.metadata
    $sql$,
    test_case.storage_bucket,
    test_case.storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'authenticated upsert/overwrite is denied'
)
from b5c1_cases as test_case
where test_case.label = 'storage_exact';

reset role;

select is(
  (
    select object.metadata->>'size'
    from storage.objects as object
    join b5c1_cases as test_case
      on test_case.storage_bucket = object.bucket_id
      and test_case.storage_object_path = object.name
    where test_case.label = 'storage_exact'
  ),
  '1024'::text,
  'denied storage mutations leave the exact object unchanged'
);

-- Trusted storage metadata fixtures for finalization.
insert into storage.objects(bucket_id, name, metadata)
select
  test_case.storage_bucket,
  test_case.storage_object_path,
  case test_case.label
    when 'final_size' then
      '{"size":2048,"mimetype":"image/png"}'::jsonb
    when 'final_mime' then
      '{"size":1024,"mimetype":"image/jpeg"}'::jsonb
    when 'final_success' then
      '{"size":"1024","mimetype":" IMAGE/PNG "}'::jsonb
    else
      '{"size":1024,"mimetype":"image/png"}'::jsonb
  end
from b5c1_cases as test_case
where test_case.label in (
  'final_success',
  'final_size',
  'final_mime',
  'final_other_member',
  'final_canceled',
  'final_stale',
  'final_repeat'
);

insert into storage.objects(bucket_id, name, metadata)
select
  test_case.storage_bucket,
  test_case.storage_object_path || '-wrong',
  '{"size":1024,"mimetype":"image/png"}'::jsonb
from b5c1_cases as test_case
where test_case.label = 'final_wrong_path';

update public.placements
set status = 'canceled'
where id = '86000000-0000-0000-0000-000000000025';

update public.placements
set artwork_status = 'received'
where id = '86000000-0000-0000-0000-000000000026';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

select results_eq(
  format(
    $sql$
      select
        result.intake_id,
        result.status,
        result.uploaded_byte_size,
        result.uploaded_mime_type
      from public.finalize_artwork_asset_intake(
        '26000000-0000-0000-0000-000000000001',
        %L
      ) as result
    $sql$,
    test_case.intake_id
  ),
  format(
    $sql$
      values (
        %L::uuid,
        'uploaded'::text,
        1024::bigint,
        'image/png'::text
      )
    $sql$,
    test_case.intake_id
  ),
  'creator finalizes from trusted normalized size and MIME metadata'
)
from b5c1_cases as test_case
where test_case.label = 'final_success';

reset role;

select is(
  (
    select jsonb_build_object(
      'status', intake.status,
      'size', intake.uploaded_byte_size,
      'mime', intake.uploaded_mime_type,
      'timestamped', intake.uploaded_at is not null
    )
    from public.artwork_asset_intakes as intake
    join b5c1_cases as test_case on test_case.intake_id = intake.id
    where test_case.label = 'final_success'
  ),
  '{"status":"uploaded","size":1024,"mime":"image/png","timestamped":true}'::jsonb,
  'finalization copies trusted metadata and timestamps the intake'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    test_case.intake_id
  ),
  '55000',
  'ARTWORK_UPLOAD_NOT_FOUND',
  'missing exact storage object is denied'
)
from b5c1_cases as test_case
where test_case.label = 'final_missing';

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    test_case.intake_id
  ),
  '55000',
  'ARTWORK_UPLOAD_NOT_FOUND',
  'object at a wrong path does not satisfy the reservation'
)
from b5c1_cases as test_case
where test_case.label = 'final_wrong_path';

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    test_case.intake_id
  ),
  '55000',
  'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'trusted byte-size mismatch is denied'
)
from b5c1_cases as test_case
where test_case.label = 'final_size';

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    test_case.intake_id
  ),
  '55000',
  'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'trusted MIME mismatch is denied'
)
from b5c1_cases as test_case
where test_case.label = 'final_mime';

select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000015',
  true
);

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    test_case.intake_id
  ),
  '42501',
  'NOT_AUTHORIZED',
  'another same-organization membership cannot finalize'
)
from b5c1_cases as test_case
where test_case.label = 'final_other_member';

select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000013',
  true
);

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000002',
      %L
    )$$,
    test_case.intake_id
  ),
  '22023',
  'ARTWORK_INTAKE_NOT_FOUND',
  'foreign-organization intake is indistinguishable from not found'
)
from b5c1_cases as test_case
where test_case.label = 'final_other_member';

select throws_ok(
  $$select * from public.finalize_artwork_asset_intake(
    '26000000-0000-0000-0000-000000000002',
    'ffffffff-ffff-ffff-ffff-ffffffffffff'
  )$$,
  '22023',
  'ARTWORK_INTAKE_NOT_FOUND',
  'nonexistent intake has the same safe foreign-intake response'
);

select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    test_case.intake_id
  ),
  '55000',
  'PLACEMENT_CANCELED',
  'canceled placement context is safely denied at finalization'
)
from b5c1_cases as test_case
where test_case.label = 'final_canceled';

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    test_case.intake_id
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'stale artwork workflow context is safely denied at finalization'
)
from b5c1_cases as test_case
where test_case.label = 'final_stale';

select lives_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    test_case.intake_id
  ),
  'first finalization succeeds for repeated-finalization case'
)
from b5c1_cases as test_case
where test_case.label = 'final_repeat';

select results_eq(
  format(
    $sql$
      select
        result.intake_id,
        result.status,
        result.uploaded_byte_size,
        result.uploaded_mime_type
      from public.finalize_artwork_asset_intake(
        '26000000-0000-0000-0000-000000000001',
        %L
      ) as result
    $sql$,
    test_case.intake_id
  ),
  format(
    $sql$
      values (
        %L::uuid,
        'uploaded'::text,
        1024::bigint,
        'image/png'::text
      )
    $sql$,
    test_case.intake_id
  ),
  'the exact creator can safely verify an already-finalized intake'
)
from b5c1_cases as test_case
where test_case.label = 'final_repeat';

-- Dedicated proof that intake reservation/finalization has no Phase C effects.
reset role;

create temporary table b5c1_non_effect_snapshot as
select
  (select count(*) from public.artwork_versions) as version_count,
  (select count(*) from public.artwork_assets) as asset_count,
  (
    select artwork_status
    from public.placements
    where id = '86000000-0000-0000-0000-000000000028'
  ) as artwork_status,
  (
    select count(*)
    from public.audit_events
    where event_type in (
      'placement.artwork_status_changed',
      'artwork.version_recorded',
      'artwork.receipt_completed'
    )
  ) as version_audit_count;

create temporary table b5c1_non_effect_result(
  intake_id uuid,
  storage_bucket text,
  storage_object_path text
);
grant select, insert on b5c1_non_effect_result to authenticated;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

insert into b5c1_non_effect_result
select *
from public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  '86000000-0000-0000-0000-000000000028',
  'front',
  'non-effect.png',
  'image/png',
  1024,
  '{}'::jsonb
);

reset role;

insert into storage.objects(bucket_id, name, metadata)
select
  storage_bucket,
  storage_object_path,
  '{"size":1024,"mimetype":"image/png"}'::jsonb
from b5c1_non_effect_result;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

select lives_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    result.intake_id
  ),
  'dedicated non-effect intake finalizes successfully'
)
from b5c1_non_effect_result as result;

reset role;

select is(
  (select count(*) from public.artwork_versions),
  (select version_count from b5c1_non_effect_snapshot),
  'reservation and finalization create no artwork versions'
);

select is(
  (select count(*) from public.artwork_assets),
  (select asset_count from b5c1_non_effect_snapshot),
  'reservation and finalization create no artwork assets'
);

select is(
  (
    select artwork_status
    from public.placements
    where id = '86000000-0000-0000-0000-000000000028'
  ),
  (select artwork_status from b5c1_non_effect_snapshot),
  'reservation and finalization do not transition placement status'
);

select is(
  (
    select count(*)
    from public.audit_events
    where event_type in (
      'placement.artwork_status_changed',
      'artwork.version_recorded',
      'artwork.receipt_completed'
    )
  ),
  (select version_audit_count from b5c1_non_effect_snapshot),
  'reservation and finalization create no version-recording audit events'
);

-- Continued role authorization must hold after reservation.
create temporary table b5c1_revoked_role_result(
  intake_id uuid,
  storage_bucket text,
  storage_object_path text
);
grant select, insert on b5c1_revoked_role_result to authenticated;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000004',
  true
);

insert into b5c1_revoked_role_result
select *
from public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  '86000000-0000-0000-0000-000000000029',
  'front',
  'revoked-role.png',
  'image/png',
  1024,
  '{}'::jsonb
);

reset role;

update public.organization_memberships
set role = 'finance'
where id = '36000000-0000-0000-0000-000000000004';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000004',
  true
);

select throws_ok(
  format(
    $sql$
      insert into storage.objects(bucket_id, name, metadata)
      values (%L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb)
    $sql$,
    result.storage_bucket,
    result.storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'a creator whose role became unauthorized cannot upload'
)
from b5c1_revoked_role_result as result;

reset role;

insert into storage.objects(bucket_id, name, metadata)
select
  result.storage_bucket,
  result.storage_object_path,
  '{"size":1024,"mimetype":"image/png"}'::jsonb
from b5c1_revoked_role_result as result
where not exists (
  select 1
  from storage.objects as object
  where object.bucket_id = result.storage_bucket
    and object.name = result.storage_object_path
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000004',
  true
);

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    result.intake_id
  ),
  '42501',
  'NOT_AUTHORIZED',
  'a creator whose role became unauthorized cannot finalize'
)
from b5c1_revoked_role_result as result;

reset role;

select is(
  (
    select jsonb_build_object(
      'status', intake.status,
      'mime', intake.uploaded_mime_type,
      'size', intake.uploaded_byte_size,
      'uploaded_at', intake.uploaded_at
    )
    from public.artwork_asset_intakes as intake
    join b5c1_revoked_role_result as result
      on result.intake_id = intake.id
  ),
  '{
    "status": "reserved",
    "mime": null,
    "size": null,
    "uploaded_at": null
  }'::jsonb,
  'revoked-role denial leaves the intake reserved and unfinalized'
);

create temporary table b5c1_revoked_assignment_result(
  intake_id uuid,
  storage_bucket text,
  storage_object_path text
);
grant select, insert on b5c1_revoked_assignment_result to authenticated;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000005',
  true
);

insert into b5c1_revoked_assignment_result
select *
from public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  '86000000-0000-0000-0000-000000000030',
  'front',
  'revoked-assignment.png',
  'image/png',
  1024,
  '{}'::jsonb
);

reset role;

update public.placements
set assigned_membership_id =
  '36000000-0000-0000-0000-000000000007'
where id = '86000000-0000-0000-0000-000000000030';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000005',
  true
);

select throws_ok(
  format(
    $sql$
      insert into storage.objects(bucket_id, name, metadata)
      values (%L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb)
    $sql$,
    result.storage_bucket,
    result.storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'an unassigned reservation creator cannot upload'
)
from b5c1_revoked_assignment_result as result;

reset role;

insert into storage.objects(bucket_id, name, metadata)
select
  result.storage_bucket,
  result.storage_object_path,
  '{"size":1024,"mimetype":"image/png"}'::jsonb
from b5c1_revoked_assignment_result as result;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000005',
  true
);

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001',
      %L
    )$$,
    result.intake_id
  ),
  '42501',
  'NOT_AUTHORIZED',
  'an unassigned reservation creator cannot finalize'
)
from b5c1_revoked_assignment_result as result;

reset role;

select is(
  (
    select jsonb_build_object(
      'status', intake.status,
      'mime', intake.uploaded_mime_type,
      'size', intake.uploaded_byte_size,
      'uploaded_at', intake.uploaded_at
    )
    from public.artwork_asset_intakes as intake
    join b5c1_revoked_assignment_result as result
      on result.intake_id = intake.id
  ),
  '{
    "status": "reserved",
    "mime": null,
    "size": null,
    "uploaded_at": null
  }'::jsonb,
  'revoked-assignment denial leaves the intake reserved and unfinalized'
);

-- B5C2A expiration, abandonment, and active-reservation lifecycle.
select has_column(
  'public',
  'artwork_asset_intakes',
  'expires_at',
  'intakes have an expiration timestamp'
);

select col_not_null(
  'public',
  'artwork_asset_intakes',
  'expires_at',
  'intake expiration is required'
);

select has_column(
  'public',
  'artwork_asset_intakes',
  'abandoned_at',
  'intakes have an abandonment timestamp'
);

select ok(
  (
    select position(
      'abandoned'
      in pg_get_constraintdef(constraint_record.oid)
    ) > 0
    from pg_catalog.pg_constraint as constraint_record
    where constraint_record.conrelid =
      'public.artwork_asset_intakes'::regclass
      and constraint_record.conname =
        'artwork_asset_intakes_status_check'
  ),
  'allowed intake states include abandoned'
);

select ok(
  (
    select
      position('status = ''reserved''' in definition) > 0
      and position('uploaded_mime_type IS NULL' in definition) > 0
      and position('uploaded_byte_size IS NULL' in definition) > 0
      and position('uploaded_at IS NULL' in definition) > 0
      and position('abandoned_at IS NULL' in definition) > 0
    from (
      select pg_get_constraintdef(constraint_record.oid) as definition
      from pg_catalog.pg_constraint as constraint_record
      where constraint_record.conrelid =
        'public.artwork_asset_intakes'::regclass
        and constraint_record.conname =
          'artwork_asset_intakes_upload_state_check'
    ) as lifecycle
  ),
  'reserved state requires null upload and abandonment metadata'
);

select ok(
  (
    select
      position('status = ''abandoned''' in definition) > 0
      and position('abandoned_at IS NOT NULL' in definition) > 0
    from (
      select pg_get_constraintdef(constraint_record.oid) as definition
      from pg_catalog.pg_constraint as constraint_record
      where constraint_record.conrelid =
        'public.artwork_asset_intakes'::regclass
        and constraint_record.conname =
          'artwork_asset_intakes_upload_state_check'
    ) as lifecycle
  ),
  'abandoned state requires only its abandonment timestamp'
);

select ok(
  (
    select
      position('uploaded' in definition) > 0
      and position('consumed' in definition) > 0
      and position('uploaded_mime_type = expected_mime_type' in definition) > 0
      and position('uploaded_byte_size = expected_byte_size' in definition) > 0
    from (
      select pg_get_constraintdef(constraint_record.oid) as definition
      from pg_catalog.pg_constraint as constraint_record
      where constraint_record.conrelid =
        'public.artwork_asset_intakes'::regclass
        and constraint_record.conname =
          'artwork_asset_intakes_upload_state_check'
    ) as lifecycle
  ),
  'uploaded and consumed state consistency remains enforced'
);

select is(
  (
    select count(*)
    from public.artwork_asset_intakes as intake
    where
      (
        intake.status = 'reserved'
        and (
          intake.uploaded_mime_type is not null
          or intake.uploaded_byte_size is not null
          or intake.uploaded_at is not null
          or intake.abandoned_at is not null
        )
      )
      or (
        intake.status in ('uploaded', 'consumed')
        and (
          intake.uploaded_mime_type is null
          or intake.uploaded_byte_size is null
          or intake.uploaded_at is null
          or intake.abandoned_at is not null
        )
      )
      or (
        intake.status = 'abandoned'
        and (
          intake.uploaded_mime_type is not null
          or intake.uploaded_byte_size is not null
          or intake.uploaded_at is not null
          or intake.abandoned_at is null
        )
      )
  ),
  0::bigint,
  'all existing intake rows satisfy the expanded lifecycle'
);

select has_function(
  'public',
  'abandon_artwork_asset_intake',
  array['uuid', 'uuid'],
  'abandonment RPC has the exact overload'
);

select function_returns(
  'public',
  'abandon_artwork_asset_intake',
  array['uuid', 'uuid'],
  'setof record',
  'abandonment RPC returns a record set'
);

select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[3:4]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[3:4])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.abandon_artwork_asset_intake(uuid,uuid)'::regprocedure
  ),
  jsonb_build_object(
    'names', to_jsonb(array['intake_id', 'status']::text[]),
    'types', to_jsonb(array['uuid', 'text']::text[])
  ),
  'abandonment return columns are exact and minimal'
);

select is_definer(
  'public',
  'abandon_artwork_asset_intake',
  array['uuid', 'uuid'],
  'abandonment RPC is security definer'
);

select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.abandon_artwork_asset_intake(uuid,uuid)'::regprocedure
  ),
  array['search_path=""']::text[],
  'abandonment RPC has an empty search path'
);

select ok(
  not has_function_privilege(
    'public',
    'public.abandon_artwork_asset_intake(uuid,uuid)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute abandonment RPC'
);

select function_privs_are(
  'public',
  'abandon_artwork_asset_intake',
  array['uuid', 'uuid'],
  'anon',
  array[]::text[],
  'anon cannot execute abandonment RPC'
);

select function_privs_are(
  'public',
  'abandon_artwork_asset_intake',
  array['uuid', 'uuid'],
  'authenticated',
  array['EXECUTE'],
  'authenticated can execute abandonment RPC'
);

select ok(
  (
    select
      intake.expires_at - intake.created_at
        between interval '23 hours 59 minutes'
        and interval '24 hours 1 minute'
    from public.artwork_asset_intakes as intake
    join b5c1_valid_reservation as result
      on result.intake_id = intake.id
  ),
  'new reservations expire approximately 24 hours after creation'
);

create temporary table b5c2a_cap_cases(
  intake_id uuid,
  storage_bucket text,
  storage_object_path text
);
grant select, insert on b5c2a_cap_cases to authenticated;

insert into public.artwork_versions(
  id,
  organization_id,
  artwork_package_id,
  version_number,
  submission_source,
  submitted_by_membership_id
)
values (
  'a6000000-0000-0000-0000-000000000031',
  '26000000-0000-0000-0000-000000000001',
  '96000000-0000-0000-0000-000000000031',
  1,
  'staff_entered',
  '36000000-0000-0000-0000-000000000001'
);
update public.artwork_packages
set current_version_id = 'a6000000-0000-0000-0000-000000000031'
where id = '96000000-0000-0000-0000-000000000031';
update public.placements
set artwork_status = 'revision_required'
where id = '86000000-0000-0000-0000-000000000031';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

insert into b5c2a_cap_cases
select reservation.*
from generate_series(1, 50) as sequence_no
cross join lateral public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  '86000000-0000-0000-0000-000000000031',
  'asset_' || sequence_no::text,
  'cap-' || sequence_no::text || '.png',
  'image/png',
  1024,
  '{}'::jsonb
) as reservation;

select is(
  (select count(*) from b5c2a_cap_cases),
  50::bigint,
  '50 active non-expired reservations are allowed'
);

select throws_ok(
  $$select * from public.reserve_artwork_asset_intake(
    '26000000-0000-0000-0000-000000000001',
    '86000000-0000-0000-0000-000000000031',
    'asset_51',
    'cap-51.png',
    'image/png',
    1024,
    '{}'::jsonb
  )$$,
  '54000',
  'ARTWORK_INTAKE_LIMIT_REACHED',
  'the 51st active reservation is denied with the exact cap error'
);

reset role;

select is(
  (
    select count(*)
    from public.artwork_asset_intakes
    where placement_id =
      '86000000-0000-0000-0000-000000000031'
  ),
  50::bigint,
  'cap denial creates no partial intake row'
);

with ranked as (
  select
    intake_id,
    row_number() over (order by intake_id) as row_number
  from b5c2a_cap_cases
)
update public.artwork_asset_intakes as intake
set
  status = case
    when ranked.row_number = 2 then 'abandoned'
    when ranked.row_number = 3 then 'uploaded'
    when ranked.row_number = 4 then 'consumed'
    else intake.status
  end,
  expires_at = case
    when ranked.row_number = 1 then now() - interval '1 minute'
    else intake.expires_at
  end,
  uploaded_mime_type = case
    when ranked.row_number in (3, 4) then intake.expected_mime_type
    else null
  end,
  uploaded_byte_size = case
    when ranked.row_number in (3, 4) then intake.expected_byte_size
    else null
  end,
  uploaded_at = case
    when ranked.row_number in (3, 4) then now()
    else null
  end,
  abandoned_at = case
    when ranked.row_number = 2 then now()
    else null
  end,
  consumed_by_version_id = case
    when ranked.row_number = 4 then
      'a6000000-0000-0000-0000-000000000031'::uuid
    else null
  end,
  consumed_at = case
    when ranked.row_number = 4 then now()
    else null
  end
from ranked
where intake.id = ranked.intake_id
  and ranked.row_number between 1 and 4;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

select lives_ok(
  $$select * from public.reserve_artwork_asset_intake(
    '26000000-0000-0000-0000-000000000001',
    '86000000-0000-0000-0000-000000000031',
    'expired_replacement', 'expired-replacement.png',
    'image/png', 1024, '{}'::jsonb
  )$$,
  'an expired reserved intake does not count toward the cap'
);

select lives_ok(
  $$select * from public.reserve_artwork_asset_intake(
    '26000000-0000-0000-0000-000000000001',
    '86000000-0000-0000-0000-000000000031',
    'abandoned_replacement', 'abandoned-replacement.png',
    'image/png', 1024, '{}'::jsonb
  )$$,
  'an abandoned intake does not count toward the cap'
);

select lives_ok(
  $$select * from public.reserve_artwork_asset_intake(
    '26000000-0000-0000-0000-000000000001',
    '86000000-0000-0000-0000-000000000031',
    'uploaded_replacement', 'uploaded-replacement.png',
    'image/png', 1024, '{}'::jsonb
  )$$,
  'an uploaded intake does not count toward the cap'
);

select lives_ok(
  $$select * from public.reserve_artwork_asset_intake(
    '26000000-0000-0000-0000-000000000001',
    '86000000-0000-0000-0000-000000000031',
    'consumed_replacement', 'consumed-replacement.png',
    'image/png', 1024, '{}'::jsonb
  )$$,
  'a consumed intake does not count toward the cap'
);

reset role;

select is(
  (
    select count(*)
    from public.artwork_asset_intakes
    where placement_id =
      '86000000-0000-0000-0000-000000000031'
      and created_by_membership_id =
        '36000000-0000-0000-0000-000000000001'
      and status = 'reserved'
      and expires_at > now()
  ),
  50::bigint,
  'replacement reservations restore the active cap to 50'
);

select is(
  (
    select count(*)
    from public.artwork_asset_intakes
    where placement_id =
      '86000000-0000-0000-0000-000000000031'
  ),
  54::bigint,
  'non-counting lifecycle states remain preserved beside active reservations'
);

create temporary table b5c2a_lifecycle_cases(
  label text primary key,
  intake_id uuid,
  storage_bucket text,
  storage_object_path text
);
grant select, insert on b5c2a_lifecycle_cases to authenticated;

insert into public.artwork_versions(
  id,
  organization_id,
  artwork_package_id,
  version_number,
  submission_source,
  submitted_by_membership_id
)
values (
  'a6000000-0000-0000-0000-000000000037',
  '26000000-0000-0000-0000-000000000001',
  '96000000-0000-0000-0000-000000000037',
  1,
  'staff_entered',
  '36000000-0000-0000-0000-000000000001'
);
update public.artwork_packages
set current_version_id = 'a6000000-0000-0000-0000-000000000037'
where id = '96000000-0000-0000-0000-000000000037';
update public.placements
set artwork_status = 'revision_required'
where id = '86000000-0000-0000-0000-000000000037';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

insert into b5c2a_lifecycle_cases
select case_data.label, reservation.*
from (
  values
    ('expired', '86000000-0000-0000-0000-000000000032'::uuid),
    ('abandoned', '86000000-0000-0000-0000-000000000033'::uuid),
    ('abandon_success', '86000000-0000-0000-0000-000000000034'::uuid),
    ('other_member', '86000000-0000-0000-0000-000000000035'::uuid),
    ('uploaded', '86000000-0000-0000-0000-000000000036'::uuid),
    ('consumed', '86000000-0000-0000-0000-000000000037'::uuid)
) as case_data(label, placement_id)
cross join lateral public.reserve_artwork_asset_intake(
  '26000000-0000-0000-0000-000000000001',
  case_data.placement_id,
  'front',
  case_data.label || '.png',
  'image/png',
  1024,
  '{}'::jsonb
) as reservation;

reset role;

update public.artwork_asset_intakes as intake
set expires_at = now() - interval '1 minute'
from b5c2a_lifecycle_cases as test_case
where test_case.label = 'expired'
  and intake.id = test_case.intake_id;

update public.artwork_asset_intakes as intake
set status = 'abandoned', abandoned_at = now()
from b5c2a_lifecycle_cases as test_case
where test_case.label = 'abandoned'
  and intake.id = test_case.intake_id;

update public.artwork_asset_intakes as intake
set
  status = test_case.label,
  uploaded_mime_type = intake.expected_mime_type,
  uploaded_byte_size = intake.expected_byte_size,
  uploaded_at = now(),
  consumed_by_version_id = case
    when test_case.label = 'consumed' then
      'a6000000-0000-0000-0000-000000000037'::uuid
    else null
  end,
  consumed_at = case
    when test_case.label = 'consumed' then now()
    else null
  end
from b5c2a_lifecycle_cases as test_case
where test_case.label in ('uploaded', 'consumed')
  and intake.id = test_case.intake_id;

create temporary table b5c2a_abandon_snapshot as
select
  (
    select artwork_status
    from public.placements
    where id = '86000000-0000-0000-0000-000000000034'
  ) as artwork_status,
  (select count(*) from public.artwork_versions) as version_count,
  (select count(*) from public.artwork_assets) as asset_count,
  (select count(*) from public.audit_events) as audit_count;

insert into storage.objects(bucket_id, name, metadata)
select
  storage_bucket,
  storage_object_path,
  '{"size":1024,"mimetype":"image/png"}'::jsonb
from b5c2a_lifecycle_cases
where label = 'abandon_success';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

select throws_ok(
  format(
    $$insert into storage.objects(bucket_id, name, metadata)
      values (%L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb)$$,
    storage_bucket,
    storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'expired reservation denies Storage INSERT'
)
from b5c2a_lifecycle_cases
where label = 'expired';

select throws_ok(
  format(
    $$insert into storage.objects(bucket_id, name, metadata)
      values (%L, %L, '{"size":1024,"mimetype":"image/png"}'::jsonb)$$,
    storage_bucket,
    storage_object_path
  ),
  '42501',
  'new row violates row-level security policy for table "objects"',
  'abandoned reservation denies Storage INSERT'
)
from b5c2a_lifecycle_cases
where label = 'abandoned';

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001', %L
    )$$,
    intake_id
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'expired reservation cannot be finalized'
)
from b5c2a_lifecycle_cases
where label = 'expired';

select throws_ok(
  format(
    $$select * from public.finalize_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001', %L
    )$$,
    intake_id
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'abandoned reservation cannot be finalized'
)
from b5c2a_lifecycle_cases
where label = 'abandoned';

select results_eq(
  format(
    $$select * from public.abandon_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001', %L
    )$$,
    intake_id
  ),
  format($$values (%L::uuid, 'abandoned'::text)$$, intake_id),
  'exact creator can abandon a reserved intake'
)
from b5c2a_lifecycle_cases
where label = 'abandon_success';

reset role;

select is(
  (
    select jsonb_build_object(
      'status', intake.status,
      'abandoned', intake.abandoned_at is not null,
      'mime', intake.uploaded_mime_type,
      'size', intake.uploaded_byte_size,
      'uploaded', intake.uploaded_at
    )
    from public.artwork_asset_intakes as intake
    join b5c2a_lifecycle_cases as test_case
      on test_case.intake_id = intake.id
    where test_case.label = 'abandon_success'
  ),
  '{
    "status": "abandoned",
    "abandoned": true,
    "mime": null,
    "size": null,
    "uploaded": null
  }'::jsonb,
  'successful abandonment records only its lifecycle timestamp'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000015',
  true
);

select throws_ok(
  format(
    $$select * from public.abandon_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001', %L
    )$$,
    intake_id
  ),
  '42501',
  'NOT_AUTHORIZED',
  'another same-organization membership cannot abandon'
)
from b5c2a_lifecycle_cases
where label = 'other_member';

select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000013',
  true
);

select throws_ok(
  format(
    $$select * from public.abandon_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000002', %L
    )$$,
    intake_id
  ),
  '22023',
  'ARTWORK_INTAKE_NOT_FOUND',
  'foreign-organization intake is hidden from abandonment'
)
from b5c2a_lifecycle_cases
where label = 'other_member';

select throws_ok(
  $$select * from public.abandon_artwork_asset_intake(
    '26000000-0000-0000-0000-000000000002',
    'ffffffff-ffff-ffff-ffff-ffffffffffff'
  )$$,
  '22023',
  'ARTWORK_INTAKE_NOT_FOUND',
  'nonexistent and foreign intake abandonment responses match'
);

select set_config(
  'request.jwt.claim.sub',
  '16000000-0000-0000-0000-000000000001',
  true
);

select throws_ok(
  format(
    $$select * from public.abandon_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001', %L
    )$$,
    intake_id
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'repeated abandonment is denied'
)
from b5c2a_lifecycle_cases
where label = 'abandon_success';

select throws_ok(
  format(
    $$select * from public.abandon_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001', %L
    )$$,
    intake_id
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'uploaded intake cannot be abandoned'
)
from b5c2a_lifecycle_cases
where label = 'uploaded';

select throws_ok(
  format(
    $$select * from public.abandon_artwork_asset_intake(
      '26000000-0000-0000-0000-000000000001', %L
    )$$,
    intake_id
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'consumed intake cannot be abandoned'
)
from b5c2a_lifecycle_cases
where label = 'consumed';

reset role;

select is(
  (
    select count(*)
    from storage.objects as object
    join b5c2a_lifecycle_cases as test_case
      on test_case.storage_bucket = object.bucket_id
      and test_case.storage_object_path = object.name
    where test_case.label = 'abandon_success'
  ),
  1::bigint,
  'abandonment does not delete the private Storage object'
);

select is(
  (
    select artwork_status
    from public.placements
    where id = '86000000-0000-0000-0000-000000000034'
  ),
  (select artwork_status from b5c2a_abandon_snapshot),
  'abandonment does not mutate artwork workflow state'
);

select is(
  jsonb_build_object(
    'versions', (select count(*) from public.artwork_versions),
    'assets', (select count(*) from public.artwork_assets),
    'audit', (select count(*) from public.audit_events)
  ),
  (
    select jsonb_build_object(
      'versions', version_count,
      'assets', asset_count,
      'audit', audit_count
    )
    from b5c2a_abandon_snapshot
  ),
  'abandonment creates no version, asset, or audit writes'
);

select * from finish();
rollback;

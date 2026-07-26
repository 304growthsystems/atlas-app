begin;
create extension if not exists pgtap;

select plan(124);

select has_function(
  'public',
  'record_placement_artwork_version',
  array['uuid', 'uuid', 'text', 'text', 'jsonb'],
  'artwork version recording RPC exists'
);
select function_returns(
  'public',
  'record_placement_artwork_version',
  array['uuid', 'uuid', 'text', 'text', 'jsonb'],
  'setof record',
  'artwork version recording RPC returns an authoritative record'
);
select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[6:12]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[6:12])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.record_placement_artwork_version(uuid,uuid,text,text,jsonb)'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'artwork_package_id',
      'artwork_version_id',
      'version_number',
      'current_version_id',
      'placement_id',
      'artwork_status',
      'asset_count'
    ]::text[]),
    'types',
    to_jsonb(array[
      'uuid',
      'uuid',
      'integer',
      'uuid',
      'uuid',
      'artwork_status',
      'integer'
    ]::text[])
  ),
  'artwork version recording RPC return columns and types are exact'
);
select is_definer(
  'public',
  'record_placement_artwork_version',
  array['uuid', 'uuid', 'text', 'text', 'jsonb'],
  'artwork version recording RPC is security definer'
);
select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.record_placement_artwork_version(uuid,uuid,text,text,jsonb)'::regprocedure
  ),
  array['search_path=""']::text[],
  'artwork version recording RPC has an empty search path'
);
select ok(
  not has_function_privilege(
    'public',
    'public.record_placement_artwork_version(uuid,uuid,text,text,jsonb)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute artwork version recording RPC'
);
select function_privs_are(
  'public',
  'record_placement_artwork_version',
  array['uuid', 'uuid', 'text', 'text', 'jsonb'],
  'anon',
  array[]::text[],
  'anon cannot execute artwork version recording RPC'
);
select function_privs_are(
  'public',
  'record_placement_artwork_version',
  array['uuid', 'uuid', 'text', 'text', 'jsonb'],
  'authenticated',
  array[]::text[],
  'authenticated cannot bypass trusted intake consumption'
);

insert into auth.users(
  id,
  email,
  encrypted_password,
  raw_user_meta_data,
  created_at,
  updated_at
)
select
  ('15000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b3-user-' || user_no || '@example.com',
  'x',
  '{}',
  now(),
  now()
from generate_series(1, 14) as user_no;

insert into public.organizations(id, name, status)
values
  ('25000000-0000-0000-0000-000000000001', 'Atlas B3', 'active'),
  ('25000000-0000-0000-0000-000000000002', 'Atlas B3 Other', 'active'),
  ('25000000-0000-0000-0000-000000000003', 'Atlas B3 Inactive', 'archived');

insert into public.organization_memberships(
  id,
  organization_id,
  user_id,
  role,
  status
)
values
  ('35000000-0000-0000-0000-000000000001', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('35000000-0000-0000-0000-000000000002', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('35000000-0000-0000-0000-000000000003', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000003', 'sales_manager', 'active'),
  ('35000000-0000-0000-0000-000000000004', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000004', 'designer', 'active'),
  ('35000000-0000-0000-0000-000000000005', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000005', 'salesperson', 'active'),
  ('35000000-0000-0000-0000-000000000006', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000006', 'salesperson', 'active'),
  ('35000000-0000-0000-0000-000000000007', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000007', 'salesperson', 'active'),
  ('35000000-0000-0000-0000-000000000008', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000008', 'finance', 'active'),
  ('35000000-0000-0000-0000-000000000009', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000009', 'advertiser', 'active'),
  ('35000000-0000-0000-0000-000000000010', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000010', 'owner', 'archived'),
  ('35000000-0000-0000-0000-000000000011', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000011', 'owner', 'active'),
  ('35000000-0000-0000-0000-000000000012', '25000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000012', 'owner', 'active'),
  ('35000000-0000-0000-0000-000000000013', '25000000-0000-0000-0000-000000000002', '15000000-0000-0000-0000-000000000013', 'salesperson', 'active'),
  ('35000000-0000-0000-0000-000000000014', '25000000-0000-0000-0000-000000000003', '15000000-0000-0000-0000-000000000014', 'owner', 'active');

insert into public.profiles(
  id,
  normalized_email,
  active_organization_id,
  status
)
select
  ('15000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b3-user-' || user_no || '@example.com',
  case
    when user_no in (12, 13) then
      '25000000-0000-0000-0000-000000000002'::uuid
    when user_no = 14 then
      '25000000-0000-0000-0000-000000000003'::uuid
    else
      '25000000-0000-0000-0000-000000000001'::uuid
  end,
  case when user_no = 11 then 'archived' else 'active' end::public.record_status
from generate_series(1, 14) as user_no;

insert into public.advertisers(
  id,
  organization_id,
  name,
  normalized_name,
  category
)
values
  ('45000000-0000-0000-0000-000000000001', '25000000-0000-0000-0000-000000000001', 'B3 Advertiser', 'b3 advertiser', 'Dental'),
  ('45000000-0000-0000-0000-000000000002', '25000000-0000-0000-0000-000000000002', 'B3 Other Advertiser', 'b3 other advertiser', 'Retail'),
  ('45000000-0000-0000-0000-000000000003', '25000000-0000-0000-0000-000000000003', 'B3 Inactive Advertiser', 'b3 inactive advertiser', 'Retail');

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
  ('55000000-0000-0000-0000-000000000001', '25000000-0000-0000-0000-000000000001', 'B3 Campaign', 'A', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 60, 10000, false, 'selling'),
  ('55000000-0000-0000-0000-000000000002', '25000000-0000-0000-0000-000000000002', 'B3 Other Campaign', 'B', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 1, 10000, false, 'selling'),
  ('55000000-0000-0000-0000-000000000003', '25000000-0000-0000-0000-000000000003', 'B3 Inactive Campaign', 'C', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 1, 10000, false, 'selling');

insert into public.opportunities(
  id,
  organization_id,
  advertiser_id,
  campaign_id,
  assigned_membership_id,
  stage
)
values
  ('75000000-0000-0000-0000-000000000001', '25000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000001', '55000000-0000-0000-0000-000000000001', '35000000-0000-0000-0000-000000000006', 'reserved'),
  ('75000000-0000-0000-0000-000000000002', '25000000-0000-0000-0000-000000000002', '45000000-0000-0000-0000-000000000002', '55000000-0000-0000-0000-000000000002', '35000000-0000-0000-0000-000000000013', 'reserved'),
  ('75000000-0000-0000-0000-000000000003', '25000000-0000-0000-0000-000000000003', '45000000-0000-0000-0000-000000000003', '55000000-0000-0000-0000-000000000003', '35000000-0000-0000-0000-000000000014', 'reserved');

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
  ('65000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '25000000-0000-0000-0000-000000000001',
  '55000000-0000-0000-0000-000000000001',
  'B3 Slot ' || case_no,
  'B3',
  'reserved',
  10000,
  'USD'
from generate_series(1, 60) as case_no;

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
  ('65000000-0000-0000-0000-000000000098', '25000000-0000-0000-0000-000000000002', '55000000-0000-0000-0000-000000000002', 'B3 Other Slot', 'B3', 'reserved', 10000, 'USD'),
  ('65000000-0000-0000-0000-000000000099', '25000000-0000-0000-0000-000000000003', '55000000-0000-0000-0000-000000000003', 'B3 Inactive Slot', 'B3', 'reserved', 10000, 'USD');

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
  ('85000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '25000000-0000-0000-0000-000000000001',
  '55000000-0000-0000-0000-000000000001',
  ('65000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '45000000-0000-0000-0000-000000000001',
  '75000000-0000-0000-0000-000000000001',
  '35000000-0000-0000-0000-000000000005',
  case when case_no = 19 then 'canceled' else 'reserved' end::public.placement_status,
  10000,
  'USD',
  'Dental',
  case
    when case_no in (15, 20) then 'not_requested'
    when case_no = 17 then 'revision_required'
    when case_no = 21 then 'received'
    when case_no = 22 then 'approved'
    when case_no = 23 then 'print_ready'
    else 'requested'
  end::public.artwork_status
from generate_series(1, 60) as case_no;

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
  ('85000000-0000-0000-0000-000000000098', '25000000-0000-0000-0000-000000000002', '55000000-0000-0000-0000-000000000002', '65000000-0000-0000-0000-000000000098', '45000000-0000-0000-0000-000000000002', '75000000-0000-0000-0000-000000000002', '35000000-0000-0000-0000-000000000013', 'reserved', 10000, 'USD', 'Retail', 'requested'),
  ('85000000-0000-0000-0000-000000000099', '25000000-0000-0000-0000-000000000003', '55000000-0000-0000-0000-000000000003', '65000000-0000-0000-0000-000000000099', '45000000-0000-0000-0000-000000000003', '75000000-0000-0000-0000-000000000003', '35000000-0000-0000-0000-000000000014', 'reserved', 10000, 'USD', 'Retail', 'requested');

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
  ('95000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '25000000-0000-0000-0000-000000000001',
  ('85000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  'B3 requirement ' || case_no,
  case when case_no in (1, 24) then 2 else 1 end,
  '2028-05-02 12:00:00+00',
  '35000000-0000-0000-0000-000000000001'
from generate_series(1, 60) as case_no
where case_no <> 18;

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
  ('95000000-0000-0000-0000-000000000098', '25000000-0000-0000-0000-000000000002', '85000000-0000-0000-0000-000000000098', 'Other tenant requirement', 1, '2028-05-02 12:00:00+00', '35000000-0000-0000-0000-000000000013'),
  ('95000000-0000-0000-0000-000000000099', '25000000-0000-0000-0000-000000000003', '85000000-0000-0000-0000-000000000099', 'Inactive tenant requirement', 1, '2028-05-02 12:00:00+00', '35000000-0000-0000-0000-000000000014');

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
  ('a5000000-0000-0000-0000-000000000016', '25000000-0000-0000-0000-000000000001', '95000000-0000-0000-0000-000000000016', 1, 'staff_entered', '35000000-0000-0000-0000-000000000001', 'Existing requested version'),
  ('a5000000-0000-0000-0000-000000000017', '25000000-0000-0000-0000-000000000001', '95000000-0000-0000-0000-000000000017', 1, 'staff_entered', '35000000-0000-0000-0000-000000000001', 'Existing revision version'),
  ('a5000000-0000-0000-0000-000000000026', '25000000-0000-0000-0000-000000000001', '95000000-0000-0000-0000-000000000026', 1, 'staff_entered', '35000000-0000-0000-0000-000000000001', 'Historical requested version'),
  ('a5000000-0000-0000-0000-000000000027', '25000000-0000-0000-0000-000000000001', '95000000-0000-0000-0000-000000000027', 1, 'staff_entered', '35000000-0000-0000-0000-000000000001', 'Current requested version'),
  ('a5000000-0000-0000-0000-000000000098', '25000000-0000-0000-0000-000000000002', '95000000-0000-0000-0000-000000000098', 1, 'staff_entered', '35000000-0000-0000-0000-000000000013', 'Other organization version');

insert into public.artwork_assets(
  id,
  organization_id,
  artwork_version_id,
  asset_role,
  storage_bucket,
  storage_object_path,
  original_filename,
  mime_type,
  byte_size
)
values
  ('b5000000-0000-0000-0000-000000000016', '25000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000016', 'front', 'artwork', 'existing/requested.png', 'requested.png', 'image/png', 100),
  ('b5000000-0000-0000-0000-000000000017', '25000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000017', 'front', 'artwork', 'existing/revision.png', 'revision.png', 'image/png', 100),
  ('b5000000-0000-0000-0000-000000000026', '25000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000026', 'front', 'artwork', 'existing/historical.png', 'historical.png', 'image/png', 100),
  ('b5000000-0000-0000-0000-000000000027', '25000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000027', 'front', 'artwork', 'existing/current.png', 'current.png', 'image/png', 100),
  ('b5000000-0000-0000-0000-000000000098', '25000000-0000-0000-0000-000000000002', 'a5000000-0000-0000-0000-000000000098', 'front', 'artwork', 'existing/other.png', 'other.png', 'image/png', 100);

update public.artwork_packages
set current_version_id = case placement_id
  when '85000000-0000-0000-0000-000000000016' then
    'a5000000-0000-0000-0000-000000000016'::uuid
  when '85000000-0000-0000-0000-000000000017' then
    'a5000000-0000-0000-0000-000000000017'::uuid
  when '85000000-0000-0000-0000-000000000027' then
    'a5000000-0000-0000-0000-000000000027'::uuid
end
where placement_id in (
  '85000000-0000-0000-0000-000000000016',
  '85000000-0000-0000-0000-000000000017',
  '85000000-0000-0000-0000-000000000027'
);

update public.placements
set artwork_status = 'revision_required'
where id = '85000000-0000-0000-0000-000000000028';

create function pg_temp.b3_valid_asset(p_path text)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'asset_role', 'front',
    'storage_bucket', 'artwork',
    'storage_object_path', p_path,
    'original_filename', 'artwork.png',
    'mime_type', 'image/png',
    'byte_size', 1024
  )
$$;

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000001',
    'advertiser_supplied',
    'Valid authorized submission',
    jsonb_build_array(pg_temp.b3_valid_asset('direct/denied.png'))
  )$$,
  '42501',
  'permission denied for function record_placement_artwork_version',
  'authenticated execution is denied before recorder business rules run'
);
reset role;
reset "request.jwt.claim.sub";

-- Exercise the recorder as the internal implementation primitive it now is.
-- This exact-overload grant is test-transaction-local and is rolled back with
-- the fixtures.
grant execute on function public.record_placement_artwork_version(
  uuid,
  uuid,
  text,
  text,
  jsonb
) to authenticated;

select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000026',
    'staff_entered',
    null,
    jsonb_build_array(pg_temp.b3_valid_asset('auth/required.png'))
  )$$,
  '28000',
  'AUTH_REQUIRED',
  'artwork version recording requires authentication'
);

create temporary table b3_first_result(
  artwork_package_id uuid,
  artwork_version_id uuid,
  version_number integer,
  current_version_id uuid,
  placement_id uuid,
  artwork_status public.artwork_status,
  asset_count integer
);
grant select, insert on b3_first_result to authenticated;

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';

insert into b3_first_result
select *
from public.record_placement_artwork_version(
  '25000000-0000-0000-0000-000000000001',
  '85000000-0000-0000-0000-000000000001',
  'advertiser_supplied',
  '  First complete submission  ',
  jsonb_build_array(
    jsonb_build_object(
      'asset_role', 'front',
      'storage_bucket', 'artwork',
      'storage_object_path', 'placement-1/front.png',
      'original_filename', 'front.png',
      'mime_type', 'image/png',
      'byte_size', 2048,
      'sha256_checksum', repeat('a', 64),
      'metadata', jsonb_build_object(
        'width_px', '1e3'::jsonb,
        'height_px', '800.0'::jsonb,
        'page_count', '2.0'::jsonb,
        'color_space', E'\tRGB\t'
      )
    ),
    jsonb_build_object(
      'asset_role', 'back',
      'storage_bucket', 'artwork',
      'storage_object_path', 'placement-1/back.pdf',
      'original_filename', 'back.pdf',
      'mime_type', 'application/pdf',
      'byte_size', 4096,
      'sha256_checksum', null,
      'metadata', null
    )
  )
);
reset role;

select results_eq(
  $$select
      artwork_package_id,
      artwork_version_id = current_version_id,
      version_number,
      placement_id,
      artwork_status,
      asset_count
    from b3_first_result$$,
  $$values (
    '95000000-0000-0000-0000-000000000001'::uuid,
    true,
    1,
    '85000000-0000-0000-0000-000000000001'::uuid,
    'received'::public.artwork_status,
    2
  )$$,
  'first submission returns the authoritative package, version, status, and asset count'
);
select results_eq(
  $$select
      version.version_number,
      version.submission_source,
      version.submitted_by_membership_id,
      version.notes,
      version.submitted_at is not null
    from public.artwork_versions as version
    where version.artwork_package_id =
      '95000000-0000-0000-0000-000000000001'$$,
  $$values (
    1,
    'advertiser_supplied'::text,
    '35000000-0000-0000-0000-000000000001'::uuid,
    'First complete submission'::text,
    true
  )$$,
  'first version stores sequential number, source, active membership, trimmed notes, and timestamp'
);
select is(
  (
    select count(*)
    from public.artwork_versions
    where artwork_package_id =
      '95000000-0000-0000-0000-000000000001'
  ),
  1::bigint,
  'first submission inserts exactly one immutable version'
);
select results_eq(
  $$select
      asset_role,
      storage_bucket,
      storage_object_path,
      original_filename,
      mime_type,
      byte_size,
      sha256_checksum,
      metadata
    from public.artwork_assets
    where artwork_version_id =
      (select artwork_version_id from b3_first_result)
    order by asset_role$$,
  $$values
    (
      'back'::text,
      'artwork'::text,
      'placement-1/back.pdf'::text,
      'back.pdf'::text,
      'application/pdf'::text,
      4096::bigint,
      null::text,
      '{}'::jsonb
    ),
    (
      'front'::text,
      'artwork'::text,
      'placement-1/front.png'::text,
      'front.png'::text,
      'image/png'::text,
      2048::bigint,
      repeat('a', 64),
      '{"width_px":1000,"height_px":800,"page_count":2,"color_space":"RGB"}'::jsonb
    )
  $$,
  'all validated assets are inserted and optional nulls normalize safely'
);
select results_eq(
  $$select
      package.current_version_id,
      placement.artwork_status
    from public.artwork_packages as package
    join public.placements as placement
      on placement.id = package.placement_id
      and placement.organization_id = package.organization_id
    where package.id = '95000000-0000-0000-0000-000000000001'$$,
  $$select
      artwork_version_id,
      'received'::public.artwork_status
    from b3_first_result$$,
  'first version becomes current and placement moves requested to received'
);
select is(
  (
    select count(*)
    from public.audit_events
    where organization_id = '25000000-0000-0000-0000-000000000001'
      and (
        entity_id = '85000000-0000-0000-0000-000000000001'
        or entity_id = (select artwork_version_id from b3_first_result)
      )
  ),
  3::bigint,
  'first receipt creates exactly the three required audit events'
);
select results_eq(
  $$select
      event_type,
      organization_id,
      actor_user_id,
      entity_type,
      entity_id
    from public.audit_events
    where event_type = 'artwork.version_recorded'
      and entity_id = (select artwork_version_id from b3_first_result)$$,
  $$select
      'artwork.version_recorded'::text,
      '25000000-0000-0000-0000-000000000001'::uuid,
      '15000000-0000-0000-0000-000000000001'::uuid,
      'artwork_version'::text,
      artwork_version_id
    from b3_first_result$$,
  'version audit top-level organization, actor, entity type, and version ID are exact'
);
select results_eq(
  $$select
      event_type,
      organization_id,
      actor_user_id,
      entity_type,
      entity_id
    from public.audit_events
    where event_type = 'artwork.receipt_completed'
      and entity_id = '85000000-0000-0000-0000-000000000001'$$,
  $$values (
    'artwork.receipt_completed'::text,
    '25000000-0000-0000-0000-000000000001'::uuid,
    '15000000-0000-0000-0000-000000000001'::uuid,
    'placement'::text,
    '85000000-0000-0000-0000-000000000001'::uuid
  )$$,
  'receipt audit top-level organization, actor, entity type, and placement ID are exact'
);
select set_eq(
  $$select key
    from public.audit_events as audit,
      lateral jsonb_object_keys(audit.details) as key
    where audit.event_type = 'placement.artwork_status_changed'
      and audit.entity_id = '85000000-0000-0000-0000-000000000001'
      and audit.details->>'old_artwork_status' = 'requested'$$,
  $$values ('campaign_id'), ('old_artwork_status'), ('new_artwork_status')$$,
  'receipt placement-status audit details keys are exact'
);
select set_eq(
  $$select key
    from public.audit_events as audit,
      lateral jsonb_object_keys(audit.details) as key
    where audit.event_type = 'artwork.version_recorded'
      and audit.entity_id = (select artwork_version_id from b3_first_result)$$,
  $$values
    ('artwork_package_id'),
    ('placement_id'),
    ('version_number'),
    ('asset_count'),
    ('submission_source'),
    ('became_current')$$,
  'version-recorded audit details keys are exact'
);
select set_eq(
  $$select key
    from public.audit_events as audit,
      lateral jsonb_object_keys(audit.details) as key
    where audit.event_type = 'artwork.receipt_completed'
      and audit.entity_id = '85000000-0000-0000-0000-000000000001'$$,
  $$values
    ('artwork_package_id'),
    ('artwork_version_id'),
    ('version_number'),
    ('old_artwork_status'),
    ('new_artwork_status')$$,
  'receipt-completed audit details keys are exact'
);
select is(
  (
    select details
    from public.audit_events
    where event_type = 'placement.artwork_status_changed'
      and entity_id = '85000000-0000-0000-0000-000000000001'
      and details->>'old_artwork_status' = 'requested'
  ),
  jsonb_build_object(
    'campaign_id', '55000000-0000-0000-0000-000000000001'::uuid,
    'old_artwork_status', 'requested'::public.artwork_status,
    'new_artwork_status', 'received'::public.artwork_status
  ),
  'receipt placement-status audit details values are exact'
);
select is(
  (
    select details
    from public.audit_events
    where event_type = 'artwork.version_recorded'
      and entity_id = (select artwork_version_id from b3_first_result)
  ),
  (
    select jsonb_build_object(
      'artwork_package_id', artwork_package_id,
      'placement_id', placement_id,
      'version_number', 1,
      'asset_count', 2,
      'submission_source', 'advertiser_supplied',
      'became_current', true
    )
    from b3_first_result
  ),
  'version-recorded audit details values and JSON boolean are exact'
);
select is(
  (
    select details
    from public.audit_events
    where event_type = 'artwork.receipt_completed'
      and entity_id = '85000000-0000-0000-0000-000000000001'
  ),
  (
    select jsonb_build_object(
      'artwork_package_id', artwork_package_id,
      'artwork_version_id', artwork_version_id,
      'version_number', 1,
      'old_artwork_status', 'requested'::public.artwork_status,
      'new_artwork_status', 'received'::public.artwork_status
    )
    from b3_first_result
  ),
  'receipt-completed audit details values are exact'
);
select ok(
  not exists (
    select 1
    from public.audit_events
    where (
      entity_id = '85000000-0000-0000-0000-000000000001'
      or entity_id = (select artwork_version_id from b3_first_result)
    )
      and details::text ~
        '(front\.png|back\.pdf|placement-1/|aaaaaaaaaaaaaaaa|First complete submission)'
  ),
  'receipt audits contain no filenames, storage paths, checksums, or notes'
);

create temporary table b3_version_one_snapshot as
select
  to_jsonb(version) as version_row,
  (
    select jsonb_agg(to_jsonb(asset) order by asset.id)
    from public.artwork_assets as asset
    where asset.artwork_version_id = version.id
  ) as asset_rows
from public.artwork_versions as version
where version.id = (select artwork_version_id from b3_first_result);

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select lives_ok(
  $$select *
    from public.review_current_artwork_version(
      '25000000-0000-0000-0000-000000000001',
      '85000000-0000-0000-0000-000000000001',
      (select artwork_version_id from b3_first_result),
      'request_revision',
      'Please revise this version.'
    )$$,
  'owner records an exact-version review decision before revision submission'
);
reset role;

create temporary table b3_second_result(
  artwork_package_id uuid,
  artwork_version_id uuid,
  version_number integer,
  current_version_id uuid,
  placement_id uuid,
  artwork_status public.artwork_status,
  asset_count integer
);
grant select, insert on b3_second_result to authenticated;

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
insert into b3_second_result
select *
from public.record_placement_artwork_version(
  '25000000-0000-0000-0000-000000000001',
  '85000000-0000-0000-0000-000000000001',
  'designer_created',
  null,
  jsonb_build_array(
    pg_temp.b3_valid_asset('placement-1/revision-front.png'),
    jsonb_set(
      pg_temp.b3_valid_asset('placement-1/revision-back.png'),
      '{asset_role}',
      '"back"'::jsonb
    )
  )
);
reset role;

select results_eq(
  $$select
      version_number,
      artwork_version_id = current_version_id,
      artwork_status,
      asset_count
    from b3_second_result$$,
  $$values (2, true, 'received'::public.artwork_status, 2)$$,
  'revision submission returns version two as current and moves revision-required to received'
);
select results_eq(
  $$select version_number
    from public.artwork_versions
    where artwork_package_id =
      '95000000-0000-0000-0000-000000000001'
    order by version_number$$,
  $$values (1), (2)$$,
  'package retains two sequential immutable versions'
);
select is(
  (
    select current_version_id
    from public.artwork_packages
    where id = '95000000-0000-0000-0000-000000000001'
  ),
  (select artwork_version_id from b3_second_result),
  'version two becomes package current version'
);
select results_eq(
  $$select
      snapshot.version_row = to_jsonb(version),
      snapshot.asset_rows = (
        select jsonb_agg(to_jsonb(asset) order by asset.id)
        from public.artwork_assets as asset
        where asset.artwork_version_id = version.id
      )
    from b3_version_one_snapshot as snapshot
    cross join public.artwork_versions as version
    where version.id = (select artwork_version_id from b3_first_result)$$,
  $$values (true, true)$$,
  'version one and all of its assets remain unchanged after revision receipt'
);
select results_eq(
  $$select
      count(*) filter (
        where event_type = 'placement.artwork_status_changed'
          and details->>'old_artwork_status' = 'revision_required'
          and details->>'new_artwork_status' = 'received'
      ),
      count(*) filter (
        where event_type = 'artwork.version_recorded'
          and details->>'version_number' = '2'
      ),
      count(*) filter (
        where event_type = 'artwork.receipt_completed'
          and details->>'version_number' = '2'
      )
    from public.audit_events
    where organization_id = '25000000-0000-0000-0000-000000000001'
      and (
        entity_id = '85000000-0000-0000-0000-000000000001'
        or entity_id = (select artwork_version_id from b3_second_result)
      )$$,
  $$values (1::bigint, 1::bigint, 1::bigint)$$,
  'second receipt creates exactly one of each required audit'
);
select results_eq(
  $$select
      count(*) filter (
        where event_type = 'placement.artwork_status_changed'
          and details->>'old_artwork_status' = 'requested'
      ),
      count(*) filter (
        where event_type = 'artwork.version_recorded'
          and details->>'version_number' = '1'
      ),
      count(*) filter (
        where event_type = 'artwork.receipt_completed'
          and details->>'version_number' = '1'
      )
    from public.audit_events
    where organization_id = '25000000-0000-0000-0000-000000000001'
      and (
        entity_id = '85000000-0000-0000-0000-000000000001'
        or entity_id = (select artwork_version_id from b3_first_result)
      )$$,
  $$values (1::bigint, 1::bigint, 1::bigint)$$,
  'first receipt audit history remains intact after revision receipt'
);
select is(
  (
    select count(*)
    from public.audit_events
    where organization_id = '25000000-0000-0000-0000-000000000001'
      and (
        entity_id = '85000000-0000-0000-0000-000000000001'
        or entity_id in (
          select artwork_version_id from b3_first_result
          union all
          select artwork_version_id from b3_second_result
        )
      )
  ),
  7::bigint,
  'two receipts plus the explicit revision transition retain seven total audits'
);

create temporary table b3_happy_role_cases(
  case_no integer primary key,
  actor_user_id uuid not null,
  expected_membership_id uuid not null,
  label text not null
);
insert into b3_happy_role_cases
values
  (2, '15000000-0000-0000-0000-000000000002', '35000000-0000-0000-0000-000000000002', 'administrator may record artwork version'),
  (3, '15000000-0000-0000-0000-000000000003', '35000000-0000-0000-0000-000000000003', 'sales manager may record artwork version'),
  (4, '15000000-0000-0000-0000-000000000004', '35000000-0000-0000-0000-000000000004', 'designer may record artwork version'),
  (5, '15000000-0000-0000-0000-000000000005', '35000000-0000-0000-0000-000000000005', 'placement-assigned salesperson may record artwork version'),
  (6, '15000000-0000-0000-0000-000000000006', '35000000-0000-0000-0000-000000000006', 'opportunity-assigned salesperson may record artwork version');
grant select on b3_happy_role_cases to authenticated;

set local role authenticated;
select lives_ok(
  format(
    $record$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select *
      from public.record_placement_artwork_version(
        (select '25000000-0000-0000-0000-000000000001'::uuid from auth_context),
        %L,
        'staff_entered',
        null,
        %L::jsonb
      )
    $record$,
    actor_user_id::text,
    ('85000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
    jsonb_build_array(
      pg_temp.b3_valid_asset('roles/' || case_no || '.png')
    )::text
  ),
  label
)
from b3_happy_role_cases
order by case_no;
reset role;

select results_eq(
  $$select
      package.placement_id,
      version.version_number,
      version.submitted_by_membership_id,
      package.current_version_id = version.id,
      placement.artwork_status
    from public.artwork_packages as package
    join public.artwork_versions as version
      on version.artwork_package_id = package.id
      and version.organization_id = package.organization_id
    join public.placements as placement
      on placement.id = package.placement_id
    where package.placement_id between
      '85000000-0000-0000-0000-000000000002'
      and '85000000-0000-0000-0000-000000000006'
    order by package.placement_id$$,
  $$select
      ('85000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
      1,
      expected_membership_id,
      true,
      'received'::public.artwork_status
    from b3_happy_role_cases
    order by case_no$$,
  'every authorized role records version one under its active membership'
);

create temporary table b3_denied_actor_cases(
  case_no integer primary key,
  actor_user_id uuid not null,
  requested_org_id uuid not null,
  placement_id uuid not null,
  expected_message text not null,
  label text not null
);
insert into b3_denied_actor_cases
values
  (7, '15000000-0000-0000-0000-000000000007', '25000000-0000-0000-0000-000000000001', '85000000-0000-0000-0000-000000000007', 'ARTWORK_TRANSITION_NOT_AUTHORIZED', 'unassigned same-organization salesperson is denied'),
  (8, '15000000-0000-0000-0000-000000000013', '25000000-0000-0000-0000-000000000001', '85000000-0000-0000-0000-000000000008', 'NOT_AUTHORIZED', 'cross-organization salesperson is denied safely'),
  (9, '15000000-0000-0000-0000-000000000008', '25000000-0000-0000-0000-000000000001', '85000000-0000-0000-0000-000000000009', 'ARTWORK_TRANSITION_NOT_AUTHORIZED', 'finance is denied'),
  (10, '15000000-0000-0000-0000-000000000009', '25000000-0000-0000-0000-000000000001', '85000000-0000-0000-0000-000000000010', 'ARTWORK_TRANSITION_NOT_AUTHORIZED', 'advertiser is denied'),
  (11, '15000000-0000-0000-0000-000000000010', '25000000-0000-0000-0000-000000000001', '85000000-0000-0000-0000-000000000011', 'NOT_AUTHORIZED', 'inactive membership is denied'),
  (12, '15000000-0000-0000-0000-000000000011', '25000000-0000-0000-0000-000000000001', '85000000-0000-0000-0000-000000000012', 'NOT_AUTHORIZED', 'inactive profile is denied'),
  (13, '15000000-0000-0000-0000-000000000012', '25000000-0000-0000-0000-000000000001', '85000000-0000-0000-0000-000000000013', 'NOT_AUTHORIZED', 'mismatched active organization is denied'),
  (14, '15000000-0000-0000-0000-000000000014', '25000000-0000-0000-0000-000000000003', '85000000-0000-0000-0000-000000000099', 'NOT_AUTHORIZED', 'inactive organization is denied');
grant select on b3_denied_actor_cases to authenticated;

set local role authenticated;
select throws_ok(
  format(
    $record$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select public.record_placement_artwork_version(
        (select %L::uuid from auth_context),
        %L,
        'staff_entered',
        null,
        %L::jsonb
      )
    $record$,
    actor_user_id::text,
    requested_org_id::text,
    placement_id::text,
    jsonb_build_array(
      pg_temp.b3_valid_asset('denied/' || case_no || '.png')
    )::text
  ),
  '42501',
  expected_message,
  label
)
from b3_denied_actor_cases
order by case_no;
reset role;

select results_eq(
  $$select
      count(*) filter (where placement.artwork_status = 'requested'),
      count(version.id),
      count(asset.id),
      count(audit.id)
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.artwork_versions as version
      on version.artwork_package_id = package.id
    left join public.artwork_assets as asset
      on asset.artwork_version_id = version.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.entity_id = version.id
    where placement.id between
      '85000000-0000-0000-0000-000000000007'
      and '85000000-0000-0000-0000-000000000013'$$,
  $$values (7::bigint, 0::bigint, 0::bigint, 0::bigint)$$,
  'all denied active-organization actors roll back versions, assets, status, and audits'
);
select results_eq(
  $$select
      placement.artwork_status,
      count(version.id),
      count(asset.id),
      count(audit.id)
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.artwork_versions as version
      on version.artwork_package_id = package.id
    left join public.artwork_assets as asset
      on asset.artwork_version_id = version.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.entity_id = version.id
    where placement.id = '85000000-0000-0000-0000-000000000099'
    group by placement.artwork_status$$,
  $$values ('requested'::public.artwork_status, 0::bigint, 0::bigint, 0::bigint)$$,
  'inactive-organization denial rolls back versions, assets, status, and audits'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.transition_artwork_status(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000015',
    'requested'
  )$$,
  '55000',
  'ARTWORK_REQUEST_REQUIRED',
  'generic transition unconditionally rejects not-requested to requested'
);
select throws_ok(
  $$select public.transition_artwork_status(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000016',
    'received'
  )$$,
  '55000',
  'ARTWORK_VERSION_REQUIRED',
  'generic transition rejects requested to received despite a complete current version'
);
select throws_ok(
  $$select public.transition_artwork_status(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000017',
    'received'
  )$$,
  '55000',
  'ARTWORK_VERSION_REQUIRED',
  'generic transition rejects revision-required to received despite a complete current version'
);
reset role;

select results_eq(
  $$select artwork_status
    from public.placements
    where id between
      '85000000-0000-0000-0000-000000000015'
      and '85000000-0000-0000-0000-000000000017'
    order by id$$,
  $$values
    ('not_requested'::public.artwork_status),
    ('requested'::public.artwork_status),
    ('revision_required'::public.artwork_status)$$,
  'all denied generic transitions leave statuses unchanged'
);
select results_eq(
  $$select
      count(version.id),
      count(asset.id),
      count(audit.id)
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.artwork_versions as version
      on version.artwork_package_id = package.id
    left join public.artwork_assets as asset
      on asset.artwork_version_id = version.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.entity_id = version.id
    where placement.id between
      '85000000-0000-0000-0000-000000000015'
      and '85000000-0000-0000-0000-000000000017'$$,
  $$values (2::bigint, 2::bigint, 0::bigint)$$,
  'generic invariant denials preserve existing version history and write no audits'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select throws_ok(
  format(
    $record$
      select public.record_placement_artwork_version(
        '25000000-0000-0000-0000-000000000001',
        %L,
        'staff_entered',
        null,
        %L::jsonb
      )
    $record$,
    placement_id,
    jsonb_build_array(
      pg_temp.b3_valid_asset('state-conflict/' || case_no || '.png')
    )::text
  ),
  '55000',
  'ARTWORK_VERSION_STATE_CONFLICT',
  label
)
from (
  values
    (
      16,
      '85000000-0000-0000-0000-000000000016'::uuid,
      'requested package with a non-null current pointer is rejected'
    ),
    (
      26,
      '85000000-0000-0000-0000-000000000026'::uuid,
      'requested package with historical version history and a null pointer is rejected'
    ),
    (
      27,
      '85000000-0000-0000-0000-000000000027'::uuid,
      'requested package with both version history and a current pointer is rejected'
    )
) as requested_conflict(case_no, placement_id, label)
order by case_no;
reset role;

select results_eq(
  $$select
      placement.id,
      placement.artwork_status,
      (
        select count(*)
        from public.artwork_versions as version
        where version.artwork_package_id = package.id
      ),
      (
        select count(*)
        from public.artwork_assets as asset
        join public.artwork_versions as version
          on version.id = asset.artwork_version_id
        where version.artwork_package_id = package.id
      ),
      package.current_version_id,
      (
        select count(*)
        from public.audit_events as audit
        where audit.entity_id = placement.id
          or audit.entity_id in (
            select version.id
            from public.artwork_versions as version
            where version.artwork_package_id = package.id
          )
      )
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
      and package.organization_id = placement.organization_id
    where placement.id in (
      '85000000-0000-0000-0000-000000000016',
      '85000000-0000-0000-0000-000000000026',
      '85000000-0000-0000-0000-000000000027'
    )
    order by placement.id$$,
  $$values
    (
      '85000000-0000-0000-0000-000000000016'::uuid,
      'requested'::public.artwork_status,
      1::bigint,
      1::bigint,
      'a5000000-0000-0000-0000-000000000016'::uuid,
      0::bigint
    ),
    (
      '85000000-0000-0000-0000-000000000026'::uuid,
      'requested'::public.artwork_status,
      1::bigint,
      1::bigint,
      null::uuid,
      0::bigint
    ),
    (
      '85000000-0000-0000-0000-000000000027'::uuid,
      'requested'::public.artwork_status,
      1::bigint,
      1::bigint,
      'a5000000-0000-0000-0000-000000000027'::uuid,
      0::bigint
    )$$,
  'every requested-state conflict atomically preserves versions, assets, pointer, status, and audit counts'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000028',
    'staff_entered',
    null,
    jsonb_build_array(
      pg_temp.b3_valid_asset('state-conflict/revision-null.png')
    )
  )$$,
  '55000',
  'ARTWORK_VERSION_STATE_CONFLICT',
  'revision-required package with a null current pointer is rejected'
);
reset role;

select throws_ok(
  $$update public.artwork_packages
    set current_version_id =
      'ffffffff-ffff-4fff-8fff-ffffffffffff'
    where id = '95000000-0000-0000-0000-000000000028'$$,
  '23503',
  null,
  'the package current-version foreign key prevents a missing revision pointer target'
);
select throws_ok(
  $$update public.artwork_packages
    set current_version_id =
      'a5000000-0000-0000-0000-000000000016'
    where id = '95000000-0000-0000-0000-000000000028'$$,
  '23503',
  null,
  'the package current-version foreign key prevents a pointer to another package'
);
select throws_ok(
  $$update public.artwork_packages
    set current_version_id =
      'a5000000-0000-0000-0000-000000000098'
    where id = '95000000-0000-0000-0000-000000000028'$$,
  '23503',
  null,
  'the package current-version foreign key prevents a pointer to another organization'
);

select results_eq(
  $$select
      placement.artwork_status,
      (
        select count(*)
        from public.artwork_versions as version
        where version.artwork_package_id = package.id
      ),
      (
        select count(*)
        from public.artwork_assets as asset
        join public.artwork_versions as version
          on version.id = asset.artwork_version_id
        where version.artwork_package_id = package.id
      ),
      package.current_version_id,
      (
        select count(*)
        from public.audit_events as audit
        where audit.entity_id = placement.id
      )
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
      and package.organization_id = placement.organization_id
    where placement.id =
      '85000000-0000-0000-0000-000000000028'$$,
  $$values (
    'revision_required'::public.artwork_status,
    0::bigint,
    0::bigint,
    null::uuid,
    0::bigint
  )$$,
  'revision pointer failures preserve versions, assets, pointer, status, and audit counts'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select lives_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000017',
    'designer_created',
    null,
    jsonb_build_array(
      pg_temp.b3_valid_asset('state-conflict/revision-valid.png')
    )
  )$$,
  'a consistent revision-required package records its next version'
);
reset role;

select results_eq(
  $$select
      placement.artwork_status,
      (
        select array_agg(version.version_number order by version.version_number)
        from public.artwork_versions as version
        where version.artwork_package_id = package.id
      ),
      (
        select version.version_number
        from public.artwork_versions as version
        where version.id = package.current_version_id
      ),
      (
        select count(*)
        from public.artwork_assets as asset
        join public.artwork_versions as version
          on version.id = asset.artwork_version_id
        where version.artwork_package_id = package.id
      ),
      (
        select count(*)
        from public.audit_events as audit
        where audit.entity_id = placement.id
          or audit.entity_id in (
            select version.id
            from public.artwork_versions as version
            where version.artwork_package_id = package.id
          )
      )
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
      and package.organization_id = placement.organization_id
    where placement.id =
      '85000000-0000-0000-0000-000000000017'$$,
  $$values (
    'received'::public.artwork_status,
    array[1, 2]::integer[],
    2,
    2::bigint,
    3::bigint
  )$$,
  'consistent revision recording preserves history, advances current version, receives placement, and writes three audits'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000018',
    'staff_entered',
    null,
    jsonb_build_array(pg_temp.b3_valid_asset('states/missing-package.png'))
  )$$,
  '55000',
  'ARTWORK_PACKAGE_REQUIRED',
  'requested placement without a package is rejected'
);
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000019',
    'staff_entered',
    null,
    jsonb_build_array(pg_temp.b3_valid_asset('states/canceled.png'))
  )$$,
  '55000',
  'PLACEMENT_ALREADY_CANCELED',
  'canceled placement is rejected'
);
select throws_ok(
  format(
    $record$
      select public.record_placement_artwork_version(
        '25000000-0000-0000-0000-000000000001',
        %L,
        'staff_entered',
        null,
        %L::jsonb
      )
    $record$,
    ('85000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
    jsonb_build_array(
      pg_temp.b3_valid_asset('states/' || case_no || '.png')
    )::text
  ),
  '55000',
  'INVALID_ARTWORK_VERSION_STATUS',
  'version recording rejects placement in ' || status_label
)
from (
  values
    (20, 'not_requested'),
    (21, 'received'),
    (22, 'approved'),
    (23, 'print_ready')
) as invalid_state(case_no, status_label)
order by case_no;
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000098',
    'staff_entered',
    null,
    jsonb_build_array(pg_temp.b3_valid_asset('states/cross-tenant.png'))
  )$$,
  '22023',
  'INVALID_PLACEMENT',
  'cross-organization placement and package references are safely rejected'
);
reset role;

select results_eq(
  $$select
      count(version.id),
      count(asset.id),
      count(package.current_version_id),
      count(audit.id)
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.artwork_versions as version
      on version.artwork_package_id = package.id
    left join public.artwork_assets as asset
      on asset.artwork_version_id = version.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.entity_id = version.id
    where placement.id between
      '85000000-0000-0000-0000-000000000018'
      and '85000000-0000-0000-0000-000000000023'$$,
  $$values (0::bigint, 0::bigint, 0::bigint, 0::bigint)$$,
  'all invalid placement and package states leave versions, assets, current pointers, and audits unchanged'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select throws_ok(
  format(
    $record$
      select public.record_placement_artwork_version(
        '25000000-0000-0000-0000-000000000001',
        '85000000-0000-0000-0000-000000000024',
        %s,
        null,
        %L::jsonb
      )
    $record$,
    source_sql,
    jsonb_build_array(
      pg_temp.b3_valid_asset('top/source-' || case_no || '-1.png'),
      pg_temp.b3_valid_asset('top/source-' || case_no || '-2.png')
    )::text
  ),
  '22023',
  'INVALID_ARTWORK_SUBMISSION_SOURCE',
  label
)
from (
  values
    (1, 'null', 'null submission source is rejected'),
    (2, quote_literal(''), 'empty submission source is rejected'),
    (3, quote_literal('STAFF_ENTERED'), 'differently cased submission source is rejected'),
    (4, quote_literal('email'), 'unsupported submission source is rejected')
) as invalid_source(case_no, source_sql, label)
order by case_no;
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000024',
    'staff_entered',
    '   ',
    jsonb_build_array(
      pg_temp.b3_valid_asset('top/notes-1.png'),
      pg_temp.b3_valid_asset('top/notes-2.png')
    )
  )$$,
  '22023',
  'INVALID_ARTWORK_NOTES',
  'ordinary-space-only notes are rejected'
);
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000024',
    'staff_entered',
    repeat('x', 2001),
    jsonb_build_array(
      pg_temp.b3_valid_asset('top/long-notes-1.png'),
      pg_temp.b3_valid_asset('top/long-notes-2.png')
    )
  )$$,
  '22023',
  'INVALID_ARTWORK_NOTES',
  'notes longer than two thousand trimmed characters are rejected'
);
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000024',
    'staff_entered',
    null,
    null
  )$$,
  '22023',
  'INVALID_ARTWORK_ASSETS',
  'null asset payload is rejected'
);
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000024',
    'staff_entered',
    null,
    '{}'::jsonb
  )$$,
  '22023',
  'INVALID_ARTWORK_ASSETS',
  'non-array asset payload is rejected'
);
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000024',
    'staff_entered',
    null,
    '[]'::jsonb
  )$$,
  '22023',
  'INVALID_ARTWORK_ASSETS',
  'empty asset array is rejected'
);
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000024',
    'staff_entered',
    null,
    jsonb_build_array(pg_temp.b3_valid_asset('top/insufficient.png'))
  )$$,
  '22023',
  'INSUFFICIENT_ARTWORK_ASSETS',
  'asset count below package requirement is rejected'
);
select throws_ok(
  $$select public.record_placement_artwork_version(
    '25000000-0000-0000-0000-000000000001',
    '85000000-0000-0000-0000-000000000024',
    'staff_entered',
    null,
    (
      select jsonb_agg(
        jsonb_build_object(
          'asset_role', 'asset_' || item_no,
          'storage_bucket', 'artwork',
          'storage_object_path', 'top/many-' || item_no || '.png',
          'original_filename', 'many.png',
          'mime_type', 'image/png',
          'byte_size', 1
        )
      )
      from generate_series(1, 51) as item_no
    )
  )$$,
  '22023',
  'INVALID_ARTWORK_ASSETS',
  'asset arrays over fifty elements are rejected'
);
reset role;

select results_eq(
  $$select
      placement.artwork_status,
      count(version.id),
      count(asset.id),
      package.current_version_id,
      count(audit.id)
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.artwork_versions as version
      on version.artwork_package_id = package.id
    left join public.artwork_assets as asset
      on asset.artwork_version_id = version.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.entity_id = version.id
    where placement.id = '85000000-0000-0000-0000-000000000024'
    group by placement.artwork_status, package.current_version_id$$,
  $$values (
    'requested'::public.artwork_status,
    0::bigint,
    0::bigint,
    null::uuid,
    0::bigint
  )$$,
  'all invalid top-level payloads roll back version, assets, current pointer, status, and audits'
);

create temporary table b3_invalid_asset_cases(
  case_no integer primary key,
  payload jsonb not null,
  expected_message text not null,
  label text not null
);
insert into b3_invalid_asset_cases
values
  (1, '[1]'::jsonb, 'INVALID_ARTWORK_ASSET', 'non-object asset array member is rejected'),
  (2, jsonb_build_array(pg_temp.b3_valid_asset('invalid/missing.png') - 'mime_type'), 'INVALID_ARTWORK_ASSET', 'asset missing required key is rejected'),
  (3, jsonb_build_array(pg_temp.b3_valid_asset('invalid/extra.png') || '{"url":"https://example.com"}'::jsonb), 'INVALID_ARTWORK_ASSET', 'asset with unapproved top-level key is rejected'),
  (4, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/role.png'), '{asset_role}', '"Front"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'invalid asset role is rejected'),
  (5, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/bucket.png'), '{storage_bucket}', '"Bad Bucket"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'invalid storage bucket is rejected'),
  (6, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/empty.png'), '{storage_object_path}', '""'::jsonb)), 'INVALID_ARTWORK_ASSET', 'empty storage object path is rejected'),
  (7, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/leading.png'), '{storage_object_path}', '"/leading.png"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'leading-slash storage object path is rejected'),
  (8, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/double.png'), '{storage_object_path}', '"invalid//double.png"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'double-slash storage object path is rejected'),
  (9, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/dotdot.png'), '{storage_object_path}', '"invalid/../dotdot.png"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'literal dot-dot path segment is rejected'),
  (10, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/filename-slash.png'), '{original_filename}', '"bad/name.png"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'filename containing slash is rejected'),
  (11, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/filename-backslash.png'), '{original_filename}', to_jsonb(E'bad\\name.png'::text))), 'INVALID_ARTWORK_ASSET', 'filename containing backslash is rejected'),
  (12, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/mime.png'), '{mime_type}', '"image/gif"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'unsupported MIME type is rejected'),
  (13, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/mime-case.png'), '{mime_type}', '"IMAGE/PNG"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'uppercase MIME type is rejected'),
  (14, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/zero.png'), '{byte_size}', '0'::jsonb)), 'INVALID_ARTWORK_ASSET', 'zero byte size is rejected'),
  (15, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/large.png'), '{byte_size}', '104857601'::jsonb)), 'INVALID_ARTWORK_ASSET', 'oversized byte size is rejected'),
  (16, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/decimal.png'), '{byte_size}', '1.5'::jsonb)), 'INVALID_ARTWORK_ASSET', 'decimal byte size is rejected safely'),
  (17, jsonb_build_array(jsonb_set(pg_temp.b3_valid_asset('invalid/string-size.png'), '{byte_size}', '"1024"'::jsonb)), 'INVALID_ARTWORK_ASSET', 'string byte size is rejected safely'),
  (18, jsonb_build_array(pg_temp.b3_valid_asset('invalid/checksum.png') || '{"sha256_checksum":"abc"}'::jsonb), 'INVALID_ARTWORK_ASSET', 'malformed checksum is rejected'),
  (19, jsonb_build_array(pg_temp.b3_valid_asset('invalid/checksum-case.png') || jsonb_build_object('sha256_checksum', repeat('A', 64))), 'INVALID_ARTWORK_ASSET', 'uppercase checksum is rejected'),
  (20, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-array.png') || '{"metadata":[]}'::jsonb), 'INVALID_ARTWORK_ASSET', 'non-object metadata is rejected'),
  (21, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-key.png') || '{"metadata":{"url":"https://example.com/signed?token=secret"}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'metadata URL, token, secret, and unapproved key are rejected'),
  (22, jsonb_build_array(pg_temp.b3_valid_asset('invalid/duplicate.png'), pg_temp.b3_valid_asset('invalid/duplicate.png')), 'DUPLICATE_ARTWORK_ASSET', 'duplicate bucket and object path pair is rejected before the unique constraint'),
  (23, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-width-zero.png') || '{"metadata":{"width_px":0}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'zero metadata width is rejected'),
  (24, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-height-negative.png') || '{"metadata":{"height_px":-1}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'negative metadata height is rejected'),
  (25, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-page-decimal.png') || '{"metadata":{"page_count":1.5}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'decimal metadata page count is rejected'),
  (26, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-width-large.png') || '{"metadata":{"width_px":1e1000}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'very large metadata width is rejected without a numeric cast overflow'),
  (27, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-height-large.png') || '{"metadata":{"height_px":100001}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'oversized metadata height is rejected'),
  (28, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-page-large.png') || '{"metadata":{"page_count":10001}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'oversized metadata page count is rejected'),
  (29, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-color-blank.png') || jsonb_build_object('metadata', jsonb_build_object('color_space', E' \t\n '))), 'INVALID_ARTWORK_ASSET', 'mixed-whitespace-only metadata color space is rejected'),
  (30, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-color-long.png') || jsonb_build_object('metadata', jsonb_build_object('color_space', repeat('x', 65)))), 'INVALID_ARTWORK_ASSET', 'overlong metadata color space is rejected'),
  (31, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-width-array.png') || '{"metadata":{"width_px":[]}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'array metadata width is rejected'),
  (32, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-height-object.png') || '{"metadata":{"height_px":{}}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'object metadata height is rejected'),
  (33, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-page-boolean.png') || '{"metadata":{"page_count":true}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'boolean metadata page count is rejected'),
  (34, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-color-null.png') || '{"metadata":{"color_space":null}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'null metadata color space is rejected'),
  (35, jsonb_build_array(pg_temp.b3_valid_asset('invalid/metadata-exponent-string.png') || '{"metadata":{"page_count":"1e3"}}'::jsonb), 'INVALID_ARTWORK_ASSET', 'exponent-string metadata page count is rejected');
grant select on b3_invalid_asset_cases to authenticated;

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select throws_ok(
  format(
    $record$
      select public.record_placement_artwork_version(
        '25000000-0000-0000-0000-000000000001',
        '85000000-0000-0000-0000-000000000025',
        'staff_entered',
        null,
        %L::jsonb
      )
    $record$,
    payload::text
  ),
  '22023',
  expected_message,
  label
)
from b3_invalid_asset_cases
order by case_no;
reset role;

select results_eq(
  $$select
      placement.artwork_status,
      count(version.id),
      count(asset.id),
      package.current_version_id,
      count(audit.id) filter (
        where audit.event_type = 'placement.artwork_status_changed'
      ),
      count(audit.id) filter (
        where audit.event_type = 'artwork.version_recorded'
      ),
      count(audit.id) filter (
        where audit.event_type = 'artwork.receipt_completed'
      )
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.artwork_versions as version
      on version.artwork_package_id = package.id
    left join public.artwork_assets as asset
      on asset.artwork_version_id = version.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.entity_id = version.id
    where placement.id = '85000000-0000-0000-0000-000000000025'
    group by placement.artwork_status, package.current_version_id$$,
  $$values (
    'requested'::public.artwork_status,
    0::bigint,
    0::bigint,
    null::uuid,
    0::bigint,
    0::bigint,
    0::bigint
  )$$,
  'asset-validation and duplicate failures completely roll back every workflow artifact'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '15000000-0000-0000-0000-000000000001';
select throws_ok(
  $$insert into public.artwork_versions(
      organization_id,
      artwork_package_id,
      version_number,
      submission_source,
      submitted_by_membership_id
    )
    values (
      '25000000-0000-0000-0000-000000000001',
      '95000000-0000-0000-0000-000000000025',
      1,
      'staff_entered',
      '35000000-0000-0000-0000-000000000001'
    )$$,
  '42501',
  null,
  'authenticated callers retain no direct artwork version insert privilege'
);
select throws_ok(
  $$insert into public.artwork_assets(
      organization_id,
      artwork_version_id,
      asset_role,
      storage_bucket,
      storage_object_path,
      original_filename,
      mime_type,
      byte_size
    )
    values (
      '25000000-0000-0000-0000-000000000001',
      'a5000000-0000-0000-0000-000000000016',
      'back',
      'artwork',
      'direct/asset.png',
      'asset.png',
      'image/png',
      1
    )$$,
  '42501',
  null,
  'authenticated callers retain no direct artwork asset insert privilege'
);
reset role;

select results_eq(
  $$select
      count(*),
      count(distinct version_number),
      min(version_number),
      max(version_number)
    from public.artwork_versions
    where artwork_package_id =
      '95000000-0000-0000-0000-000000000001'$$,
  $$values (2::bigint, 2::bigint, 1, 2)$$,
  'package lock sequencing produces version one then version two without duplicates'
);

-- The package-row lock is the production serialization boundary. A true
-- multi-session concurrency harness remains intentionally deferred.

select * from finish();
rollback;

begin;
create extension if not exists pgtap;

select plan(68);

-- RPC catalog and privilege contract.
select has_function(
  'public',
  'get_artwork_asset_intake_recovery',
  array['uuid', 'uuid[]'],
  'recovery RPC has the exact overload'
);

select function_returns(
  'public',
  'get_artwork_asset_intake_recovery',
  array['uuid', 'uuid[]'],
  'setof record',
  'recovery RPC returns a record set'
);

select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[3:16]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[3:16])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.get_artwork_asset_intake_recovery(uuid,uuid[])'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'intake_id',
      'placement_id',
      'intake_status',
      'asset_role',
      'original_filename',
      'expected_mime_type',
      'expected_byte_size',
      'created_at',
      'expires_at',
      'uploaded_at',
      'created_by_current_membership',
      'storage_object_present',
      'can_retry_finalize',
      'can_abandon'
    ]::text[]),
    'types',
    to_jsonb(array[
      'uuid',
      'uuid',
      'text',
      'text',
      'text',
      'text',
      'bigint',
      'timestamp with time zone',
      'timestamp with time zone',
      'timestamp with time zone',
      'boolean',
      'boolean',
      'boolean',
      'boolean'
    ]::text[])
  ),
  'recovery return columns and types are exact and storage-safe'
);

select is_definer(
  'public',
  'get_artwork_asset_intake_recovery',
  array['uuid', 'uuid[]'],
  'recovery RPC is security definer'
);

select is(
  (
    select routine.provolatile
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.get_artwork_asset_intake_recovery(uuid,uuid[])'::regprocedure
  ),
  's'::"char",
  'recovery RPC is STABLE'
);

select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.get_artwork_asset_intake_recovery(uuid,uuid[])'::regprocedure
  ),
  array['search_path=""']::text[],
  'recovery RPC has an empty search path'
);

select ok(
  not has_function_privilege(
    'public',
    'public.get_artwork_asset_intake_recovery(uuid,uuid[])',
    'EXECUTE'
  ),
  'PUBLIC cannot execute recovery RPC'
);

select function_privs_are(
  'public',
  'get_artwork_asset_intake_recovery',
  array['uuid', 'uuid[]'],
  'anon',
  array[]::text[],
  'anon cannot execute recovery RPC'
);

select function_privs_are(
  'public',
  'get_artwork_asset_intake_recovery',
  array['uuid', 'uuid[]'],
  'authenticated',
  array['EXECUTE'],
  'authenticated can execute recovery RPC'
);

select ok(
  (
    select owner_role.rolbypassrls
    from pg_catalog.pg_proc as routine
    join pg_catalog.pg_roles as owner_role
      on owner_role.oid = routine.proowner
    where routine.oid =
      'public.get_artwork_asset_intake_recovery(uuid,uuid[])'::regprocedure
  ),
  'recovery RPC owner deliberately bypasses RLS for the exact existence check'
);

-- Deterministic fixtures.
insert into auth.users(
  id,
  email,
  encrypted_password,
  raw_user_meta_data,
  created_at,
  updated_at
)
select
  ('17000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b5c2b-user-' || user_no || '@example.com',
  'x',
  '{}',
  now(),
  now()
from generate_series(1, 16) as user_no;

insert into public.organizations(id, name, status)
values
  ('27000000-0000-0000-0000-000000000001', 'Atlas B5C2B', 'active'),
  ('27000000-0000-0000-0000-000000000002', 'Atlas B5C2B Other', 'active'),
  ('27000000-0000-0000-0000-000000000003', 'Atlas B5C2B Archived', 'archived');

insert into public.profiles(
  id,
  normalized_email,
  active_organization_id,
  status
)
select
  ('17000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b5c2b-user-' || user_no || '@example.com',
  case
    when user_no in (13, 14) then
      '27000000-0000-0000-0000-000000000002'::uuid
    when user_no = 15 then
      '27000000-0000-0000-0000-000000000003'::uuid
    else
      '27000000-0000-0000-0000-000000000001'::uuid
  end,
  case when user_no = 12 then 'archived' else 'active' end::public.record_status
from generate_series(1, 16) as user_no;

insert into public.organization_memberships(
  id,
  organization_id,
  user_id,
  role,
  status
)
values
  ('37000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('37000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('37000000-0000-0000-0000-000000000003', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000003', 'sales_manager', 'active'),
  ('37000000-0000-0000-0000-000000000004', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000004', 'designer', 'active'),
  ('37000000-0000-0000-0000-000000000005', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000005', 'salesperson', 'active'),
  ('37000000-0000-0000-0000-000000000006', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000006', 'salesperson', 'active'),
  ('37000000-0000-0000-0000-000000000007', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000007', 'salesperson', 'active'),
  ('37000000-0000-0000-0000-000000000008', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000008', 'salesperson', 'active'),
  ('37000000-0000-0000-0000-000000000009', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000009', 'finance', 'active'),
  ('37000000-0000-0000-0000-000000000010', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000010', 'advertiser', 'active'),
  ('37000000-0000-0000-0000-000000000011', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000011', 'owner', 'archived'),
  ('37000000-0000-0000-0000-000000000012', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000012', 'owner', 'active'),
  ('37000000-0000-0000-0000-000000000013', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000013', 'owner', 'active'),
  ('37000000-0000-0000-0000-000000000014', '27000000-0000-0000-0000-000000000002', '17000000-0000-0000-0000-000000000014', 'owner', 'active'),
  ('37000000-0000-0000-0000-000000000015', '27000000-0000-0000-0000-000000000003', '17000000-0000-0000-0000-000000000015', 'owner', 'active'),
  ('37000000-0000-0000-0000-000000000016', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000016', 'owner', 'active');

insert into public.advertisers(
  id,
  organization_id,
  name,
  normalized_name,
  category
)
values
  ('47000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', 'B5C2B Advertiser', 'b5c2b advertiser', 'Dental'),
  ('47000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000002', 'B5C2B Other Advertiser', 'b5c2b other advertiser', 'Retail');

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
  ('57000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', 'B5C2B Campaign', 'A', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 5, 10000, false, 'selling'),
  ('57000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000002', 'B5C2B Other Campaign', 'B', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 1, 10000, false, 'selling');

insert into public.opportunities(
  id,
  organization_id,
  advertiser_id,
  campaign_id,
  assigned_membership_id,
  stage
)
values
  ('77000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', '47000000-0000-0000-0000-000000000001', '57000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000006', 'reserved'),
  ('77000000-0000-0000-0000-000000000008', '27000000-0000-0000-0000-000000000001', '47000000-0000-0000-0000-000000000001', '57000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000008', 'reserved'),
  ('77000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000002', '47000000-0000-0000-0000-000000000002', '57000000-0000-0000-0000-000000000002', '37000000-0000-0000-0000-000000000014', 'reserved');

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
  ('67000000-0000-0000-0000-' || lpad(slot_no::text, 12, '0'))::uuid,
  '27000000-0000-0000-0000-000000000001',
  '57000000-0000-0000-0000-000000000001',
  'B5C2B Slot ' || slot_no,
  'Front',
  'reserved',
  10000,
  'USD'
from generate_series(1, 5) as slot_no;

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
  ('67000000-0000-0000-0000-000000000099', '27000000-0000-0000-0000-000000000002', '57000000-0000-0000-0000-000000000002', 'B5C2B Other Slot', 'Front', 'reserved', 10000, 'USD');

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
  ('87000000-0000-0000-0000-' || lpad(placement_no::text, 12, '0'))::uuid,
  '27000000-0000-0000-0000-000000000001',
  '57000000-0000-0000-0000-000000000001',
  ('67000000-0000-0000-0000-' || lpad(placement_no::text, 12, '0'))::uuid,
  '47000000-0000-0000-0000-000000000001',
  '77000000-0000-0000-0000-000000000001',
  '37000000-0000-0000-0000-000000000005',
  case when placement_no = 3 then 'canceled' else 'reserved' end::public.placement_status,
  10000,
  'USD',
  'Dental',
  case when placement_no = 5 then 'revision_required' else 'requested' end::public.artwork_status
from generate_series(1, 5) as placement_no;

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
  ('87000000-0000-0000-0000-000000000099', '27000000-0000-0000-0000-000000000002', '57000000-0000-0000-0000-000000000002', '67000000-0000-0000-0000-000000000099', '47000000-0000-0000-0000-000000000002', '77000000-0000-0000-0000-000000000002', '37000000-0000-0000-0000-000000000014', 'reserved', 10000, 'USD', 'Retail', 'requested');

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
  ('97000000-0000-0000-0000-' || lpad(placement_no::text, 12, '0'))::uuid,
  '27000000-0000-0000-0000-000000000001',
  ('87000000-0000-0000-0000-' || lpad(placement_no::text, 12, '0'))::uuid,
  'B5C2B requirement ' || placement_no,
  1,
  '2028-05-02 12:00:00+00',
  '37000000-0000-0000-0000-000000000001'
from generate_series(1, 5) as placement_no;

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
  ('97000000-0000-0000-0000-000000000099', '27000000-0000-0000-0000-000000000002', '87000000-0000-0000-0000-000000000099', 'Other requirement', 1, '2028-05-02 12:00:00+00', '37000000-0000-0000-0000-000000000014');

insert into public.artwork_versions(
  id,
  organization_id,
  artwork_package_id,
  version_number,
  submission_source,
  submitted_by_membership_id
)
values
  ('a7000000-0000-0000-0000-000000000004', '27000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000004', 1, 'staff_entered', '37000000-0000-0000-0000-000000000001'),
  ('a7000000-0000-0000-0000-000000000005', '27000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000005', 1, 'staff_entered', '37000000-0000-0000-0000-000000000001');

update public.artwork_packages
set current_version_id = 'a7000000-0000-0000-0000-000000000005'
where id = '97000000-0000-0000-0000-000000000005';

insert into public.artwork_asset_intakes(
  id,
  organization_id,
  placement_id,
  artwork_package_id,
  created_by_membership_id,
  status,
  asset_role,
  original_filename,
  expected_mime_type,
  expected_byte_size,
  storage_object_path,
  uploaded_mime_type,
  uploaded_byte_size,
  created_at,
  uploaded_at,
  expires_at,
  abandoned_at
)
values
  ('b7000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000001', 'uploaded', 'front_panel', 'uploaded.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000001', 'image/png', 1024, now() - interval '2 hours', now() - interval '1 hour', now() + interval '22 hours', null),
  ('b7000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000001', 'reserved', 'front_panel', 'present.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000002', null, null, now() - interval '1 hour', null, now() + interval '23 hours', null),
  ('b7000000-0000-0000-0000-000000000003', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000001', 'reserved', 'back_panel', 'missing.png', 'image/png', 2048, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000003', null, null, now() - interval '1 hour', null, now() + interval '23 hours', null),
  ('b7000000-0000-0000-0000-000000000004', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000001', 'reserved', 'logo', 'expired.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000004', null, null, now() - interval '25 hours', null, now() - interval '1 hour', null),
  ('b7000000-0000-0000-0000-000000000005', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000001', 'abandoned', 'logo', 'abandoned.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000005', null, null, now() - interval '3 hours', null, now() + interval '21 hours', now() - interval '2 hours'),
  ('b7000000-0000-0000-0000-000000000006', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000001', 'uploaded', 'logo', 'consumed.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000006', 'image/png', 1024, now() - interval '4 hours', now() - interval '3 hours', now() + interval '20 hours', null),
  ('b7000000-0000-0000-0000-000000000007', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000016', 'reserved', 'logo', 'other-owner.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000007', null, null, now() - interval '1 hour', null, now() + interval '23 hours', null),
  ('b7000000-0000-0000-0000-000000000008', '27000000-0000-0000-0000-000000000002', '87000000-0000-0000-0000-000000000099', '97000000-0000-0000-0000-000000000099', '37000000-0000-0000-0000-000000000014', 'uploaded', 'front_panel', 'foreign.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000002/artwork-intakes/b7000000-0000-0000-0000-000000000008', 'image/png', 1024, now() - interval '2 hours', now() - interval '1 hour', now() + interval '22 hours', null),
  ('b7000000-0000-0000-0000-000000000009', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000003', '97000000-0000-0000-0000-000000000003', '37000000-0000-0000-0000-000000000001', 'reserved', 'front_panel', 'canceled.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000009', null, null, now() - interval '1 hour', null, now() + interval '23 hours', null),
  ('b7000000-0000-0000-0000-000000000010', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000004', '97000000-0000-0000-0000-000000000004', '37000000-0000-0000-0000-000000000001', 'reserved', 'front_panel', 'inconsistent.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000010', null, null, now() - interval '1 hour', null, now() + interval '23 hours', null),
  ('b7000000-0000-0000-0000-000000000011', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000005', '97000000-0000-0000-0000-000000000005', '37000000-0000-0000-0000-000000000001', 'uploaded', 'revision', 'revision.pdf', 'application/pdf', 4096, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000011', 'application/pdf', 4096, now() - interval '2 hours', now() - interval '1 hour', now() + interval '22 hours', null),
  ('b7000000-0000-0000-0000-000000000012', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000005', 'reserved', 'sales_copy', 'sales.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000012', null, null, now() - interval '1 hour', null, now() + interval '23 hours', null),
  ('b7000000-0000-0000-0000-000000000013', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000004', 'reserved', 'designer_copy', 'designer.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000013', null, null, now() - interval '1 hour', null, now() + interval '23 hours', null),
  ('b7000000-0000-0000-0000-000000000014', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000001', '37000000-0000-0000-0000-000000000006', 'reserved', 'opportunity_copy', 'opportunity.png', 'image/png', 1024, 'organizations/27000000-0000-0000-0000-000000000001/artwork-intakes/b7000000-0000-0000-0000-000000000014', null, null, now() - interval '1 hour', null, now() + interval '23 hours', null);

update public.artwork_asset_intakes
set
  placement_id = '87000000-0000-0000-0000-000000000004',
  artwork_package_id = '97000000-0000-0000-0000-000000000004',
  status = 'consumed',
  consumed_by_version_id =
    'a7000000-0000-0000-0000-000000000004',
  consumed_at = now() - interval '2 hours'
where id = 'b7000000-0000-0000-0000-000000000006';

insert into storage.objects(bucket_id, name, metadata)
select
  intake.storage_bucket,
  intake.storage_object_path,
  jsonb_build_object(
    'size', intake.expected_byte_size,
    'mimetype', intake.expected_mime_type
  )
from public.artwork_asset_intakes as intake
where intake.id in (
  'b7000000-0000-0000-0000-000000000001',
  'b7000000-0000-0000-0000-000000000002',
  'b7000000-0000-0000-0000-000000000004',
  'b7000000-0000-0000-0000-000000000006',
  'b7000000-0000-0000-0000-000000000009',
  'b7000000-0000-0000-0000-000000000010',
  'b7000000-0000-0000-0000-000000000012',
  'b7000000-0000-0000-0000-000000000013',
  'b7000000-0000-0000-0000-000000000014'
);

-- Caller and placement input validation.
set local role authenticated;
select set_config('request.jwt.claim.sub', '', true);

select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  )$$,
  '28000',
  'AUTH_REQUIRED',
  'missing auth subject is denied'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000012', true);
select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  )$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive profile is denied'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000015', true);
select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000003',
    array[]::uuid[]
  )$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive organization is denied'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000013', true);
select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array[]::uuid[]
  )$$,
  '42501',
  'NOT_AUTHORIZED',
  'active organization mismatch is denied'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000011', true);
select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array[]::uuid[]
  )$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive membership is denied'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000001', true);
select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    null
  )$$,
  '22023',
  'ARTWORK_INTAKE_RECOVERY_INVALID',
  'null placement array is rejected'
);

select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid, null]
  )$$,
  '22023',
  'ARTWORK_INTAKE_RECOVERY_INVALID',
  'null placement array member is rejected'
);

select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array_fill(
      '87000000-0000-0000-0000-000000000001'::uuid,
      array[501]
    )
  )$$,
  '22023',
  'ARTWORK_INTAKE_RECOVERY_INVALID',
  'oversized placement array is rejected'
);

select is(
  (
    select count(*)
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array[]::uuid[]
    )
  ),
  0::bigint,
  'empty placement array returns zero rows'
);

-- Placement authorization matrix. Every eligible actor can see the uploaded
-- workflow row; reserved rows remain separately creator-scoped.
select results_eq(
  $$select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'$$,
  $$values (1::bigint)$$,
  'Owner is eligible'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000002', true);
select results_eq(
  $$select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'$$,
  $$values (1::bigint)$$,
  'Administrator is eligible'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000003', true);
select results_eq(
  $$select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'$$,
  $$values (1::bigint)$$,
  'Sales Manager is eligible'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000004', true);
select results_eq(
  $$select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'$$,
  $$values (1::bigint)$$,
  'Designer is eligible'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000005', true);
select results_eq(
  $$select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'$$,
  $$values (1::bigint)$$,
  'placement-assigned Salesperson is eligible'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000006', true);
select results_eq(
  $$select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'$$,
  $$values (1::bigint)$$,
  'linked-opportunity-assigned Salesperson is eligible'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000009', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  )),
  0::bigint,
  'Finance is excluded'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000010', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  )),
  0::bigint,
  'Advertiser is excluded'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000007', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  )),
  0::bigint,
  'unassigned Salesperson is excluded'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000008', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  )),
  0::bigint,
  'Salesperson assigned to an unrelated opportunity is excluded'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000001', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000099'::uuid]
  )),
  0::bigint,
  'foreign placement input is excluded'
);

select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000002',
    array['87000000-0000-0000-0000-000000000099'::uuid]
  )$$,
  '42501',
  'NOT_AUTHORIZED',
  'caller cannot request another active organization'
);

-- Visibility rules.
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000002', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000001'),
  1::bigint,
  'uploaded intake is visible to another authorized actor'
);

select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'reserved'),
  0::bigint,
  'reserved intakes are hidden from an Administrator noncreator'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000016', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id in (
    'b7000000-0000-0000-0000-000000000002',
    'b7000000-0000-0000-0000-000000000003',
    'b7000000-0000-0000-0000-000000000004'
  )),
  0::bigint,
  'same-organization Owner cannot see another creator reservation'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000001', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000005'),
  0::bigint,
  'abandoned intake is excluded'
);

select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000006'),
  0::bigint,
  'consumed intake is excluded'
);

select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array[
      '87000000-0000-0000-0000-000000000001'::uuid,
      '87000000-0000-0000-0000-000000000001'::uuid
    ]
  )),
  4::bigint,
  'duplicate placement inputs do not duplicate output'
);

select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array[
      '87000000-0000-0000-0000-000000000001'::uuid,
      '87000000-0000-0000-0000-000000000099'::uuid
    ]
  ) where placement_id = '87000000-0000-0000-0000-000000000099'),
  0::bigint,
  'foreign organization rows are excluded'
);

-- Exact object presence and server-calculated capability flags.
select is(
  (
    select jsonb_build_object(
      'present', storage_object_present,
      'retry', can_retry_finalize,
      'abandon', can_abandon,
      'creator', created_by_current_membership
    )
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000002'
  ),
  '{"present":true,"retry":true,"abandon":true,"creator":true}'::jsonb,
  'active creator reservation with exact object can retry and abandon'
);

select is(
  (
    select jsonb_build_object(
      'present', storage_object_present,
      'retry', can_retry_finalize,
      'abandon', can_abandon
    )
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000003'
  ),
  '{"present":false,"retry":false,"abandon":true}'::jsonb,
  'creator reservation without object cannot retry but can abandon'
);

select is(
  (
    select jsonb_build_object(
      'present', storage_object_present,
      'retry', can_retry_finalize,
      'abandon', can_abandon
    )
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000004'
  ),
  '{"present":true,"retry":false,"abandon":true}'::jsonb,
  'expired creator reservation reports presence but cannot retry'
);

select is(
  (
    select can_retry_finalize
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000003'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000009'
  ),
  false,
  'canceled placement cannot retry finalization'
);

select is(
  (
    select can_retry_finalize
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000004'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000010'
  ),
  false,
  'inconsistent package cannot retry finalization'
);

select is(
  (
    select can_abandon
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000002'
  ),
  true,
  'exact creator can abandon an active reservation'
);

select is(
  (
    select can_abandon
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000004'
  ),
  true,
  'exact creator can abandon an expired reservation'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000002', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where can_abandon),
  0::bigint,
  'noncreator receives no abandonment capability'
);

-- Reserved creator cleanup remains discoverable after role authorization is
-- revoked, while uploaded workflow rows remain authorization-scoped.
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000004', true);
select is(
  (
    select jsonb_build_object(
      'creator', created_by_current_membership,
      'retry', can_retry_finalize,
      'abandon', can_abandon
    )
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000013'
  ),
  '{"creator":true,"retry":true,"abandon":true}'::jsonb,
  'currently authorized Designer creator can discover, retry, and abandon'
);

reset role;
update public.organization_memberships
set role = 'finance'
where id = '37000000-0000-0000-0000-000000000004';

set local role authenticated;
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000004', true);
select is(
  (
    select jsonb_build_object(
      'creator', created_by_current_membership,
      'present', storage_object_present,
      'retry', can_retry_finalize,
      'abandon', can_abandon
    )
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000013'
  ),
  '{"creator":true,"present":true,"retry":false,"abandon":true}'::jsonb,
  'role-revoked Designer retains exact reserved cleanup without retry'
);

select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'),
  0::bigint,
  'role-revoked Designer cannot see uploaded workflow rows'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000002', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000013'),
  0::bigint,
  'same-organization Administrator does not inherit Designer creator cleanup'
);

reset role;
update public.organization_memberships
set role = 'designer'
where id = '37000000-0000-0000-0000-000000000004';

-- Placement-assignment revocation preserves only the exact creator reservation.
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000005', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000012'),
  1::bigint,
  'currently assigned creator sees their reservation'
);

reset role;
update public.placements
set assigned_membership_id = '37000000-0000-0000-0000-000000000007'
where id = '87000000-0000-0000-0000-000000000001';

set local role authenticated;
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000005', true);
select is(
  (
    select jsonb_build_object(
      'creator', created_by_current_membership,
      'retry', can_retry_finalize,
      'abandon', can_abandon
    )
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000012'
  ),
  '{"creator":true,"retry":false,"abandon":true}'::jsonb,
  'placement-assignment-revoked creator retains cleanup without retry'
);

select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'),
  0::bigint,
  'placement-assignment-revoked creator cannot see uploaded workflow rows'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000007', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000012'),
  0::bigint,
  'replacement placement assignee does not inherit creator cleanup'
);

reset role;
update public.placements
set assigned_membership_id = '37000000-0000-0000-0000-000000000005'
where id = '87000000-0000-0000-0000-000000000001';

-- Linked-opportunity assignment has the same split visibility contract.
set local role authenticated;
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000006', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000014'
    and can_retry_finalize
    and can_abandon),
  1::bigint,
  'linked-opportunity-assigned creator can initially retry and abandon'
);

reset role;
update public.opportunities
set assigned_membership_id = '37000000-0000-0000-0000-000000000008'
where id = '77000000-0000-0000-0000-000000000001';

set local role authenticated;
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000006', true);
select is(
  (
    select jsonb_build_object(
      'creator', created_by_current_membership,
      'retry', can_retry_finalize,
      'abandon', can_abandon
    )
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000014'
  ),
  '{"creator":true,"retry":false,"abandon":true}'::jsonb,
  'linked-opportunity-assignment-revoked creator retains cleanup without retry'
);

select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_status = 'uploaded'),
  0::bigint,
  'linked-opportunity-assignment-revoked creator cannot see uploaded rows'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000008', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000014'),
  0::bigint,
  'replacement opportunity assignee does not inherit creator cleanup'
);

reset role;
update public.opportunities
set assigned_membership_id = '37000000-0000-0000-0000-000000000006'
where id = '77000000-0000-0000-0000-000000000001';

-- Inactive creator membership cannot discover or abandon the reservation.
update public.organization_memberships
set status = 'archived'
where id = '37000000-0000-0000-0000-000000000004';

set local role authenticated;
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000002', true);
select is(
  (select count(*) from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  ) where intake_id = 'b7000000-0000-0000-0000-000000000013'),
  0::bigint,
  'inactive creator reservation is not returned to another member'
);

select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000004', true);
select throws_ok(
  $$select * from public.get_artwork_asset_intake_recovery(
    '27000000-0000-0000-0000-000000000001',
    array['87000000-0000-0000-0000-000000000001'::uuid]
  )$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive creator cannot obtain recovery rows'
);

select throws_ok(
  $$select * from public.abandon_artwork_asset_intake(
    '27000000-0000-0000-0000-000000000001',
    'b7000000-0000-0000-0000-000000000013'
  )$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive creator remains denied by abandonment RPC'
);

-- Authorized uploaded visibility and exact presence remain unchanged.
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000002', true);
select is(
  (
    select storage_object_present
    from public.get_artwork_asset_intake_recovery(
      '27000000-0000-0000-0000-000000000001',
      array['87000000-0000-0000-0000-000000000001'::uuid]
    )
    where intake_id = 'b7000000-0000-0000-0000-000000000001'
  ),
  true,
  'uploaded row reports only exact-object presence'
);

-- Recovery reads are non-mutating across all in-scope relations.
reset role;
create temporary table b5c2b_recovery_snapshot as
select
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.artwork_asset_intakes as row_data) as intakes,
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from storage.objects as row_data
   where row_data.bucket_id = 'artwork-assets') as storage_objects,
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.placements as row_data) as placements,
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.artwork_versions as row_data) as versions,
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.artwork_assets as row_data) as assets,
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.audit_events as row_data) as audits;

set local role authenticated;
select set_config('request.jwt.claim.sub', '17000000-0000-0000-0000-000000000001', true);
select count(*)
from public.get_artwork_asset_intake_recovery(
  '27000000-0000-0000-0000-000000000001',
  array[
    '87000000-0000-0000-0000-000000000001'::uuid,
    '87000000-0000-0000-0000-000000000003'::uuid,
    '87000000-0000-0000-0000-000000000004'::uuid,
    '87000000-0000-0000-0000-000000000005'::uuid
  ]
);

reset role;
select is(
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.artwork_asset_intakes as row_data),
  (select intakes from b5c2b_recovery_snapshot),
  'recovery RPC does not mutate intake rows'
);

select is(
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from storage.objects as row_data
   where row_data.bucket_id = 'artwork-assets'),
  (select storage_objects from b5c2b_recovery_snapshot),
  'recovery RPC does not mutate Storage objects'
);

select is(
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.placements as row_data),
  (select placements from b5c2b_recovery_snapshot),
  'recovery RPC does not mutate placement state'
);

select is(
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.artwork_versions as row_data),
  (select versions from b5c2b_recovery_snapshot),
  'recovery RPC does not mutate artwork versions'
);

select is(
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.artwork_assets as row_data),
  (select assets from b5c2b_recovery_snapshot),
  'recovery RPC does not mutate artwork assets'
);

select is(
  (select jsonb_agg(to_jsonb(row_data) order by row_data.id)
   from public.audit_events as row_data),
  (select audits from b5c2b_recovery_snapshot),
  'recovery RPC does not create audits'
);

select * from finish();
rollback;

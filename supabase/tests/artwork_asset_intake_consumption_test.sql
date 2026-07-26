begin;
create extension if not exists pgtap;

select plan(84);

-- Schema and RPC contract.
select col_type_is(
  'public',
  'artwork_asset_intakes',
  'consumed_by_version_id',
  'uuid',
  'consumed version link has the exact uuid type'
);
select col_type_is(
  'public',
  'artwork_asset_intakes',
  'consumed_at',
  'timestamp with time zone',
  'consumed timestamp has the exact timestamptz type'
);
select ok(
  (
    select not attribute.attnotnull
    from pg_catalog.pg_attribute as attribute
    where attribute.attrelid =
      'public.artwork_asset_intakes'::regclass
      and attribute.attname = 'consumed_by_version_id'
  ),
  'consumed version link is nullable'
);
select ok(
  (
    select not attribute.attnotnull
    from pg_catalog.pg_attribute as attribute
    where attribute.attrelid =
      'public.artwork_asset_intakes'::regclass
      and attribute.attname = 'consumed_at'
  ),
  'consumed timestamp is nullable'
);
select ok(
  (
    select pg_catalog.pg_get_constraintdef(constraint_row.oid)
      ~ 'FOREIGN KEY \(organization_id, consumed_by_version_id, artwork_package_id\) REFERENCES artwork_versions\(organization_id, id, artwork_package_id\)'
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
      'public.artwork_asset_intakes'::regclass
      and constraint_row.conname =
        'artwork_asset_intakes_consumed_version_fk'
  ),
  'consumed version link is composite across organization and package'
);
select ok(
  (
    select pg_catalog.pg_get_constraintdef(constraint_row.oid)
      like '%consumed_by_version_id IS NOT NULL%'
      and pg_catalog.pg_get_constraintdef(constraint_row.oid)
        like '%consumed_at IS NOT NULL%'
      and pg_catalog.pg_get_constraintdef(constraint_row.oid)
        like '%status = ''consumed''%'
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
      'public.artwork_asset_intakes'::regclass
      and constraint_row.conname =
        'artwork_asset_intakes_upload_state_check'
  ),
  'lifecycle constraint includes complete consumed-state requirements'
);
select has_function(
  'public',
  'consume_artwork_asset_intakes_into_version',
  array['uuid', 'uuid', 'uuid[]', 'text', 'text'],
  'trusted intake consumption RPC has the exact overload'
);
select function_returns(
  'public',
  'consume_artwork_asset_intakes_into_version',
  array['uuid', 'uuid', 'uuid[]', 'text', 'text'],
  'setof record',
  'trusted intake consumption RPC returns an authoritative record'
);
select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[6:10]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[6:10])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.consume_artwork_asset_intakes_into_version(uuid,uuid,uuid[],text,text)'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'version_id',
      'version_number',
      'consumed_intake_count',
      'artwork_status',
      'replayed'
    ]::text[]),
    'types',
    to_jsonb(array[
      'uuid',
      'integer',
      'integer',
      'text',
      'boolean'
    ]::text[])
  ),
  'consumption RPC return columns and types are exact'
);
select is_definer(
  'public',
  'consume_artwork_asset_intakes_into_version',
  array['uuid', 'uuid', 'uuid[]', 'text', 'text'],
  'consumption RPC is security definer'
);
select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.consume_artwork_asset_intakes_into_version(uuid,uuid,uuid[],text,text)'::regprocedure
  ),
  array['search_path=""']::text[],
  'consumption RPC has an empty search path'
);
select ok(
  (
    select role_row.rolname = 'postgres' and role_row.rolbypassrls
    from pg_catalog.pg_proc as routine
    join pg_catalog.pg_roles as role_row
      on role_row.oid = routine.proowner
    where routine.oid =
      'public.consume_artwork_asset_intakes_into_version(uuid,uuid,uuid[],text,text)'::regprocedure
  ),
  'consumption RPC deliberately runs as the BYPASSRLS database owner'
);
select ok(
  not has_function_privilege(
    'public',
    'public.consume_artwork_asset_intakes_into_version(uuid,uuid,uuid[],text,text)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute consumption RPC'
);
select function_privs_are(
  'public',
  'consume_artwork_asset_intakes_into_version',
  array['uuid', 'uuid', 'uuid[]', 'text', 'text'],
  'anon',
  array[]::text[],
  'anon cannot execute consumption RPC'
);
select function_privs_are(
  'public',
  'consume_artwork_asset_intakes_into_version',
  array['uuid', 'uuid', 'uuid[]', 'text', 'text'],
  'authenticated',
  array['EXECUTE'],
  'authenticated alone can execute consumption RPC'
);

select ok(
  (
    with definition as (
      select regexp_replace(
        pg_catalog.pg_get_functiondef(
          'public.finalize_artwork_asset_intake(uuid,uuid)'::regprocedure
        ),
        '\s+',
        ' ',
        'g'
      ) as source
    )
    select
      position(
        'select placement.* into v_placement from public.placements as placement'
        in source
      ) > 0
      and position(
        'select placement.* into v_placement from public.placements as placement'
        in source
      ) < position(
        'select intake.* into v_intake from public.artwork_asset_intakes as intake'
        in source
      )
    from definition
  ),
  'finalization locks placement before its authoritative intake lock'
);

select ok(
  (
    with definition as (
      select regexp_replace(
        pg_catalog.pg_get_functiondef(
          'public.consume_artwork_asset_intakes_into_version(uuid,uuid,uuid[],text,text)'::regprocedure
        ),
        '\s+',
        ' ',
        'g'
      ) as source
    )
    select
      position(
        'select placement.* into v_placement from public.placements as placement'
        in source
      ) > 0
      and position(
        'select placement.* into v_placement from public.placements as placement'
        in source
      ) < position(
        'perform intake.id from public.artwork_asset_intakes as intake'
        in source
      )
    from definition
  ),
  'consumption continues to lock placement before selected intakes'
);

set local role authenticated;
select throws_ok(
  $$update public.artwork_asset_intakes set consumed_at = now()$$,
  '42501',
  null,
  'authenticated direct intake updates remain denied'
);
reset role;

-- A compact, isolated organization graph supports every authorization, state,
-- Storage, replay, and atomicity case below.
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
  'b5c3a-user-' || user_no || '@example.com',
  'x',
  '{}',
  now(),
  now()
from generate_series(1, 14) as user_no;

insert into public.organizations(id, name, status)
values
  ('27000000-0000-0000-0000-000000000001', 'Atlas B5C3A', 'active'),
  ('27000000-0000-0000-0000-000000000002', 'Atlas B5C3A Other', 'active'),
  ('27000000-0000-0000-0000-000000000003', 'Atlas B5C3A Archived', 'archived');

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
  ('37000000-0000-0000-0000-000000000008', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000008', 'finance', 'active'),
  ('37000000-0000-0000-0000-000000000009', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000009', 'advertiser', 'active'),
  ('37000000-0000-0000-0000-000000000010', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000010', 'owner', 'archived'),
  ('37000000-0000-0000-0000-000000000011', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000011', 'owner', 'active'),
  ('37000000-0000-0000-0000-000000000012', '27000000-0000-0000-0000-000000000001', '17000000-0000-0000-0000-000000000012', 'owner', 'active'),
  ('37000000-0000-0000-0000-000000000013', '27000000-0000-0000-0000-000000000002', '17000000-0000-0000-0000-000000000013', 'owner', 'active'),
  ('37000000-0000-0000-0000-000000000014', '27000000-0000-0000-0000-000000000003', '17000000-0000-0000-0000-000000000014', 'owner', 'active');

insert into public.profiles(
  id,
  normalized_email,
  active_organization_id,
  status
)
select
  ('17000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b5c3a-user-' || user_no || '@example.com',
  case
    when user_no in (12, 13) then
      '27000000-0000-0000-0000-000000000002'::uuid
    when user_no = 14 then
      '27000000-0000-0000-0000-000000000003'::uuid
    else
      '27000000-0000-0000-0000-000000000001'::uuid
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
  ('47000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', 'B5C3A Advertiser', 'b5c3a advertiser', 'Dental'),
  ('47000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000002', 'B5C3A Other', 'b5c3a other', 'Retail'),
  ('47000000-0000-0000-0000-000000000003', '27000000-0000-0000-0000-000000000003', 'B5C3A Archived', 'b5c3a archived', 'Retail');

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
  ('57000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000001', 'B5C3A Campaign', 'A', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 40, 10000, false, 'selling'),
  ('57000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000002', 'B5C3A Other Campaign', 'B', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 1, 10000, false, 'selling'),
  ('57000000-0000-0000-0000-000000000003', '27000000-0000-0000-0000-000000000003', 'B5C3A Archived Campaign', 'C', 'Postcard', 'USD', '2028-05-05', '2028-05-01', '2028-05-02', '2028-05-03', '2028-05-04', 100, 0, 0, 1, 10000, false, 'selling');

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
  ('77000000-0000-0000-0000-000000000002', '27000000-0000-0000-0000-000000000002', '47000000-0000-0000-0000-000000000002', '57000000-0000-0000-0000-000000000002', '37000000-0000-0000-0000-000000000013', 'reserved'),
  ('77000000-0000-0000-0000-000000000003', '27000000-0000-0000-0000-000000000003', '47000000-0000-0000-0000-000000000003', '57000000-0000-0000-0000-000000000003', '37000000-0000-0000-0000-000000000014', 'reserved');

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
  ('67000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '27000000-0000-0000-0000-000000000001',
  '57000000-0000-0000-0000-000000000001',
  'B5C3A Slot ' || case_no,
  'B5C3A',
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
  ('67000000-0000-0000-0000-000000000098', '27000000-0000-0000-0000-000000000002', '57000000-0000-0000-0000-000000000002', 'B5C3A Other Slot', 'Other', 'reserved', 10000, 'USD'),
  ('67000000-0000-0000-0000-000000000099', '27000000-0000-0000-0000-000000000003', '57000000-0000-0000-0000-000000000003', 'B5C3A Archived Slot', 'Other', 'reserved', 10000, 'USD');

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
  ('87000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '27000000-0000-0000-0000-000000000001',
  '57000000-0000-0000-0000-000000000001',
  ('67000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '47000000-0000-0000-0000-000000000001',
  '77000000-0000-0000-0000-000000000001',
  '37000000-0000-0000-0000-000000000005',
  case when case_no = 20 then 'canceled' else 'reserved' end::public.placement_status,
  10000,
  'USD',
  'Dental',
  case
    when case_no in (8, 18, 19) then 'revision_required'
    when case_no = 21 then 'not_requested'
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
  ('87000000-0000-0000-0000-000000000098', '27000000-0000-0000-0000-000000000002', '57000000-0000-0000-0000-000000000002', '67000000-0000-0000-0000-000000000098', '47000000-0000-0000-0000-000000000002', '77000000-0000-0000-0000-000000000002', '37000000-0000-0000-0000-000000000013', 'reserved', 10000, 'USD', 'Retail', 'requested'),
  ('87000000-0000-0000-0000-000000000099', '27000000-0000-0000-0000-000000000003', '57000000-0000-0000-0000-000000000003', '67000000-0000-0000-0000-000000000099', '47000000-0000-0000-0000-000000000003', '77000000-0000-0000-0000-000000000003', '37000000-0000-0000-0000-000000000014', 'reserved', 10000, 'USD', 'Retail', 'requested');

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
  ('97000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '27000000-0000-0000-0000-000000000001',
  ('87000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  'B5C3A requirement ' || case_no,
  case when case_no = 7 then 2 else 1 end,
  '2028-05-02 12:00:00+00',
  '37000000-0000-0000-0000-000000000001'
from generate_series(1, 40) as case_no;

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
  ('97000000-0000-0000-0000-000000000098', '27000000-0000-0000-0000-000000000002', '87000000-0000-0000-0000-000000000098', 'Other requirement', 1, '2028-05-02 12:00:00+00', '37000000-0000-0000-0000-000000000013'),
  ('97000000-0000-0000-0000-000000000099', '27000000-0000-0000-0000-000000000003', '87000000-0000-0000-0000-000000000099', 'Archived requirement', 1, '2028-05-02 12:00:00+00', '37000000-0000-0000-0000-000000000014');

create function pg_temp.b5c3a_intake_id(
  p_placement_no integer,
  p_intake_no integer default 1
)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select (
    'c7000000-0000-0000-0000-'
    || lpad((p_placement_no * 100 + p_intake_no)::text, 12, '0')
  )::uuid
$$;

create function pg_temp.b5c3a_path(p_intake_id uuid)
returns text
language sql
immutable
set search_path = ''
as $$
  select
    'organizations/27000000-0000-0000-0000-000000000001'
    || '/artwork-intakes/' || p_intake_id::text
$$;

-- Valid first-version and revision histories used by state and replay cases.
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
  ('a7000000-0000-0000-0000-000000000008', '27000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000008', 1, 'staff_entered', '37000000-0000-0000-0000-000000000001', 'Prior revision'),
  ('a7000000-0000-0000-0000-000000000016', '27000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000016', 1, 'staff_entered', '37000000-0000-0000-0000-000000000001', 'Unexpected requested history'),
  ('a7000000-0000-0000-0000-000000000017', '27000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-000000000017', 1, 'staff_entered', '37000000-0000-0000-0000-000000000001', 'Unexpected requested pointer');

insert into public.artwork_assets(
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
  ('27000000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000008', 'prior', 'artwork-assets', 'historical/revision-8.png', 'prior.png', 'image/png', 1),
  ('27000000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000016', 'prior', 'artwork-assets', 'historical/requested-16.png', 'prior.png', 'image/png', 1),
  ('27000000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000017', 'prior', 'artwork-assets', 'historical/requested-17.png', 'prior.png', 'image/png', 1);

update public.artwork_packages
set current_version_id = case id
  when '97000000-0000-0000-0000-000000000008' then
    'a7000000-0000-0000-0000-000000000008'::uuid
  when '97000000-0000-0000-0000-000000000017' then
    'a7000000-0000-0000-0000-000000000017'::uuid
end
where id in (
  '97000000-0000-0000-0000-000000000008',
  '97000000-0000-0000-0000-000000000017'
);

-- One ordinary uploaded intake per local placement.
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
  metadata,
  storage_object_path,
  uploaded_mime_type,
  uploaded_byte_size,
  uploaded_at,
  abandoned_at,
  expires_at
)
select
  pg_temp.b5c3a_intake_id(case_no),
  '27000000-0000-0000-0000-000000000001',
  ('87000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  ('97000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  case when case_no in (7, 24) then
    '37000000-0000-0000-0000-000000000003'::uuid
  else
    '37000000-0000-0000-0000-000000000001'::uuid
  end,
  case
    when case_no = 13 then 'reserved'
    when case_no = 14 then 'abandoned'
    else 'uploaded'
  end,
  'front',
  'placement-' || case_no || '-front.png',
  'image/png',
  1024,
  jsonb_build_object('width_px', 1200 + case_no),
  pg_temp.b5c3a_path(pg_temp.b5c3a_intake_id(case_no)),
  case when case_no in (13, 14) then null else 'image/png' end,
  case when case_no in (13, 14) then null else 1024 end,
  case when case_no in (13, 14) then null else now() end,
  case when case_no = 14 then now() else null end,
  now() + interval '24 hours'
from generate_series(1, 40) as case_no;

-- Extra intakes exercise required counts, input order, mixed creators, mixed
-- state, unselected preservation, and replay set equality.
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
  metadata,
  storage_object_path,
  uploaded_mime_type,
  uploaded_byte_size,
  uploaded_at,
  expires_at
)
values
  (pg_temp.b5c3a_intake_id(7, 2), '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000007', '97000000-0000-0000-0000-000000000007', '37000000-0000-0000-0000-000000000004', 'uploaded', 'back', 'placement-7-back.pdf', 'application/pdf', 2048, '{"page_count":2}'::jsonb, pg_temp.b5c3a_path(pg_temp.b5c3a_intake_id(7, 2)), 'application/pdf', 2048, now(), now() + interval '24 hours'),
  (pg_temp.b5c3a_intake_id(7, 3), '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000007', '97000000-0000-0000-0000-000000000007', '37000000-0000-0000-0000-000000000002', 'uploaded', 'alternate', 'placement-7-alt.png', 'image/png', 512, '{}'::jsonb, pg_temp.b5c3a_path(pg_temp.b5c3a_intake_id(7, 3)), 'image/png', 512, now(), now() + interval '24 hours'),
  (pg_temp.b5c3a_intake_id(15, 2), '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000015', '97000000-0000-0000-0000-000000000015', '37000000-0000-0000-0000-000000000001', 'reserved', 'back', 'placement-15-back.png', 'image/png', 1024, '{}'::jsonb, pg_temp.b5c3a_path(pg_temp.b5c3a_intake_id(15, 2)), null, null, null, now() + interval '24 hours'),
  (pg_temp.b5c3a_intake_id(24, 2), '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000024', '97000000-0000-0000-0000-000000000024', '37000000-0000-0000-0000-000000000004', 'uploaded', 'back', 'placement-24-back.png', 'image/png', 1024, '{"height_px":800}'::jsonb, pg_temp.b5c3a_path(pg_temp.b5c3a_intake_id(24, 2)), 'image/png', 1024, now(), now() + interval '24 hours'),
  (pg_temp.b5c3a_intake_id(24, 3), '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000024', '97000000-0000-0000-0000-000000000024', '37000000-0000-0000-0000-000000000002', 'uploaded', 'alternate', 'placement-24-alt.png', 'image/png', 1024, '{}'::jsonb, pg_temp.b5c3a_path(pg_temp.b5c3a_intake_id(24, 3)), 'image/png', 1024, now(), now() + interval '24 hours');

-- One foreign intake has the same safe behavior as a nonexistent ID.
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
  uploaded_at,
  expires_at
)
values (
  'c7000000-0000-0000-0000-000000009801',
  '27000000-0000-0000-0000-000000000002',
  '87000000-0000-0000-0000-000000000098',
  '97000000-0000-0000-0000-000000000098',
  '37000000-0000-0000-0000-000000000013',
  'uploaded',
  'front',
  'foreign.png',
  'image/png',
  1024,
  'organizations/27000000-0000-0000-0000-000000000002/artwork-intakes/c7000000-0000-0000-0000-000000009801',
  'image/png',
  1024,
  now(),
  now() + interval '24 hours'
);

insert into storage.objects(bucket_id, name, metadata)
select
  intake.storage_bucket,
  intake.storage_object_path,
  case
    when intake.placement_id = '87000000-0000-0000-0000-000000000010'
      then '{"size":2048,"mimetype":"image/png"}'::jsonb
    when intake.placement_id = '87000000-0000-0000-0000-000000000011'
      then '{"size":1024,"mimetype":"image/jpeg"}'::jsonb
    when intake.placement_id = '87000000-0000-0000-0000-000000000012'
      then '{"size":"not-a-number","mimetype":"image/png"}'::jsonb
    else jsonb_build_object(
      'size', intake.uploaded_byte_size,
      'mimetype', upper(intake.uploaded_mime_type)
    )
  end
from public.artwork_asset_intakes as intake
where intake.status = 'uploaded'
  and intake.placement_id not in (
    '87000000-0000-0000-0000-000000000009',
    '87000000-0000-0000-0000-000000000028'
  );

insert into storage.buckets(id, name, public)
values ('wrong-artwork-assets', 'wrong-artwork-assets', false);
insert into storage.objects(bucket_id, name, metadata)
select
  'wrong-artwork-assets',
  intake.storage_object_path,
  '{"size":1024,"mimetype":"image/png"}'::jsonb
from public.artwork_asset_intakes as intake
where intake.id = pg_temp.b5c3a_intake_id(28);
insert into storage.objects(bucket_id, name, metadata)
select
  intake.storage_bucket,
  intake.storage_object_path || '-wrong',
  '{"size":1024,"mimetype":"image/png"}'::jsonb
from public.artwork_asset_intakes as intake
where intake.id = pg_temp.b5c3a_intake_id(9);

-- Lifecycle contradictions and the composite version relationship reject
-- partial or cross-package consumption links.
select throws_ok(
  format(
    $$update public.artwork_asset_intakes
      set consumed_at = now()
      where id = %L::uuid$$,
    pg_temp.b5c3a_intake_id(13)::text
  ),
  '23514',
  null,
  'reserved intake rejects a partial consumed timestamp'
);
select throws_ok(
  format(
    $$update public.artwork_asset_intakes
      set status = 'consumed',
          consumed_by_version_id = 'a7000000-0000-0000-0000-000000000008',
          consumed_at = now()
      where id = %L::uuid$$,
    pg_temp.b5c3a_intake_id(7, 3)::text
  ),
  '23503',
  null,
  'intake cannot link to a version from another package'
);
select throws_ok(
  format(
    $$update public.artwork_asset_intakes
      set status = 'consumed',
          consumed_by_version_id = null,
          consumed_at = now()
      where id = %L::uuid$$,
    pg_temp.b5c3a_intake_id(7, 3)::text
  ),
  '23514',
  null,
  'consumed intake rejects a missing version link'
);

-- Authentication, role, membership, profile, active-organization, tenant, and
-- assignment enforcement. None of these calls may write.
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000025',
      array[%L::uuid],
      'staff_entered',
      null
    )$$,
    pg_temp.b5c3a_intake_id(25)::text
  ),
  '28000',
  'AUTH_REQUIRED',
  'consumption requires authentication'
);

create temporary table b5c3a_authorization_denials(
  user_id uuid,
  org_id uuid,
  placement_id uuid,
  intake_id uuid,
  label text
);
insert into b5c3a_authorization_denials
values
  ('17000000-0000-0000-0000-000000000008', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000025', pg_temp.b5c3a_intake_id(25), 'finance is denied'),
  ('17000000-0000-0000-0000-000000000009', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000025', pg_temp.b5c3a_intake_id(25), 'advertiser is denied'),
  ('17000000-0000-0000-0000-000000000007', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000025', pg_temp.b5c3a_intake_id(25), 'unassigned and unrelated-opportunity salesperson is denied'),
  ('17000000-0000-0000-0000-000000000010', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000025', pg_temp.b5c3a_intake_id(25), 'inactive membership is denied'),
  ('17000000-0000-0000-0000-000000000011', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000025', pg_temp.b5c3a_intake_id(25), 'inactive profile is denied'),
  ('17000000-0000-0000-0000-000000000012', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000025', pg_temp.b5c3a_intake_id(25), 'wrong active organization is denied'),
  ('17000000-0000-0000-0000-000000000013', '27000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000025', pg_temp.b5c3a_intake_id(25), 'foreign organization member is denied'),
  ('17000000-0000-0000-0000-000000000001', '27000000-0000-0000-0000-000000000002', '87000000-0000-0000-0000-000000000098', 'c7000000-0000-0000-0000-000000009801', 'caller cannot switch to a foreign organization');
grant select on b5c3a_authorization_denials to authenticated;

set local role authenticated;
select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select *
      from public.consume_artwork_asset_intakes_into_version(
        (select %L::uuid from auth_context),
        %L::uuid,
        array[%L::uuid],
        'staff_entered',
        null
      )
    $sql$,
    denial.user_id::text,
    denial.org_id::text,
    denial.placement_id::text,
    denial.intake_id::text
  ),
  '42501',
  'NOT_AUTHORIZED',
  denial.label
)
from b5c3a_authorization_denials as denial;
reset role;

select results_eq(
  $$select
      placement.artwork_status,
      count(version.id),
      intake.status
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
    join public.artwork_asset_intakes as intake
      on intake.placement_id = placement.id
    left join public.artwork_versions as version
      on version.artwork_package_id = package.id
    where placement.id = '87000000-0000-0000-0000-000000000025'
    group by placement.artwork_status, intake.status$$,
  $$values ('requested'::public.artwork_status, 0::bigint, 'uploaded'::text)$$,
  'authorization denials leave the complete workflow unchanged'
);

-- Six independently successful authorization paths.
create temporary table b5c3a_authorization_success(
  user_id uuid,
  placement_no integer,
  label text
);
insert into b5c3a_authorization_success
values
  ('17000000-0000-0000-0000-000000000001', 1, 'owner may consume'),
  ('17000000-0000-0000-0000-000000000002', 2, 'administrator may consume'),
  ('17000000-0000-0000-0000-000000000003', 3, 'sales manager may consume'),
  ('17000000-0000-0000-0000-000000000004', 4, 'designer may consume'),
  ('17000000-0000-0000-0000-000000000005', 5, 'placement-assigned salesperson may consume'),
  ('17000000-0000-0000-0000-000000000006', 6, 'linked-opportunity-assigned salesperson may consume');
grant select on b5c3a_authorization_success to authenticated;

set local role authenticated;
select lives_ok(
  format(
    $sql$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select *
      from public.consume_artwork_asset_intakes_into_version(
        (select '27000000-0000-0000-0000-000000000001'::uuid from auth_context),
        %L::uuid,
        array[%L::uuid],
        'staff_entered',
        null
      )
    $sql$,
    allowed.user_id::text,
    ('87000000-0000-0000-0000-' || lpad(allowed.placement_no::text, 12, '0')),
    pg_temp.b5c3a_intake_id(allowed.placement_no)::text
  ),
  allowed.label
)
from b5c3a_authorization_success as allowed;
reset role;

select is(
  (
    select count(*)
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
    join public.artwork_versions as version
      on version.id = package.current_version_id
    join public.artwork_asset_intakes as intake
      on intake.consumed_by_version_id = version.id
    where placement.id between
      '87000000-0000-0000-0000-000000000001'
      and '87000000-0000-0000-0000-000000000006'
      and placement.artwork_status = 'received'
      and intake.status = 'consumed'
  ),
  6::bigint,
  'all six currently authorized actor classes complete consumption'
);

-- Array, submission source, notes, and required-count validation.
set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000026',
    null,
    'staff_entered',
    null
  )$$,
  '22023',
  'ARTWORK_INTAKE_INVALID',
  'null intake array is rejected'
);
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000026',
    array[]::uuid[],
    'staff_entered',
    null
  )$$,
  '22023',
  'ARTWORK_INTAKE_INVALID',
  'empty intake array is rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000026',
      array_fill(%L::uuid, array[51]),
      'staff_entered',
      null
    )$$,
    pg_temp.b5c3a_intake_id(26)::text
  ),
  '22023',
  'ARTWORK_INTAKE_INVALID',
  'more than fifty intake IDs are rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000026',
      array[%L::uuid, null],
      'staff_entered',
      null
    )$$,
    pg_temp.b5c3a_intake_id(26)::text
  ),
  '22023',
  'ARTWORK_INTAKE_INVALID',
  'null intake array member is rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000026',
      array[%1$L::uuid, %1$L::uuid],
      'staff_entered',
      null
    )$$,
    pg_temp.b5c3a_intake_id(26)::text
  ),
  '22023',
  'ARTWORK_INTAKE_INVALID',
  'duplicate intake IDs are rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000026',
      array[%L::uuid],
      'email',
      null
    )$$,
    pg_temp.b5c3a_intake_id(26)::text
  ),
  '22023',
  'ARTWORK_INTAKE_INVALID',
  'invalid submission source is rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000026',
      array[%L::uuid],
      'staff_entered',
      '   '
    )$$,
    pg_temp.b5c3a_intake_id(26)::text
  ),
  '22023',
  'ARTWORK_INTAKE_INVALID',
  'blank normalized notes are rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000026',
      array[%L::uuid],
      'staff_entered',
      repeat('x', 2001)
    )$$,
    pg_temp.b5c3a_intake_id(26)::text
  ),
  '22023',
  'ARTWORK_INTAKE_INVALID',
  'overlong normalized notes are rejected'
);
reset role;

select results_eq(
  $$select placement.artwork_status, count(version.id), intake.status
    from public.placements as placement
    join public.artwork_packages as package on package.placement_id = placement.id
    join public.artwork_asset_intakes as intake on intake.placement_id = placement.id
    left join public.artwork_versions as version on version.artwork_package_id = package.id
    where placement.id = '87000000-0000-0000-0000-000000000026'
    group by placement.artwork_status, intake.status$$,
  $$values ('requested'::public.artwork_status, 0::bigint, 'uploaded'::text)$$,
  'all invalid top-level inputs produce no writes'
);

-- Intake identity/state integrity and no partial subset consumption.
set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000001';
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000026',
      array[%L::uuid],
      'staff_entered',
      null
    )$$,
    'c7000000-0000-0000-0000-000000999999'
  ),
  '22023',
  'ARTWORK_INTAKE_NOT_FOUND',
  'nonexistent intake is safely rejected'
);
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000026',
    array['c7000000-0000-0000-0000-000000009801'::uuid],
    'staff_entered',
    null
  )$$,
  '22023',
  'ARTWORK_INTAKE_NOT_FOUND',
  'foreign intake is indistinguishably rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000026',
      array[%L::uuid],
      'staff_entered',
      null
    )$$,
    pg_temp.b5c3a_intake_id(22)::text
  ),
  '22023',
  'ARTWORK_INTAKE_NOT_FOUND',
  'intake from another placement and package is rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000013',
      array[%L::uuid],
      'staff_entered',
      null
    )$$,
    pg_temp.b5c3a_intake_id(13)::text
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'reserved intake is rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000014',
      array[%L::uuid],
      'staff_entered',
      null
    )$$,
    pg_temp.b5c3a_intake_id(14)::text
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'abandoned intake is rejected'
);
select throws_ok(
  format(
    $$select * from public.consume_artwork_asset_intakes_into_version(
      '27000000-0000-0000-0000-000000000001',
      '87000000-0000-0000-0000-000000000015',
      array[%L::uuid, %L::uuid],
      'staff_entered',
      null
    )$$,
    pg_temp.b5c3a_intake_id(15)::text,
    pg_temp.b5c3a_intake_id(15, 2)::text
  ),
  '55000',
  'ARTWORK_INTAKE_STATE_CONFLICT',
  'mixed valid and reserved list rejects the complete operation'
);
reset role;

select results_eq(
  $$select
      count(version.id),
      count(*) filter (where intake.status = 'consumed')
    from public.placements as placement
    join public.artwork_packages as package on package.placement_id = placement.id
    join public.artwork_asset_intakes as intake on intake.placement_id = placement.id
    left join public.artwork_versions as version on version.artwork_package_id = package.id
    where placement.id in (
      '87000000-0000-0000-0000-000000000013',
      '87000000-0000-0000-0000-000000000014',
      '87000000-0000-0000-0000-000000000015',
      '87000000-0000-0000-0000-000000000026'
    )$$,
  $$values (0::bigint, 0::bigint)$$,
  'intake integrity failures create no version and consume no subset'
);

-- Storage exactness and safe metadata parsing.
create temporary table b5c3a_storage_failures(
  placement_no integer,
  expected_message text,
  label text
);
insert into b5c3a_storage_failures
values
  (9, 'ARTWORK_UPLOAD_NOT_FOUND', 'wrong path object does not satisfy exact object lookup'),
  (10, 'ARTWORK_UPLOAD_METADATA_MISMATCH', 'size mismatch is rejected'),
  (11, 'ARTWORK_UPLOAD_METADATA_MISMATCH', 'MIME mismatch is rejected'),
  (12, 'ARTWORK_UPLOAD_METADATA_MISMATCH', 'malformed Storage metadata is rejected'),
  (28, 'ARTWORK_UPLOAD_NOT_FOUND', 'same path in a wrong bucket does not satisfy exact lookup');
grant select on b5c3a_storage_failures to authenticated;

set local role authenticated;
select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '17000000-0000-0000-0000-000000000001',
          true
        )
      )
      select *
      from public.consume_artwork_asset_intakes_into_version(
        (select '27000000-0000-0000-0000-000000000001'::uuid from auth_context),
        %L::uuid,
        array[%L::uuid],
        'staff_entered',
        null
      )
    $sql$,
    ('87000000-0000-0000-0000-' || lpad(failure.placement_no::text, 12, '0')),
    pg_temp.b5c3a_intake_id(failure.placement_no)::text
  ),
  '55000',
  failure.expected_message,
  failure.label
)
from b5c3a_storage_failures as failure;
reset role;

select results_eq(
  $$select
      count(version.id),
      count(asset.id),
      count(package.current_version_id),
      count(*) filter (where intake.status = 'consumed'),
      count(audit.id)
    from public.placements as placement
    join public.artwork_packages as package on package.placement_id = placement.id
    join public.artwork_asset_intakes as intake on intake.placement_id = placement.id
    left join public.artwork_versions as version on version.artwork_package_id = package.id
    left join public.artwork_assets as asset on asset.artwork_version_id = version.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id or audit.entity_id = version.id
    where placement.id in (
      '87000000-0000-0000-0000-000000000009',
      '87000000-0000-0000-0000-000000000010',
      '87000000-0000-0000-0000-000000000011',
      '87000000-0000-0000-0000-000000000012',
      '87000000-0000-0000-0000-000000000028'
    )$$,
  $$values (0::bigint, 0::bigint, 0::bigint, 0::bigint, 0::bigint)$$,
  'all Storage failures roll back every workflow effect'
);

-- Placement/package state integrity.
create temporary table b5c3a_state_failures(
  placement_no integer,
  expected_message text,
  label text
);
insert into b5c3a_state_failures
values
  (16, 'ARTWORK_VERSION_STATE_CONFLICT', 'requested placement with existing version is rejected'),
  (17, 'ARTWORK_VERSION_STATE_CONFLICT', 'requested placement with current pointer is rejected'),
  (18, 'ARTWORK_VERSION_STATE_CONFLICT', 'revision-required placement with null pointer is rejected'),
  (20, 'PLACEMENT_CANCELED', 'canceled placement is rejected'),
  (21, 'ARTWORK_VERSION_STATE_CONFLICT', 'wrong artwork status is rejected');
grant select on b5c3a_state_failures to authenticated;

set local role authenticated;
select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config(
          'request.jwt.claim.sub',
          '17000000-0000-0000-0000-000000000001',
          true
        )
      )
      select *
      from public.consume_artwork_asset_intakes_into_version(
        (select '27000000-0000-0000-0000-000000000001'::uuid from auth_context),
        %L::uuid,
        array[%L::uuid],
        'staff_entered',
        null
      )
    $sql$,
    ('87000000-0000-0000-0000-' || lpad(failure.placement_no::text, 12, '0')),
    pg_temp.b5c3a_intake_id(failure.placement_no)::text
  ),
  case when failure.placement_no = 20 then '55000' else '55000' end,
  failure.expected_message,
  failure.label
)
from b5c3a_state_failures as failure;
reset role;

-- The composite package-current-version FK makes a cross-package current
-- pointer unrepresentable, which is stronger than an RPC-only rejection.
select throws_ok(
  $$update public.artwork_packages
    set current_version_id = 'a7000000-0000-0000-0000-000000000008'
    where id = '97000000-0000-0000-0000-000000000019'$$,
  '23503',
  null,
  'inconsistent current version is rejected by composite integrity'
);

-- Authoritative requested workflow with reversed input order, mixed creators,
-- trusted uploaded values, three accepted audits, and one unselected intake.
create temporary table b5c3a_requested_result(
  version_id uuid,
  version_number integer,
  consumed_intake_count integer,
  artwork_status text,
  replayed boolean
);
grant select, insert on b5c3a_requested_result to authenticated;

set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000001';
insert into b5c3a_requested_result
select *
from public.consume_artwork_asset_intakes_into_version(
  '27000000-0000-0000-0000-000000000001',
  '87000000-0000-0000-0000-000000000007',
  array[
    pg_temp.b5c3a_intake_id(7, 2),
    pg_temp.b5c3a_intake_id(7)
  ],
  'advertiser_supplied',
  '  Final supplied artwork  '
);
reset role;

select results_eq(
  $$select version_number, consumed_intake_count, artwork_status, replayed
    from b5c3a_requested_result$$,
  $$values (1, 2, 'received'::text, false)$$,
  'requested consumption returns version one and replayed false'
);
select results_eq(
  $$select
      placement.artwork_status,
      package.current_version_id = result.version_id,
      version.submission_source,
      version.notes,
      version.submitted_by_membership_id,
      count(distinct asset.id),
      count(distinct intake.id) filter (where intake.status = 'consumed'),
      count(distinct intake.created_by_membership_id)
        filter (where intake.status = 'consumed'),
      bool_and(
        intake.consumed_at is not null
        and intake.consumed_by_version_id = result.version_id
      ) filter (where intake.status = 'consumed')
    from b5c3a_requested_result as result
    join public.placements as placement
      on placement.id = '87000000-0000-0000-0000-000000000007'
    join public.artwork_packages as package on package.placement_id = placement.id
    join public.artwork_versions as version on version.id = result.version_id
    join public.artwork_assets as asset on asset.artwork_version_id = version.id
    join public.artwork_asset_intakes as intake on intake.placement_id = placement.id
    group by
      placement.artwork_status,
      package.current_version_id,
      result.version_id,
      version.submission_source,
      version.notes,
      version.submitted_by_membership_id$$,
  $$values (
    'received'::public.artwork_status,
    true,
    'advertiser_supplied'::text,
    'Final supplied artwork'::text,
    '37000000-0000-0000-0000-000000000001'::uuid,
    2::bigint,
    2::bigint,
    2::bigint,
    true
  )$$,
  'requested workflow records current version and consumes selected mixed-creator intakes'
);
select is(
  (
    select count(*)
    from public.artwork_assets as asset
    join public.artwork_asset_intakes as intake
      on intake.storage_bucket = asset.storage_bucket
      and intake.storage_object_path = asset.storage_object_path
      and intake.asset_role = asset.asset_role
      and intake.original_filename = asset.original_filename
      and intake.uploaded_mime_type = asset.mime_type
      and intake.uploaded_byte_size = asset.byte_size
      and intake.metadata = asset.metadata
    where asset.artwork_version_id =
      (select version_id from b5c3a_requested_result)
      and asset.sha256_checksum is null
  ),
  2::bigint,
  'immutable assets copy every trusted intake field exactly'
);
select results_eq(
  $$select status, consumed_by_version_id, consumed_at
    from public.artwork_asset_intakes
    where id = pg_temp.b5c3a_intake_id(7, 3)$$,
  $$values ('uploaded'::text, null::uuid, null::timestamptz)$$,
  'unselected uploaded intake remains untouched'
);
select results_eq(
  $$select event_type, count(*)
    from public.audit_events
    where entity_id = '87000000-0000-0000-0000-000000000007'
       or entity_id = (select version_id from b5c3a_requested_result)
    group by event_type
    order by event_type$$,
  $$values
    ('artwork.receipt_completed'::text, 1::bigint),
    ('artwork.version_recorded'::text, 1::bigint),
    ('placement.artwork_status_changed'::text, 1::bigint)$$,
  'consumption creates exactly the three accepted version-recording audits'
);

-- Valid revision preserves immutable history and advances version number.
create temporary table b5c3a_revision_result(
  version_id uuid,
  version_number integer,
  consumed_intake_count integer,
  artwork_status text,
  replayed boolean
);
grant select, insert on b5c3a_revision_result to authenticated;

set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000004';
insert into b5c3a_revision_result
select *
from public.consume_artwork_asset_intakes_into_version(
  '27000000-0000-0000-0000-000000000001',
  '87000000-0000-0000-0000-000000000008',
  array[pg_temp.b5c3a_intake_id(8)],
  'designer_created',
  null
);
reset role;

select results_eq(
  $$select
      result.version_number,
      result.replayed,
      placement.artwork_status,
      array_agg(version.version_number order by version.version_number),
      count(asset.id),
      package.current_version_id = result.version_id
    from b5c3a_revision_result as result
    join public.placements as placement
      on placement.id = '87000000-0000-0000-0000-000000000008'
    join public.artwork_packages as package on package.placement_id = placement.id
    join public.artwork_versions as version
      on version.artwork_package_id = package.id
    join public.artwork_assets as asset on asset.artwork_version_id = version.id
    group by
      result.version_number,
      result.replayed,
      result.version_id,
      placement.artwork_status,
      package.current_version_id$$,
  $$values (
    2,
    false,
    'received'::public.artwork_status,
    array[1, 2]::integer[],
    2::bigint,
    true
  )$$,
  'revision consumption preserves history and advances the current version'
);
select results_eq(
  $$select status, consumed_by_version_id = result.version_id
    from public.artwork_asset_intakes
    cross join b5c3a_revision_result as result
    where id = pg_temp.b5c3a_intake_id(8)$$,
  $$values ('consumed'::text, true)$$,
  'revision consumes only its selected uploaded intake'
);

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
  metadata,
  storage_object_path,
  uploaded_mime_type,
  uploaded_byte_size,
  uploaded_at,
  expires_at,
  consumed_by_version_id,
  consumed_at
)
values (
  pg_temp.b5c3a_intake_id(8, 2),
  '27000000-0000-0000-0000-000000000001',
  '87000000-0000-0000-0000-000000000008',
  '97000000-0000-0000-0000-000000000008',
  '37000000-0000-0000-0000-000000000002',
  'consumed',
  'prior_upload',
  'prior-upload.png',
  'image/png',
  333,
  '{}'::jsonb,
  pg_temp.b5c3a_path(pg_temp.b5c3a_intake_id(8, 2)),
  'image/png',
  333,
  now(),
  now() + interval '24 hours',
  'a7000000-0000-0000-0000-000000000008',
  now()
);
insert into public.artwork_assets(
  organization_id,
  artwork_version_id,
  asset_role,
  storage_bucket,
  storage_object_path,
  original_filename,
  mime_type,
  byte_size,
  metadata
)
values (
  '27000000-0000-0000-0000-000000000001',
  'a7000000-0000-0000-0000-000000000008',
  'prior_upload',
  'artwork-assets',
  pg_temp.b5c3a_path(pg_temp.b5c3a_intake_id(8, 2)),
  'prior-upload.png',
  'image/png',
  333,
  '{}'::jsonb
);

set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000008',
    array[pg_temp.b5c3a_intake_id(8), pg_temp.b5c3a_intake_id(8, 2)],
    'designer_created',
    null
  )$$,
  '55000',
  'ARTWORK_VERSION_STATE_CONFLICT',
  'intakes consumed into different versions are not replayable'
);
reset role;

-- Exact replay is read-only, including the original consumption timestamps.
create temporary table b5c3a_replay_before as
select
  (select count(*) from public.artwork_versions where artwork_package_id = '97000000-0000-0000-0000-000000000007') as versions,
  (select count(*) from public.artwork_assets where artwork_version_id = (select version_id from b5c3a_requested_result)) as assets,
  (select count(*) from public.audit_events where entity_id = '87000000-0000-0000-0000-000000000007' or entity_id = (select version_id from b5c3a_requested_result)) as audits,
  (select jsonb_object_agg(id, consumed_at) from public.artwork_asset_intakes where id in (pg_temp.b5c3a_intake_id(7), pg_temp.b5c3a_intake_id(7, 2))) as consumed_times;

create temporary table b5c3a_replay_result(
  version_id uuid,
  version_number integer,
  consumed_intake_count integer,
  artwork_status text,
  replayed boolean
);
grant select, insert on b5c3a_replay_result to authenticated;

set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000002';
insert into b5c3a_replay_result
select *
from public.consume_artwork_asset_intakes_into_version(
  '27000000-0000-0000-0000-000000000001',
  '87000000-0000-0000-0000-000000000007',
  array[
    pg_temp.b5c3a_intake_id(7, 2),
    pg_temp.b5c3a_intake_id(7)
  ],
  'advertiser_supplied',
  'Final supplied artwork'
);
reset role;

select results_eq(
  $$select
      replay.version_id = requested.version_id,
      replay.version_number,
      replay.consumed_intake_count,
      replay.artwork_status,
      replay.replayed
    from b5c3a_replay_result as replay
    cross join b5c3a_requested_result as requested$$,
  $$values (true, 1, 2, 'received'::text, true)$$,
  'exact replay returns the same successful result with replayed true'
);
select results_eq(
  $$select
      before.versions = (select count(*) from public.artwork_versions where artwork_package_id = '97000000-0000-0000-0000-000000000007'),
      before.assets = (select count(*) from public.artwork_assets where artwork_version_id = (select version_id from b5c3a_requested_result)),
      before.audits = (select count(*) from public.audit_events where entity_id = '87000000-0000-0000-0000-000000000007' or entity_id = (select version_id from b5c3a_requested_result)),
      before.consumed_times = (select jsonb_object_agg(id, consumed_at) from public.artwork_asset_intakes where id in (pg_temp.b5c3a_intake_id(7), pg_temp.b5c3a_intake_id(7, 2))),
      package.current_version_id = (select version_id from b5c3a_requested_result),
      placement.artwork_status = 'received'
    from b5c3a_replay_before as before
    join public.artwork_packages as package on package.id = '97000000-0000-0000-0000-000000000007'
    join public.placements as placement on placement.id = package.placement_id$$,
  $$values (true, true, true, true, true, true)$$,
  'exact replay mutates no version, asset, audit, timestamp, pointer, or status'
);

-- Replay variations are conflicts and remain read-only.
set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000007',
    array[pg_temp.b5c3a_intake_id(7), pg_temp.b5c3a_intake_id(7, 3)],
    'advertiser_supplied',
    'Final supplied artwork'
  )$$,
  '55000',
  'ARTWORK_VERSION_STATE_CONFLICT',
  'changed and mixed consumed/uploaded intake set is not replayable'
);
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000007',
    array[pg_temp.b5c3a_intake_id(7, 2), pg_temp.b5c3a_intake_id(7)],
    'staff_entered',
    'Final supplied artwork'
  )$$,
  '55000',
  'ARTWORK_VERSION_STATE_CONFLICT',
  'changed replay submission source is rejected'
);
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000007',
    array[pg_temp.b5c3a_intake_id(7, 2), pg_temp.b5c3a_intake_id(7)],
    'advertiser_supplied',
    'Changed notes'
  )$$,
  '55000',
  'ARTWORK_VERSION_STATE_CONFLICT',
  'changed replay notes are rejected'
);
reset role;

update public.artwork_packages
set current_version_id = null
where id = '97000000-0000-0000-0000-000000000007';
set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000007',
    array[pg_temp.b5c3a_intake_id(7, 2), pg_temp.b5c3a_intake_id(7)],
    'advertiser_supplied',
    'Final supplied artwork'
  )$$,
  '55000',
  'ARTWORK_VERSION_STATE_CONFLICT',
  'changed current pointer is not replayable'
);
reset role;
update public.artwork_packages
set current_version_id = (select version_id from b5c3a_requested_result)
where id = '97000000-0000-0000-0000-000000000007';

update public.placements
set artwork_status = 'approved'
where id = '87000000-0000-0000-0000-000000000007';
set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000007',
    array[pg_temp.b5c3a_intake_id(7, 2), pg_temp.b5c3a_intake_id(7)],
    'advertiser_supplied',
    'Final supplied artwork'
  )$$,
  '55000',
  'ARTWORK_VERSION_STATE_CONFLICT',
  'placement beyond safely replayable state is rejected'
);
reset role;
update public.placements
set artwork_status = 'received'
where id = '87000000-0000-0000-0000-000000000007';

set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000008';
select throws_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000007',
    array[pg_temp.b5c3a_intake_id(7, 2), pg_temp.b5c3a_intake_id(7)],
    'advertiser_supplied',
    'Final supplied artwork'
  )$$,
  '42501',
  'NOT_AUTHORIZED',
  'unauthorized current caller cannot replay'
);
reset role;

-- Two selected creators need not include the current consumer; selected count
-- equals immutable asset count and the third uploaded intake stays unselected.
set local role authenticated;
set local "request.jwt.claim.sub" = '17000000-0000-0000-0000-000000000003';
select lives_ok(
  $$select * from public.consume_artwork_asset_intakes_into_version(
    '27000000-0000-0000-0000-000000000001',
    '87000000-0000-0000-0000-000000000024',
    array[pg_temp.b5c3a_intake_id(24, 2), pg_temp.b5c3a_intake_id(24)],
    'staff_entered',
    null
  )$$,
  'authorized consumer may select trusted intakes from multiple other creators'
);
reset role;
select results_eq(
  $$select
      count(distinct asset.id),
      count(distinct intake.id) filter (where intake.status = 'consumed'),
      count(distinct intake.id) filter (where intake.status = 'uploaded')
    from public.artwork_packages as package
    join public.artwork_versions as version on version.id = package.current_version_id
    join public.artwork_assets as asset on asset.artwork_version_id = version.id
    join public.artwork_asset_intakes as intake on intake.artwork_package_id = package.id
    where package.id = '97000000-0000-0000-0000-000000000024'$$,
  $$values (2::bigint, 2::bigint, 1::bigint)$$,
  'selected intake count equals asset count and unselected uploaded intake remains'
);

-- The placement lock is the common serialization boundary for same-set,
-- disjoint-set, and replay races. A permanent multi-session harness for this
-- database-only pass is not embedded in pgTAP's single transaction.

select * from finish();
rollback;

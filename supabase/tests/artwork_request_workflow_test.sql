begin;
create extension if not exists pgtap;

select plan(71);

select has_function(
  'public',
  'request_placement_artwork',
  array['uuid', 'uuid', 'text', 'integer', 'timestamp with time zone'],
  'artwork request RPC exists'
);
select is_definer(
  'public',
  'request_placement_artwork',
  array['uuid', 'uuid', 'text', 'integer', 'timestamp with time zone'],
  'artwork request RPC is security definer'
);
select function_returns(
  'public',
  'request_placement_artwork',
  array['uuid', 'uuid', 'text', 'integer', 'timestamp with time zone'],
  'setof record',
  'artwork request RPC returns an authoritative record'
);
select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[6:9]),
      'types', (
        select jsonb_agg(pg_catalog.format_type(type_oid, null) order by ordinal)
        from unnest(routine.proallargtypes[6:9])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.request_placement_artwork(uuid,uuid,text,integer,timestamp with time zone)'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'artwork_package_id',
      'placement_id',
      'artwork_status',
      'due_at'
    ]::text[]),
    'types',
    to_jsonb(array[
      'uuid',
      'uuid',
      'artwork_status',
      'timestamp with time zone'
    ]::text[])
  ),
  'artwork request RPC return columns and types are exact'
);
select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.request_placement_artwork(uuid,uuid,text,integer,timestamp with time zone)'::regprocedure
  ),
  array['search_path=""']::text[],
  'artwork request RPC has an empty search path'
);
select ok(
  not has_function_privilege(
    'public',
    'public.request_placement_artwork(uuid,uuid,text,integer,timestamp with time zone)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute artwork request RPC'
);
select function_privs_are(
  'public',
  'request_placement_artwork',
  array['uuid', 'uuid', 'text', 'integer', 'timestamp with time zone'],
  'anon',
  array[]::text[],
  'anon cannot execute artwork request RPC'
);
select function_privs_are(
  'public',
  'request_placement_artwork',
  array['uuid', 'uuid', 'text', 'integer', 'timestamp with time zone'],
  'authenticated',
  array['EXECUTE'],
  'authenticated can execute artwork request RPC'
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
  ('14000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b2-user-' || user_no || '@example.com',
  'x',
  '{}',
  now(),
  now()
from generate_series(1, 14) as user_no;

insert into public.organizations(id, name, status)
values
  (
    '24000000-0000-0000-0000-000000000001',
    'Atlas B2',
    'active'
  ),
  (
    '24000000-0000-0000-0000-000000000002',
    'Atlas B2 Other',
    'active'
  ),
  (
    '24000000-0000-0000-0000-000000000003',
    'Atlas B2 Inactive',
    'archived'
  );

insert into public.organization_memberships(
  id,
  organization_id,
  user_id,
  role,
  status
)
values
  ('34000000-0000-0000-0000-000000000001', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('34000000-0000-0000-0000-000000000002', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('34000000-0000-0000-0000-000000000003', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000003', 'sales_manager', 'active'),
  ('34000000-0000-0000-0000-000000000004', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000004', 'designer', 'active'),
  ('34000000-0000-0000-0000-000000000005', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000005', 'salesperson', 'active'),
  ('34000000-0000-0000-0000-000000000006', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000006', 'salesperson', 'active'),
  ('34000000-0000-0000-0000-000000000007', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000007', 'salesperson', 'active'),
  ('34000000-0000-0000-0000-000000000008', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000008', 'finance', 'active'),
  ('34000000-0000-0000-0000-000000000009', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000009', 'advertiser', 'active'),
  ('34000000-0000-0000-0000-000000000010', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000010', 'owner', 'archived'),
  ('34000000-0000-0000-0000-000000000011', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000011', 'owner', 'active'),
  ('34000000-0000-0000-0000-000000000012', '24000000-0000-0000-0000-000000000001', '14000000-0000-0000-0000-000000000012', 'owner', 'active'),
  ('34000000-0000-0000-0000-000000000013', '24000000-0000-0000-0000-000000000002', '14000000-0000-0000-0000-000000000013', 'salesperson', 'active'),
  ('34000000-0000-0000-0000-000000000014', '24000000-0000-0000-0000-000000000003', '14000000-0000-0000-0000-000000000014', 'owner', 'active');

insert into public.profiles(
  id,
  normalized_email,
  active_organization_id,
  status
)
select
  ('14000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b2-user-' || user_no || '@example.com',
  case
    when user_no in (12, 13) then
      '24000000-0000-0000-0000-000000000002'::uuid
    when user_no = 14 then
      '24000000-0000-0000-0000-000000000003'::uuid
    else
      '24000000-0000-0000-0000-000000000001'::uuid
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
  (
    '44000000-0000-0000-0000-000000000001',
    '24000000-0000-0000-0000-000000000001',
    'B2 Advertiser',
    'b2 advertiser',
    'Dental'
  ),
  (
    '44000000-0000-0000-0000-000000000002',
    '24000000-0000-0000-0000-000000000002',
    'B2 Other Advertiser',
    'b2 other advertiser',
    'Retail'
  );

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
  (
    '54000000-0000-0000-0000-000000000001',
    '24000000-0000-0000-0000-000000000001',
    'B2 Campaign',
    'A',
    'Postcard',
    'USD',
    '2028-04-05',
    '2028-04-01',
    '2028-04-02',
    '2028-04-03',
    '2028-04-04',
    100,
    0,
    0,
    40,
    10000,
    false,
    'selling'
  ),
  (
    '54000000-0000-0000-0000-000000000002',
    '24000000-0000-0000-0000-000000000002',
    'B2 Other Campaign',
    'B',
    'Postcard',
    'USD',
    '2028-04-05',
    '2028-04-01',
    '2028-04-02',
    '2028-04-03',
    '2028-04-04',
    100,
    0,
    0,
    1,
    10000,
    false,
    'selling'
  );

insert into public.opportunities(
  id,
  organization_id,
  advertiser_id,
  campaign_id,
  assigned_membership_id,
  stage
)
values
  (
    '74000000-0000-0000-0000-000000000001',
    '24000000-0000-0000-0000-000000000001',
    '44000000-0000-0000-0000-000000000001',
    '54000000-0000-0000-0000-000000000001',
    '34000000-0000-0000-0000-000000000006',
    'reserved'
  ),
  (
    '74000000-0000-0000-0000-000000000002',
    '24000000-0000-0000-0000-000000000002',
    '44000000-0000-0000-0000-000000000002',
    '54000000-0000-0000-0000-000000000002',
    '34000000-0000-0000-0000-000000000013',
    'reserved'
  );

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
  ('64000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '24000000-0000-0000-0000-000000000001',
  '54000000-0000-0000-0000-000000000001',
  'B2 Slot ' || case_no,
  'B2',
  'reserved',
  10000,
  'USD'
from generate_series(1, 32) as case_no;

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
values (
  '64000000-0000-0000-0000-000000000099',
  '24000000-0000-0000-0000-000000000002',
  '54000000-0000-0000-0000-000000000002',
  'B2 Other Slot',
  'B2',
  'reserved',
  10000,
  'USD'
);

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
  ('84000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '24000000-0000-0000-0000-000000000001',
  '54000000-0000-0000-0000-000000000001',
  ('64000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
  '44000000-0000-0000-0000-000000000001',
  '74000000-0000-0000-0000-000000000001',
  '34000000-0000-0000-0000-000000000005',
  case when case_no = 15 then 'canceled' else 'reserved' end::public.placement_status,
  10000,
  'USD',
  'Dental',
  case
    when case_no = 17 then 'requested'
    when case_no = 18 then 'received'
    when case_no = 19 then 'revision_required'
    when case_no = 20 then 'approved'
    when case_no = 21 then 'print_ready'
    else 'not_requested'
  end::public.artwork_status
from generate_series(1, 32) as case_no;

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
values (
  '84000000-0000-0000-0000-000000000099',
  '24000000-0000-0000-0000-000000000002',
  '54000000-0000-0000-0000-000000000002',
  '64000000-0000-0000-0000-000000000099',
  '44000000-0000-0000-0000-000000000002',
  '74000000-0000-0000-0000-000000000002',
  '34000000-0000-0000-0000-000000000013',
  'reserved',
  10000,
  'USD',
  'Retail',
  'not_requested'
);

insert into public.artwork_packages(
  id,
  organization_id,
  placement_id,
  requirement_summary,
  required_asset_count,
  due_at,
  requested_by_membership_id
)
values (
  '94000000-0000-0000-0000-000000000016',
  '24000000-0000-0000-0000-000000000001',
  '84000000-0000-0000-0000-000000000016',
  'Existing package',
  1,
  '2028-04-02 12:00:00+00',
  '34000000-0000-0000-0000-000000000001'
);

create temporary table happy_request_cases(
  case_no integer primary key,
  actor_user_id uuid not null,
  label text not null
);

insert into happy_request_cases(case_no, actor_user_id, label)
values
  (2, '14000000-0000-0000-0000-000000000002', 'administrator may request artwork'),
  (3, '14000000-0000-0000-0000-000000000003', 'sales manager may request artwork'),
  (4, '14000000-0000-0000-0000-000000000004', 'designer may request artwork'),
  (5, '14000000-0000-0000-0000-000000000005', 'placement-assigned salesperson may request artwork'),
  (6, '14000000-0000-0000-0000-000000000006', 'opportunity-assigned salesperson may request artwork');

grant select on happy_request_cases to authenticated;

create temporary table denied_role_cases(
  case_no integer primary key,
  actor_user_id uuid not null,
  requested_org_id uuid not null,
  expected_message text not null,
  label text not null
);

insert into denied_role_cases(
  case_no,
  actor_user_id,
  requested_org_id,
  expected_message,
  label
)
values
  (7, '14000000-0000-0000-0000-000000000007', '24000000-0000-0000-0000-000000000001', 'ARTWORK_TRANSITION_NOT_AUTHORIZED', 'unassigned salesperson is denied'),
  (8, '14000000-0000-0000-0000-000000000013', '24000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'cross-organization salesperson is denied'),
  (9, '14000000-0000-0000-0000-000000000008', '24000000-0000-0000-0000-000000000001', 'ARTWORK_TRANSITION_NOT_AUTHORIZED', 'finance is denied'),
  (10, '14000000-0000-0000-0000-000000000009', '24000000-0000-0000-0000-000000000001', 'ARTWORK_TRANSITION_NOT_AUTHORIZED', 'advertiser is denied'),
  (11, '14000000-0000-0000-0000-000000000010', '24000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'inactive membership is denied'),
  (12, '14000000-0000-0000-0000-000000000011', '24000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'inactive profile is denied'),
  (13, '14000000-0000-0000-0000-000000000012', '24000000-0000-0000-0000-000000000001', 'NOT_AUTHORIZED', 'mismatched active organization is denied'),
  (14, '14000000-0000-0000-0000-000000000014', '24000000-0000-0000-0000-000000000003', 'NOT_AUTHORIZED', 'inactive organization is denied');

grant select on denied_role_cases to authenticated;

select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000028',
    'Authentication required',
    1,
    '2028-04-02 12:00:00+00'
  )$$,
  '28000',
  'AUTH_REQUIRED',
  'artwork request requires authentication'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';

select results_eq(
  $$select
      placement_id,
      artwork_status,
      due_at,
      artwork_package_id is not null
    from public.request_placement_artwork(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000001',
      '  Owner request  ',
      3,
      '2028-04-02 12:00:00+00'
    )$$,
  $$values (
    '84000000-0000-0000-0000-000000000001'::uuid,
    'requested'::public.artwork_status,
    '2028-04-02 12:00:00+00'::timestamptz,
    true
  )$$,
  'owner request returns the authoritative package and placement state'
);

select lives_ok(
  format(
    $request$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select *
      from public.request_placement_artwork(
        (select '24000000-0000-0000-0000-000000000001'::uuid from auth_context),
        %L,
        %L,
        2,
        '2028-04-02 12:00:00+00'
      )
    $request$,
    actor_user_id::text,
    ('84000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid,
    'Role request ' || case_no
  ),
  label
)
from happy_request_cases
order by case_no;

reset role;

select is(
  (
    select count(*)
    from public.artwork_packages
    where placement_id between
      '84000000-0000-0000-0000-000000000001'
      and '84000000-0000-0000-0000-000000000006'
  ),
  6::bigint,
  'happy paths create exactly one package per placement'
);
select is(
  (
    select count(*)
    from public.artwork_packages
    where placement_id between
      '84000000-0000-0000-0000-000000000001'
      and '84000000-0000-0000-0000-000000000006'
      and organization_id = '24000000-0000-0000-0000-000000000001'
  ),
  6::bigint,
  'happy path packages belong to the requested organization and placements'
);
select results_eq(
  $$select
      requirement_summary,
      required_asset_count,
      due_at
    from public.artwork_packages
    where placement_id = '84000000-0000-0000-0000-000000000001'$$,
  $$values (
    'Owner request'::text,
    3,
    '2028-04-02 12:00:00+00'::timestamptz
  )$$,
  'package metadata is validated, trimmed, and stored exactly'
);
select results_eq(
  $$select placement_id, requested_by_membership_id
    from public.artwork_packages
    where placement_id between
      '84000000-0000-0000-0000-000000000001'
      and '84000000-0000-0000-0000-000000000006'
    order by placement_id$$,
  $$values
    ('84000000-0000-0000-0000-000000000001'::uuid, '34000000-0000-0000-0000-000000000001'::uuid),
    ('84000000-0000-0000-0000-000000000002'::uuid, '34000000-0000-0000-0000-000000000002'::uuid),
    ('84000000-0000-0000-0000-000000000003'::uuid, '34000000-0000-0000-0000-000000000003'::uuid),
    ('84000000-0000-0000-0000-000000000004'::uuid, '34000000-0000-0000-0000-000000000004'::uuid),
    ('84000000-0000-0000-0000-000000000005'::uuid, '34000000-0000-0000-0000-000000000005'::uuid),
    ('84000000-0000-0000-0000-000000000006'::uuid, '34000000-0000-0000-0000-000000000006'::uuid)
  $$,
  'each package records the authenticated actor active membership'
);
select is(
  (
    select count(*)
    from public.artwork_packages
    where placement_id between
      '84000000-0000-0000-0000-000000000001'
      and '84000000-0000-0000-0000-000000000006'
      and current_version_id is null
      and requested_at is not null
  ),
  6::bigint,
  'new packages have a request timestamp and no current version'
);
select is(
  (
    select count(*)
    from public.placements
    where id between
      '84000000-0000-0000-0000-000000000001'
      and '84000000-0000-0000-0000-000000000006'
      and artwork_status = 'requested'
  ),
  6::bigint,
  'all happy path placements become requested'
);
select is(
  (select count(*) from public.artwork_versions),
  0::bigint,
  'artwork requests create no versions'
);
select is(
  (select count(*) from public.artwork_assets),
  0::bigint,
  'artwork requests create no assets'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select lives_ok(
  $$select *
    from public.request_placement_artwork(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000029',
      repeat('x', 2000),
      50,
      '2020-01-01 00:00:00+00'
    )$$,
  'maximum summary and asset count with an already-overdue due date are valid'
);
reset role;

select results_eq(
  $$select length(requirement_summary), required_asset_count, due_at
    from public.artwork_packages
    where placement_id = '84000000-0000-0000-0000-000000000029'$$,
  $$values (2000, 50, '2020-01-01 00:00:00+00'::timestamptz)$$,
  'valid upper boundaries and explicit overdue due date are preserved'
);

select is(
  (
    select count(*)
    from public.audit_events
    where event_type = 'artwork.request_created'
      and details->>'placement_id' in (
        '84000000-0000-0000-0000-000000000001',
        '84000000-0000-0000-0000-000000000002',
        '84000000-0000-0000-0000-000000000003',
        '84000000-0000-0000-0000-000000000004',
        '84000000-0000-0000-0000-000000000005',
        '84000000-0000-0000-0000-000000000006',
        '84000000-0000-0000-0000-000000000029'
      )
  ),
  7::bigint,
  'successful requests create exactly seven request audit events'
);
select ok(
  not exists (
    select 1
    from public.audit_events
    where event_type = 'artwork.request_created'
    group by details->>'placement_id'
    having count(*) <> 1
  ),
  'each successful request has exactly one request audit'
);
select results_eq(
  $$select
      audit.organization_id,
      audit.actor_user_id,
      audit.entity_type,
      audit.entity_id = package.id
    from public.audit_events as audit
    join public.artwork_packages as package
      on package.id = audit.entity_id
    where audit.event_type = 'artwork.request_created'
      and package.placement_id = '84000000-0000-0000-0000-000000000001'$$,
  $$values (
    '24000000-0000-0000-0000-000000000001'::uuid,
    '14000000-0000-0000-0000-000000000001'::uuid,
    'artwork_package'::text,
    true
  )$$,
  'request audit top-level organization, actor, type, and package ID are exact'
);
select set_eq(
  $$select key
    from public.audit_events as audit,
      lateral jsonb_object_keys(audit.details) as key
    where audit.event_type = 'artwork.request_created'
      and audit.details->>'placement_id' =
        '84000000-0000-0000-0000-000000000001'$$,
  $$values ('placement_id'), ('required_asset_count'), ('due_at')$$,
  'request audit details contain exactly the required keys'
);
select is(
  (
    select details
    from public.audit_events
    where event_type = 'artwork.request_created'
      and details->>'placement_id' =
        '84000000-0000-0000-0000-000000000001'
  ),
  jsonb_build_object(
    'placement_id', '84000000-0000-0000-0000-000000000001'::uuid,
    'required_asset_count', 3,
    'due_at', '2028-04-02 12:00:00+00'::timestamptz
  ),
  'request audit details values are exact'
);
select is(
  (
    select count(*)
    from public.audit_events
    where event_type = 'placement.artwork_status_changed'
      and entity_id in (
        select id
        from public.placements
        where id between
          '84000000-0000-0000-0000-000000000001'
          and '84000000-0000-0000-0000-000000000006'
          or id = '84000000-0000-0000-0000-000000000029'
      )
  ),
  7::bigint,
  'successful requests create exactly seven placement status audits'
);
select ok(
  not exists (
    select 1
    from public.audit_events
    where event_type = 'placement.artwork_status_changed'
      and entity_id in (
        select id
        from public.placements
        where id between
          '84000000-0000-0000-0000-000000000001'
          and '84000000-0000-0000-0000-000000000006'
          or id = '84000000-0000-0000-0000-000000000029'
      )
    group by entity_id
    having count(*) <> 1
  ),
  'each successful request has exactly one placement status audit'
);
select results_eq(
  $$select
      organization_id,
      actor_user_id,
      entity_type,
      entity_id,
      event_type
    from public.audit_events
    where event_type = 'placement.artwork_status_changed'
      and entity_id = '84000000-0000-0000-0000-000000000001'$$,
  $$values (
    '24000000-0000-0000-0000-000000000001'::uuid,
    '14000000-0000-0000-0000-000000000001'::uuid,
    'placement'::text,
    '84000000-0000-0000-0000-000000000001'::uuid,
    'placement.artwork_status_changed'::text
  )$$,
  'placement status audit top-level fields are exact'
);
select set_eq(
  $$select key
    from public.audit_events as audit,
      lateral jsonb_object_keys(audit.details) as key
    where audit.event_type = 'placement.artwork_status_changed'
      and audit.entity_id = '84000000-0000-0000-0000-000000000001'$$,
  $$values ('campaign_id'), ('old_artwork_status'), ('new_artwork_status')$$,
  'placement status audit details preserve the exact Phase A keys'
);
select is(
  (
    select details
    from public.audit_events
    where event_type = 'placement.artwork_status_changed'
      and entity_id = '84000000-0000-0000-0000-000000000001'
  ),
  jsonb_build_object(
    'campaign_id', '54000000-0000-0000-0000-000000000001'::uuid,
    'old_artwork_status', 'not_requested'::public.artwork_status,
    'new_artwork_status', 'requested'::public.artwork_status
  ),
  'placement status audit details values are exact'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000001',
    'Repeat owner request',
    1,
    '2028-04-02 12:00:00+00'
  )$$,
  '55000',
  'ARTWORK_PACKAGE_ALREADY_EXISTS',
  'a successful request cannot be repeated'
);
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      (select artwork_status
        from public.placements
        where id = '84000000-0000-0000-0000-000000000001'),
      (select count(*)
        from public.artwork_packages
        where placement_id = '84000000-0000-0000-0000-000000000001'),
      (select count(*)
        from public.audit_events
        where event_type = 'artwork.request_created'
          and details->>'placement_id' =
            '84000000-0000-0000-0000-000000000001'),
      (select count(*)
        from public.audit_events
        where event_type = 'placement.artwork_status_changed'
          and entity_id = '84000000-0000-0000-0000-000000000001')
    )$$,
  array['requested|1|1|1'],
  'repeat request leaves the original package, status, and audits unchanged'
);

set local role authenticated;
select throws_ok(
  format(
    $request$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select public.request_placement_artwork(
        (select %L::uuid from auth_context),
        %L,
        'Denied role',
        1,
        '2028-04-02 12:00:00+00'
      )
    $request$,
    actor_user_id::text,
    requested_org_id::text,
    ('84000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid
  ),
  '42501',
  expected_message,
  label
)
from denied_role_cases
order by case_no;
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      count(*) filter (where placement.artwork_status = 'not_requested'),
      count(package.id),
      count(audit.id) filter (where audit.event_type = 'artwork.request_created'),
      count(audit.id) filter (
        where audit.event_type = 'placement.artwork_status_changed'
      )
    )
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id between
      '84000000-0000-0000-0000-000000000007'
      and '84000000-0000-0000-0000-000000000014'$$,
  array['8|0|0|0'],
  'all denied roles leave statuses, packages, and both audits unchanged'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000015',
    'Canceled placement',
    1,
    '2028-04-02 12:00:00+00'
  )$$,
  '55000',
  'PLACEMENT_ALREADY_CANCELED',
  'canceled placement cannot request artwork'
);
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      placement.status,
      placement.artwork_status,
      count(package.id),
      count(audit.id)
    )
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id = '84000000-0000-0000-0000-000000000015'
    group by placement.status, placement.artwork_status$$,
  array['canceled|not_requested|0|0'],
  'canceled request rolls back package, status, and both audits'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000016',
    'Duplicate package',
    1,
    '2028-04-02 12:00:00+00'
  )$$,
  '55000',
  'ARTWORK_PACKAGE_ALREADY_EXISTS',
  'placement with an existing package cannot be requested'
);
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      placement.artwork_status,
      count(package.id),
      count(audit.id) filter (where audit.event_type = 'artwork.request_created'),
      count(audit.id) filter (
        where audit.event_type = 'placement.artwork_status_changed'
      )
    )
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id = '84000000-0000-0000-0000-000000000016'
    group by placement.artwork_status$$,
  array['not_requested|1|0|0'],
  'duplicate package denial preserves status, package count, and both audit counts'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  format(
    $$select public.request_placement_artwork(
      '24000000-0000-0000-0000-000000000001',
      %L,
      'Invalid current status',
      1,
      '2028-04-02 12:00:00+00'
    )$$,
    ('84000000-0000-0000-0000-' || lpad(case_no::text, 12, '0'))::uuid
  ),
  '55000',
  'INVALID_ARTWORK_REQUEST_STATUS',
  'artwork request rejects placement already in ' || artwork_status
)
from (
  values
    (17, 'requested'),
    (18, 'received'),
    (19, 'revision_required'),
    (20, 'approved'),
    (21, 'print_ready')
) as invalid_status(case_no, artwork_status)
order by case_no;
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      count(*) filter (where package.id is null),
      count(audit.id)
    )
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id between
      '84000000-0000-0000-0000-000000000017'
      and '84000000-0000-0000-0000-000000000021'$$,
  array['5|0'],
  'all invalid status denials leave packages and both audits unchanged'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000022',
    '   ',
    1,
    '2028-04-02 12:00:00+00'
  )$$,
  '22023',
  'INVALID_ARTWORK_REQUEST',
  'ordinary-space-only requirement summary is denied'
);
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000023',
    'Zero assets',
    0,
    '2028-04-02 12:00:00+00'
  )$$,
  '22023',
  'INVALID_ARTWORK_REQUEST',
  'zero required asset count is denied'
);
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000024',
    'Too many assets',
    51,
    '2028-04-02 12:00:00+00'
  )$$,
  '22023',
  'INVALID_ARTWORK_REQUEST',
  'required asset count over fifty is denied'
);
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000025',
    'Missing due timestamp',
    1,
    null
  )$$,
  '22023',
  'INVALID_ARTWORK_REQUEST',
  'null due timestamp is denied'
);
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000030',
    repeat('x', 2001),
    1,
    '2028-04-02 12:00:00+00'
  )$$,
  '22023',
  'INVALID_ARTWORK_REQUEST',
  'requirement summary over two thousand characters is denied'
);
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000032',
    null,
    1,
    '2028-04-02 12:00:00+00'
  )$$,
  '22023',
  'INVALID_ARTWORK_REQUEST',
  'null requirement summary is denied'
);
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      count(*) filter (where placement.artwork_status = 'not_requested'),
      count(package.id),
      count(audit.id)
    )
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id in (
      '84000000-0000-0000-0000-000000000022',
      '84000000-0000-0000-0000-000000000023',
      '84000000-0000-0000-0000-000000000024',
      '84000000-0000-0000-0000-000000000025',
      '84000000-0000-0000-0000-000000000030',
      '84000000-0000-0000-0000-000000000032'
    )$$,
  array['6|0|0'],
  'all invalid payload denials roll back package, status, and both audits'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.request_placement_artwork(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000099',
    'Cross organization placement',
    1,
    '2028-04-02 12:00:00+00'
  )$$,
  '22023',
  'INVALID_PLACEMENT',
  'cross-organization placement reference is safely denied'
);
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      placement.artwork_status,
      count(package.id),
      count(audit.id)
    )
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id = '84000000-0000-0000-0000-000000000099'
    group by placement.artwork_status$$,
  array['not_requested|0|0'],
  'cross-organization denial leaves package, status, and both audits unchanged'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.transition_artwork_status(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000027',
    'requested'
  )$$,
  '55000',
  'ARTWORK_REQUEST_REQUIRED',
  'generic transition cannot create a naked requested placement'
);
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      placement.artwork_status,
      count(package.id),
      count(audit.id)
    )
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id = '84000000-0000-0000-0000-000000000027'
    group by placement.artwork_status$$,
  array['not_requested|0|0'],
  'denied generic transition writes no package, status change, or audit'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select public.transition_artwork_status(
    '24000000-0000-0000-0000-000000000001',
    '84000000-0000-0000-0000-000000000016',
    'requested'
  )$$,
  '55000',
  'ARTWORK_REQUEST_REQUIRED',
  'generic transition rejects requested status even when an orphan package exists'
);
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      placement.artwork_status,
      package.id,
      package.requirement_summary,
      count(audit.id) filter (where audit.event_type = 'artwork.request_created'),
      count(audit.id) filter (
        where audit.event_type = 'placement.artwork_status_changed'
      )
    )
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id = '84000000-0000-0000-0000-000000000016'
    group by placement.artwork_status, package.id, package.requirement_summary$$,
  array[
    'not_requested|94000000-0000-0000-0000-000000000016|Existing package|0|0'
  ],
  'orphan package bypass denial leaves status, package, and both audit types unchanged'
);

set local role authenticated;
set local "request.jwt.claim.sub" = '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$insert into public.artwork_packages(
      organization_id,
      placement_id,
      requirement_summary,
      required_asset_count,
      due_at,
      requested_by_membership_id
    )
    values (
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000028',
      'Direct authenticated insert',
      1,
      '2028-04-02 12:00:00+00',
      '34000000-0000-0000-0000-000000000001'
    )$$,
  '42501',
  null,
  'authenticated users retain no direct artwork package insert privilege'
);
reset role;

select results_eq(
  $$select concat_ws(
      '|',
      placement.artwork_status,
      count(package.id),
      count(audit.id)
    )
    from public.placements as placement
    left join public.artwork_packages as package
      on package.placement_id = placement.id
    left join public.audit_events as audit
      on audit.entity_id = placement.id
      or audit.details->>'placement_id' = placement.id::text
    where placement.id = '84000000-0000-0000-0000-000000000028'
    group by placement.artwork_status$$,
  array['not_requested|0|0'],
  'denied direct insert leaves package, status, and both audits unchanged'
);

select * from finish();
rollback;

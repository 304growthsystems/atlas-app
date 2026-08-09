begin;
create extension if not exists pgtap;
select no_plan();

-- Catalog, shape, integrity, privilege, and policy contract.
select has_table(
  'public',
  'artwork_print_ready_releases',
  'immutable print-ready release table exists'
);

select columns_are(
  'public',
  'artwork_print_ready_releases',
  array[
    'id',
    'organization_id',
    'placement_id',
    'artwork_package_id',
    'artwork_version_id',
    'approval_review_decision_id',
    'releasing_membership_id',
    'created_at'
  ],
  'release table has only authoritative columns'
);

select col_type_is(
  'public', 'artwork_print_ready_releases', 'id', 'uuid',
  'release id is uuid'
);
select col_type_is(
  'public', 'artwork_print_ready_releases', 'organization_id', 'uuid',
  'release organization id is uuid'
);
select col_type_is(
  'public', 'artwork_print_ready_releases', 'placement_id', 'uuid',
  'release placement id is uuid'
);
select col_type_is(
  'public', 'artwork_print_ready_releases', 'artwork_package_id', 'uuid',
  'release package id is uuid'
);
select col_type_is(
  'public', 'artwork_print_ready_releases', 'artwork_version_id', 'uuid',
  'release version id is uuid'
);
select col_type_is(
  'public', 'artwork_print_ready_releases',
  'approval_review_decision_id', 'uuid',
  'release approval decision id is uuid'
);
select col_type_is(
  'public', 'artwork_print_ready_releases', 'releasing_membership_id', 'uuid',
  'release actor membership id is uuid'
);
select col_type_is(
  'public', 'artwork_print_ready_releases', 'created_at',
  'timestamp with time zone',
  'release timestamp is timestamptz'
);

select col_not_null(
  'public', 'artwork_print_ready_releases', 'organization_id',
  'release organization is required'
);
select col_not_null(
  'public', 'artwork_print_ready_releases', 'placement_id',
  'release placement is required'
);
select col_not_null(
  'public', 'artwork_print_ready_releases', 'artwork_package_id',
  'release package is required'
);
select col_not_null(
  'public', 'artwork_print_ready_releases', 'artwork_version_id',
  'release version is required'
);
select col_not_null(
  'public', 'artwork_print_ready_releases',
  'approval_review_decision_id',
  'release approval decision is required'
);
select col_not_null(
  'public', 'artwork_print_ready_releases', 'releasing_membership_id',
  'release actor membership is required'
);
select col_not_null(
  'public', 'artwork_print_ready_releases', 'created_at',
  'release timestamp is required'
);

select results_eq(
  $$
    select conname
    from pg_catalog.pg_constraint
    where conrelid =
      'public.artwork_print_ready_releases'::regclass
      and contype = 'f'
    order by conname
  $$,
  $$values
    ('artwork_print_ready_releases_approval_decision_fk'::name),
    ('artwork_print_ready_releases_organization_id_fkey'::name),
    ('artwork_print_ready_releases_package_placement_fk'::name),
    ('artwork_print_ready_releases_releaser_fk'::name),
    ('artwork_print_ready_releases_version_package_fk'::name)
  $$,
  'release table has every exact composite relationship'
);

select results_eq(
  $$
    select conname
    from pg_catalog.pg_constraint
    where conrelid =
      'public.artwork_print_ready_releases'::regclass
      and contype = 'u'
  $$,
  array['artwork_print_ready_releases_version_key'::name],
  'one authoritative release is allowed per version'
);

select trigger_is(
  'public',
  'artwork_print_ready_releases',
  'artwork_print_ready_releases_reject_mutation',
  'public',
  'reject_artwork_print_ready_release_mutation',
  'release rows have the immutable trigger'
);

select ok(
  (
    select relrowsecurity
    from pg_catalog.pg_class
    where oid = 'public.artwork_print_ready_releases'::regclass
  ),
  'release table has RLS enabled'
);

select policies_are(
  'public',
  'artwork_print_ready_releases',
  array['artwork_print_ready_releases_select_authorized'],
  'release history has one exact authorized SELECT policy'
);

select policies_are(
  'storage',
  'objects',
  array['artwork_asset_intakes_exact_insert'],
  'C3A adds no Storage policy'
);

select has_function(
  'public',
  'release_current_artwork_version_for_print',
  array['uuid', 'uuid', 'uuid'],
  'dedicated print-ready release RPC exists'
);
select is_definer(
  'public',
  'release_current_artwork_version_for_print',
  array['uuid', 'uuid', 'uuid'],
  'release RPC is SECURITY DEFINER'
);
select is(
  (
    select proargnames
    from pg_catalog.pg_proc
    where oid =
      'public.release_current_artwork_version_for_print(uuid,uuid,uuid)'
        ::regprocedure
  ),
  array[
    'p_org_id',
    'p_placement_id',
    'p_expected_version_id',
    'print_ready_release_id',
    'artwork_version_id',
    'artwork_status',
    'replayed'
  ]::text[],
  'release RPC has exact input and return field names'
);
select is(
  (
    select proallargtypes::regtype[]::text[]
    from pg_catalog.pg_proc
    where oid =
      'public.release_current_artwork_version_for_print(uuid,uuid,uuid)'
        ::regprocedure
  ),
  array[
    'uuid',
    'uuid',
    'uuid',
    'uuid',
    'uuid',
    'text',
    'boolean'
  ]::text[],
  'release RPC has exact input and return field types'
);
select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.release_current_artwork_version_for_print(uuid,uuid,uuid)'
        ::regprocedure
  ),
  array['search_path=""']::text[],
  'release RPC has an empty search path'
);
select results_eq(
  $$
    select pg_catalog.pg_get_userbyid(routine.proowner)
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.release_current_artwork_version_for_print(uuid,uuid,uuid)'
        ::regprocedure
  $$,
  array['postgres'::name],
  'release RPC is owned by postgres'
);
select function_privs_are(
  'public',
  'release_current_artwork_version_for_print',
  array['uuid', 'uuid', 'uuid'],
  'anon',
  array[]::text[],
  'anon cannot execute release RPC'
);
select function_privs_are(
  'public',
  'release_current_artwork_version_for_print',
  array['uuid', 'uuid', 'uuid'],
  'authenticated',
  array['EXECUTE'],
  'authenticated can execute release RPC'
);
select ok(
  not has_function_privilege(
    'public',
    'public.release_current_artwork_version_for_print(uuid,uuid,uuid)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute release RPC'
);
select results_eq(
  $$
    select count(*)
    from pg_catalog.pg_proc as routine
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = routine.pronamespace
    where namespace.nspname = 'public'
      and routine.proname = 'release_current_artwork_version_for_print'
  $$,
  array[1::bigint],
  'release RPC has exactly one overload'
);
-- Tenant, actor, placement, immutable history, and Storage fixtures.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
)
select
  ('11000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  'release-' || n || '@example.com',
  'x',
  '{}'::jsonb,
  now(),
  now()
from generate_series(1, 13) as fixture(n);

insert into public.organizations(id, name) values
  ('10000000-0000-0000-0000-000000000001', 'Release Tenant'),
  ('10000000-0000-0000-0000-000000000002', 'Foreign Tenant');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('12000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000001','owner','active'),
  ('12000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000002','administrator','active'),
  ('12000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000003','designer','active'),
  ('12000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000004','sales_manager','active'),
  ('12000000-0000-0000-0000-000000000005','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000005','salesperson','active'),
  ('12000000-0000-0000-0000-000000000006','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000006','salesperson','active'),
  ('12000000-0000-0000-0000-000000000007','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000007','salesperson','active'),
  ('12000000-0000-0000-0000-000000000008','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000008','finance','active'),
  ('12000000-0000-0000-0000-000000000009','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000009','advertiser','active'),
  ('12000000-0000-0000-0000-000000000010','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000010','owner','active'),
  ('12000000-0000-0000-0000-000000000011','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000011','owner','archived'),
  ('12000000-0000-0000-0000-000000000012','10000000-0000-0000-0000-000000000001','11000000-0000-0000-0000-000000000012','owner','active'),
  ('12000000-0000-0000-0000-000000000013','10000000-0000-0000-0000-000000000002','11000000-0000-0000-0000-000000000013','owner','active');

insert into public.profiles(
  id, normalized_email, active_organization_id, status
)
select
  ('11000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  'release-' || n || '@example.com',
  case
    when n in (12, 13)
      then '10000000-0000-0000-0000-000000000002'::uuid
    else '10000000-0000-0000-0000-000000000001'::uuid
  end,
  case when n = 10 then 'archived' else 'active' end
    ::public.record_status
from generate_series(1, 13) as fixture(n);

insert into public.advertisers(
  id, organization_id, name, normalized_name, category
) values
  ('13000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Release Advertiser','release advertiser','Retail');

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, category_exclusivity_enabled, status
) values (
  '14000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  'Release Campaign', 'East', 'Postcard', 'USD',
  '2028-03-05', '2028-03-01', '2028-03-02', '2028-03-03',
  '2028-03-04', 100, 0, 0, 16, 10000, false, 'selling'
);

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
)
select
  ('15000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  '10000000-0000-0000-0000-000000000001',
  '14000000-0000-0000-0000-000000000001',
  'Release ' || n,
  'Section ' || n,
  'reserved',
  10000,
  'USD'
from generate_series(1, 16) as fixture(n);

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage
) values (
  '16000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  '13000000-0000-0000-0000-000000000001',
  '14000000-0000-0000-0000-000000000001',
  '12000000-0000-0000-0000-000000000006',
  'reserved'
);

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
)
select
  ('17000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  '10000000-0000-0000-0000-000000000001',
  '14000000-0000-0000-0000-000000000001',
  ('15000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  '13000000-0000-0000-0000-000000000001',
  '16000000-0000-0000-0000-000000000001',
  '12000000-0000-0000-0000-000000000005',
  'reserved',
  10000,
  'USD',
  'Retail',
  case n
    when 5 then 'not_requested'
    when 6 then 'requested'
    when 7 then 'received'
    when 8 then 'revision_required'
    when 9 then 'print_ready'
    else 'approved'
  end::public.artwork_status
from generate_series(1, 16) as fixture(n);

insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
)
select
  ('18000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  '10000000-0000-0000-0000-000000000001',
  ('17000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  'Print-ready fixture ' || n,
  case when n = 14 then 2 else 1 end,
  now() + interval '1 day',
  '12000000-0000-0000-0000-000000000001'
from generate_series(1, 16) as fixture(n)
where n <> 10;

insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
)
select
  ('19000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  '10000000-0000-0000-0000-000000000001',
  ('18000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  1,
  'designer_created',
  '12000000-0000-0000-0000-000000000003'
from generate_series(1, 16) as fixture(n)
where n <> 10;

update public.artwork_packages as package
set current_version_id =
  ('19000000-0000-0000-0000-' ||
    right(package.id::text, 12))::uuid
where package.placement_id <>
  '17000000-0000-0000-0000-000000000011';

insert into public.artwork_review_decisions(
  id, organization_id, placement_id, artwork_package_id,
  artwork_version_id, reviewing_membership_id, decision, notes
)
select
  ('1a000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  '10000000-0000-0000-0000-000000000001',
  ('17000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  ('18000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  ('19000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  '12000000-0000-0000-0000-000000000001',
  case when n = 13 then 'request_revision' else 'approve' end,
  case when n = 13 then 'Revision required' else null end
from generate_series(1, 16) as fixture(n)
where n not in (10, 12);

insert into public.artwork_assets(
  id, organization_id, artwork_version_id, asset_role,
  storage_bucket, storage_object_path, original_filename,
  mime_type, byte_size, metadata
)
select
  ('1b000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  '10000000-0000-0000-0000-000000000001',
  ('19000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
  'final_artwork',
  'artwork-assets',
  'release/' || n || '/final.png',
  'final-' || n || '.png',
  'image/png',
  100 + n,
  '{}'::jsonb
from generate_series(1, 16) as fixture(n)
where n <> 10;

insert into storage.objects(bucket_id, name, metadata)
select
  'artwork-assets',
  'release/' || n || '/final.png',
  jsonb_build_object('size', (100 + n)::text, 'mimetype', 'image/png')
from generate_series(1, 16) as fixture(n)
where n <> 10;

-- Even a privileged direct insert must be structurally tied to an approval.
select throws_ok(
  $$
    insert into public.artwork_print_ready_releases(
      organization_id, placement_id, artwork_package_id,
      artwork_version_id, approval_review_decision_id,
      releasing_membership_id
    ) values (
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000013',
      '18000000-0000-0000-0000-000000000013',
      '19000000-0000-0000-0000-000000000013',
      '1a000000-0000-0000-0000-000000000013',
      '12000000-0000-0000-0000-000000000001'
    )
  $$,
  '55000',
  'ARTWORK_REVIEW_STATE_CONFLICT',
  'privileged direct release linked to request_revision is rejected'
);

-- Direct authenticated mutation is unavailable.
grant select on public.placements,public.opportunities to authenticated;
create policy test_legacy_placements_read on public.placements for select to authenticated using(public.is_internal_org_member(organization_id));
create policy test_legacy_opportunities_read on public.opportunities for select to authenticated using(public.is_internal_org_member(organization_id));
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';

select throws_ok(
  $$
    insert into public.artwork_print_ready_releases(
      organization_id, placement_id, artwork_package_id,
      artwork_version_id, approval_review_decision_id,
      releasing_membership_id
    ) values (
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000004',
      '18000000-0000-0000-0000-000000000004',
      '19000000-0000-0000-0000-000000000004',
      '1a000000-0000-0000-0000-000000000004',
      '12000000-0000-0000-0000-000000000001'
    )
  $$,
  '42501',
  'permission denied for table artwork_print_ready_releases',
  'authenticated direct release INSERT is denied'
);
select throws_ok(
  $$update public.artwork_print_ready_releases set created_at = now()$$,
  '42501',
  'permission denied for table artwork_print_ready_releases',
  'authenticated direct release UPDATE is denied'
);
select throws_ok(
  $$delete from public.artwork_print_ready_releases$$,
  '42501',
  'permission denied for table artwork_print_ready_releases',
  'authenticated direct release DELETE is denied'
);

-- Authentication, stale locator, tenant, and accepted role matrix denials.
select set_config('request.jwt.claim.sub', '', true);
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000004',
      '19000000-0000-0000-0000-000000000004'
    )
  $$,
  '28000', 'AUTH_REQUIRED',
  'release requires authentication'
);

set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000004',
      null
    )
  $$,
  '22023', 'ARTWORK_PRINT_READY_INVALID',
  'null expected version is rejected'
);
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000004',
      'not-a-uuid'
    )
  $$,
  '22P02',
  null,
  'malformed expected version is rejected at the SQL boundary'
);
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000004',
      '19000000-0000-0000-0000-000000000003'
    )
  $$,
  '55000', 'ARTWORK_PRINT_READY_STATE_CONFLICT',
  'stale or historical expected version is rejected'
);
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000099',
      '19000000-0000-0000-0000-000000000004'
    )
  $$,
  '22023', 'PLACEMENT_NOT_FOUND',
  'unknown placement is rejected safely'
);

select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000002',
      '17000000-0000-0000-0000-000000000004',
      '19000000-0000-0000-0000-000000000004'
    )
  $$,
  '42501', 'NOT_AUTHORIZED',
  'wrong active organization is rejected before object lookup'
);

set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000013';
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000004',
      '19000000-0000-0000-0000-000000000004'
    )
  $$,
  '42501', 'NOT_AUTHORIZED',
  'foreign organization actor is rejected'
);

select throws_ok(
  format(
    $sql$
      with auth_context as (
        select set_config('request.jwt.claim.sub', %L, true)
      )
      select *
      from public.release_current_artwork_version_for_print(
        (select '10000000-0000-0000-0000-000000000001'::uuid
         from auth_context),
        '17000000-0000-0000-0000-000000000004',
        '19000000-0000-0000-0000-000000000004'
      )
    $sql$,
    user_id::text
  ),
  '42501',
  'NOT_AUTHORIZED',
  label || ' cannot release print-ready artwork'
)
from (
  values
    ('11000000-0000-0000-0000-000000000004'::uuid, 'sales manager'),
    ('11000000-0000-0000-0000-000000000005'::uuid, 'placement-assigned salesperson'),
    ('11000000-0000-0000-0000-000000000006'::uuid, 'opportunity-assigned salesperson'),
    ('11000000-0000-0000-0000-000000000007'::uuid, 'unassigned salesperson'),
    ('11000000-0000-0000-0000-000000000008'::uuid, 'finance'),
    ('11000000-0000-0000-0000-000000000009'::uuid, 'advertiser'),
    ('11000000-0000-0000-0000-000000000010'::uuid, 'inactive profile'),
    ('11000000-0000-0000-0000-000000000011'::uuid, 'inactive membership'),
    ('11000000-0000-0000-0000-000000000012'::uuid, 'wrong-active-organization owner')
) as denied(user_id, label);

reset role;
select results_eq(
  $$
    select count(*)
    from public.artwork_print_ready_releases
    where placement_id =
      '17000000-0000-0000-0000-000000000004'
  $$,
  array[0::bigint],
  'all denied roles and contexts write no release'
);
select results_eq(
  $$
    select artwork_status
    from public.placements
    where id = '17000000-0000-0000-0000-000000000004'
  $$,
  array['approved'::public.artwork_status],
  'all denied roles and contexts leave status unchanged'
);
select results_eq(
  $$
    select count(*)
    from public.audit_events
    where entity_id =
      '17000000-0000-0000-0000-000000000004'
  $$,
  array[0::bigint],
  'all denied roles and contexts write no audit'
);

-- State and immutable approval/asset integrity denials.
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';

select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000010',
      '19000000-0000-0000-0000-000000000010'
    )
  $$,
  '55000', 'ARTWORK_PRINT_READY_STATE_CONFLICT',
  'missing package is rejected'
);
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000011',
      '19000000-0000-0000-0000-000000000011'
    )
  $$,
  '55000', 'ARTWORK_VERSION_STATE_CONFLICT',
  'null package current-version pointer is rejected'
);
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000012',
      '19000000-0000-0000-0000-000000000012'
    )
  $$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'missing approval decision is rejected'
);
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000013',
      '19000000-0000-0000-0000-000000000013'
    )
  $$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'revision-request decision never satisfies release eligibility'
);
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000014',
      '19000000-0000-0000-0000-000000000014'
    )
  $$,
  '55000', 'ARTWORK_ASSET_STATE_CONFLICT',
  'incomplete immutable asset set is rejected'
);

select throws_ok(
  format(
    $sql$
      select *
      from public.release_current_artwork_version_for_print(
        '10000000-0000-0000-0000-000000000001',
        %L,
        %L
      )
    $sql$,
    ('17000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
    ('19000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
  ),
  '55000',
  'ARTWORK_PRINT_READY_STATE_CONFLICT',
  label
)
from (
  values
    (5, 'not_requested status cannot release'),
    (6, 'requested status cannot release'),
    (7, 'received status cannot release'),
    (8, 'revision_required status cannot release'),
    (9, 'print_ready without a release cannot replay')
) as invalid_state(n, label);

select throws_ok(
  $$
    select * from public.transition_artwork_status(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000004',
      'print_ready'
    )
  $$,
  '55000', 'ARTWORK_PRINT_READY_RELEASE_REQUIRED',
  'generic transition cannot perform approved to print_ready'
);

reset role;
update public.placements set status = 'canceled'
where id = '17000000-0000-0000-0000-000000000004';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000004','19000000-0000-0000-0000-000000000004')$$,
  '55000', 'PLACEMENT_CANCELED',
  'canceled placement cannot be released'
);
reset role;
update public.placements set status = 'reserved'
where id = '17000000-0000-0000-0000-000000000004';

alter table public.artwork_assets
  drop constraint artwork_assets_asset_role_check;
set session_replication_role = replica;
update public.artwork_assets set asset_role = 'Malformed Role'
where id = '1b000000-0000-0000-0000-000000000004';
set session_replication_role = origin;
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000004','19000000-0000-0000-0000-000000000004')$$,
  '55000', 'ARTWORK_ASSET_STATE_CONFLICT',
  'malformed immutable asset state is rejected defensively'
);
reset role;
set session_replication_role = replica;
update public.artwork_assets set asset_role = 'final_artwork'
where id = '1b000000-0000-0000-0000-000000000004';
set session_replication_role = origin;
alter table public.artwork_assets
  add constraint artwork_assets_asset_role_check
  check (asset_role ~ '^[a-z][a-z0-9_]{0,79}$');

-- Every exact Storage object is reverified on first execution.
reset role;
set session_replication_role = replica;
update public.artwork_assets
set storage_object_path = 'release/15/missing.png'
where id = '1b000000-0000-0000-0000-000000000015';
set session_replication_role = origin;
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$
    select * from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000015',
      '19000000-0000-0000-0000-000000000015'
    )
  $$,
  '55000', 'ARTWORK_UPLOAD_NOT_FOUND',
  'wrong immutable Storage path is rejected'
);

reset role;
set session_replication_role = replica;
update public.artwork_assets
set storage_object_path = 'release/15/final.png'
where id = '1b000000-0000-0000-0000-000000000015';
delete from storage.objects
where bucket_id = 'artwork-assets'
  and name = 'release/15/final.png';
set session_replication_role = origin;
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_NOT_FOUND',
  'missing exact Storage object is rejected'
);

reset role;
insert into storage.objects(bucket_id, name, metadata) values
  ('artwork-assets','release/15/final.png','{"size":"115","mimetype":"image/png"}');
update storage.objects set metadata = '{"mimetype":"image/png"}'
where bucket_id = 'artwork-assets' and name = 'release/15/final.png';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'missing Storage size is rejected'
);

reset role;
update storage.objects set metadata =
  '{"size":"1e2","mimetype":"image/png"}'
where bucket_id = 'artwork-assets' and name = 'release/15/final.png';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'malformed Storage size is rejected'
);

reset role;
update storage.objects set metadata =
  '{"size":115.5,"mimetype":"image/png"}'
where bucket_id = 'artwork-assets' and name = 'release/15/final.png';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'decimal Storage size is rejected'
);

reset role;
update storage.objects set metadata =
  '{"size":"9999999999999999999","mimetype":"image/png"}'
where bucket_id = 'artwork-assets' and name = 'release/15/final.png';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'overflow Storage size is rejected'
);

reset role;
update storage.objects set metadata = '{"size":"115"}'
where bucket_id = 'artwork-assets' and name = 'release/15/final.png';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'missing Storage MIME is rejected'
);

reset role;
update storage.objects set metadata =
  '{"size":"115","mimetype":7}'
where bucket_id = 'artwork-assets' and name = 'release/15/final.png';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'malformed Storage MIME is rejected'
);

reset role;
update storage.objects set metadata =
  '{"size":"999","mimetype":"image/png"}'
where bucket_id = 'artwork-assets' and name = 'release/15/final.png';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'Storage size mismatch is rejected'
);

reset role;
update storage.objects set metadata =
  '{"size":"115","mimetype":"image/jpeg"}'
where bucket_id = 'artwork-assets' and name = 'release/15/final.png';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000015','19000000-0000-0000-0000-000000000015')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'Storage MIME mismatch is rejected'
);

reset role;
select results_eq(
  $$
    select count(*)
    from public.artwork_print_ready_releases
    where placement_id =
      '17000000-0000-0000-0000-000000000015'
  $$,
  array[0::bigint],
  'all Storage verification denials write no release'
);
select results_eq(
  $$
    select artwork_status
    from public.placements
    where id = '17000000-0000-0000-0000-000000000015'
  $$,
  array['approved'::public.artwork_status],
  'all Storage verification denials leave status approved'
);

create function pg_temp.c3a_immutable_state_snapshot(p_placement_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'package',
      (
        select to_jsonb(package)
        from public.artwork_packages as package
        where package.placement_id = p_placement_id
      ),
    'review_decisions',
      coalesce(
        (
          select jsonb_agg(to_jsonb(review) order by review.id)
          from public.artwork_review_decisions as review
          where review.placement_id = p_placement_id
        ),
        '[]'::jsonb
      ),
    'versions',
      coalesce(
        (
          select jsonb_agg(to_jsonb(version) order by version.id)
          from public.artwork_versions as version
          join public.artwork_packages as package
            on package.id = version.artwork_package_id
          where package.placement_id = p_placement_id
        ),
        '[]'::jsonb
      ),
    'assets',
      coalesce(
        (
          select jsonb_agg(to_jsonb(asset) order by asset.id)
          from public.artwork_assets as asset
          join public.artwork_versions as version
            on version.id = asset.artwork_version_id
          join public.artwork_packages as package
            on package.id = version.artwork_package_id
          where package.placement_id = p_placement_id
        ),
        '[]'::jsonb
      ),
    'intakes',
      coalesce(
        (
          select jsonb_agg(to_jsonb(intake) order by intake.id)
          from public.artwork_asset_intakes as intake
          where intake.placement_id = p_placement_id
        ),
        '[]'::jsonb
      ),
    'storage',
      coalesce(
        (
          select jsonb_agg(to_jsonb(object) order by object.bucket_id, object.name)
          from storage.objects as object
          join public.artwork_assets as asset
            on asset.storage_bucket = object.bucket_id
            and asset.storage_object_path = object.name
          join public.artwork_versions as version
            on version.id = asset.artwork_version_id
          join public.artwork_packages as package
            on package.id = version.artwork_package_id
          where package.placement_id = p_placement_id
        ),
        '[]'::jsonb
      )
  )
$$;

create function pg_temp.c3a_full_state_snapshot(p_placement_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_temp.c3a_immutable_state_snapshot(p_placement_id)
    || jsonb_build_object(
      'placement',
        (
          select to_jsonb(placement)
          from public.placements as placement
          where placement.id = p_placement_id
        ),
      'releases',
        coalesce(
          (
            select jsonb_agg(to_jsonb(release) order by release.id)
            from public.artwork_print_ready_releases as release
            where release.placement_id = p_placement_id
          ),
          '[]'::jsonb
        ),
      'audits',
        coalesce(
          (
            select jsonb_agg(to_jsonb(audit) order by audit.id)
            from public.audit_events as audit
            where audit.entity_id = p_placement_id
              or audit.entity_id in (
                select release.id
                from public.artwork_print_ready_releases as release
                where release.placement_id = p_placement_id
              )
          ),
          '[]'::jsonb
        )
    )
$$;

create temporary table first_execution_immutable_snapshot as
select pg_temp.c3a_immutable_state_snapshot(
  '17000000-0000-0000-0000-000000000001'
) as snapshot;

-- Accepted Owner first execution and exact replay.
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select results_eq(
  $$
    select artwork_version_id, artwork_status, replayed
    from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000001',
      '19000000-0000-0000-0000-000000000001'
    )
  $$,
  $$values (
    '19000000-0000-0000-0000-000000000001'::uuid,
    'print_ready'::text,
    false
  )$$,
  'Owner releases the exact current approved version'
);

reset role;
create temporary table first_release_snapshot as
select *
from public.artwork_print_ready_releases
where placement_id = '17000000-0000-0000-0000-000000000001';
grant select on first_release_snapshot to authenticated;

select results_eq(
  $$
    select
      release.artwork_version_id,
      release.approval_review_decision_id,
      release.releasing_membership_id,
      placement.artwork_status
    from public.artwork_print_ready_releases as release
    join public.placements as placement
      on placement.id = release.placement_id
    where release.placement_id =
      '17000000-0000-0000-0000-000000000001'
  $$,
  $$values (
    '19000000-0000-0000-0000-000000000001'::uuid,
    '1a000000-0000-0000-0000-000000000001'::uuid,
    '12000000-0000-0000-0000-000000000001'::uuid,
    'print_ready'::public.artwork_status
  )$$,
  'first execution records exact version, approval, releaser, and status'
);
select results_eq(
  $$
    select event_type, actor_user_id, entity_type, entity_id, details
    from public.audit_events
    where entity_id in (
      '17000000-0000-0000-0000-000000000001',
      (select id from first_release_snapshot)
    )
    order by event_type
  $$,
  $$
    select
      'artwork.print_ready_release_recorded'::text,
      '11000000-0000-0000-0000-000000000001'::uuid,
      'artwork_print_ready_release'::text,
      (select id from first_release_snapshot),
      jsonb_build_object(
        'placement_id',
          '17000000-0000-0000-0000-000000000001'::uuid,
        'artwork_package_id',
          '18000000-0000-0000-0000-000000000001'::uuid,
        'artwork_version_id',
          '19000000-0000-0000-0000-000000000001'::uuid,
        'approval_review_decision_id',
          '1a000000-0000-0000-0000-000000000001'::uuid,
        'releasing_membership_id',
          '12000000-0000-0000-0000-000000000001'::uuid
      )
    union all
    select
      'placement.artwork_status_changed'::text,
      '11000000-0000-0000-0000-000000000001'::uuid,
      'placement'::text,
      '17000000-0000-0000-0000-000000000001'::uuid,
      jsonb_build_object(
        'campaign_id',
          '14000000-0000-0000-0000-000000000001'::uuid,
        'old_artwork_status', 'approved',
        'new_artwork_status', 'print_ready'
      )
    order by 1
  $$,
  'first execution writes the exact status and release audit rows'
);
select results_eq(
  $$
    select pg_temp.c3a_immutable_state_snapshot(
      '17000000-0000-0000-0000-000000000001'
    )
  $$,
  $$select snapshot from first_execution_immutable_snapshot$$,
  'first execution leaves exact package, decision, version, asset, intake, and Storage rows unchanged'
);
select results_eq(
  $$
    select count(*)
    from public.artwork_versions
    where artwork_package_id =
      '18000000-0000-0000-0000-000000000001'
  $$,
  array[1::bigint],
  'first execution leaves immutable version history unchanged'
);
select results_eq(
  $$
    select count(*)
    from public.artwork_assets
    where artwork_version_id =
      '19000000-0000-0000-0000-000000000001'
  $$,
  array[1::bigint],
  'first execution leaves immutable assets unchanged'
);
select results_eq(
  $$
    select count(*)
    from public.artwork_asset_intakes
    where placement_id =
      '17000000-0000-0000-0000-000000000001'
  $$,
  array[0::bigint],
  'first execution leaves artwork intakes unchanged'
);
select results_eq(
  $$
    select metadata
    from storage.objects
    where bucket_id = 'artwork-assets'
      and name = 'release/1/final.png'
  $$,
  array['{"size":"101","mimetype":"image/png"}'::jsonb],
  'first execution leaves Storage unchanged'
);

create temporary table first_replay_state_snapshot as
select pg_temp.c3a_full_state_snapshot(
  '17000000-0000-0000-0000-000000000001'
) as snapshot;

create function pg_temp.c3a_release_visible_count(p_user_id uuid)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_count bigint;
begin
  perform set_config('request.jwt.claim.sub', p_user_id::text, true);

  select count(*)
  into v_count
  from public.artwork_print_ready_releases as release
  where release.placement_id =
    '17000000-0000-0000-0000-000000000001';

  return v_count;
end
$$;

grant execute on function pg_temp.c3a_release_visible_count(uuid)
  to authenticated;

set local role authenticated;
select results_eq(
  $$
    select label, pg_temp.c3a_release_visible_count(user_id)
    from (
      values
        ('owner', '11000000-0000-0000-0000-000000000001'::uuid),
        ('administrator', '11000000-0000-0000-0000-000000000002'::uuid),
        ('designer', '11000000-0000-0000-0000-000000000003'::uuid),
        ('sales manager', '11000000-0000-0000-0000-000000000004'::uuid),
        ('placement salesperson', '11000000-0000-0000-0000-000000000005'::uuid),
        ('opportunity salesperson', '11000000-0000-0000-0000-000000000006'::uuid),
        ('unassigned salesperson', '11000000-0000-0000-0000-000000000007'::uuid),
        ('finance', '11000000-0000-0000-0000-000000000008'::uuid),
        ('advertiser', '11000000-0000-0000-0000-000000000009'::uuid),
        ('inactive profile', '11000000-0000-0000-0000-000000000010'::uuid),
        ('inactive membership', '11000000-0000-0000-0000-000000000011'::uuid),
        ('wrong active organization', '11000000-0000-0000-0000-000000000012'::uuid),
        ('foreign organization', '11000000-0000-0000-0000-000000000013'::uuid)
    ) as actor(label, user_id)
    order by label
  $$,
  $$
    values
      ('administrator'::text, 1::bigint),
      ('advertiser'::text, 0::bigint),
      ('designer'::text, 1::bigint),
      ('finance'::text, 0::bigint),
      ('foreign organization'::text, 0::bigint),
      ('inactive membership'::text, 0::bigint),
      ('inactive profile'::text, 0::bigint),
      ('opportunity salesperson'::text, 1::bigint),
      ('owner'::text, 1::bigint),
      ('placement salesperson'::text, 1::bigint),
      ('sales manager'::text, 1::bigint),
      ('unassigned salesperson'::text, 0::bigint),
      ('wrong active organization'::text, 0::bigint)
  $$,
  'release history RLS matches the accepted role and actor-state matrix'
);

reset role;
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000003';
select results_eq(
  $$
    select print_ready_release_id, artwork_version_id,
      artwork_status, replayed
    from public.release_current_artwork_version_for_print(
      '10000000-0000-0000-0000-000000000001',
      '17000000-0000-0000-0000-000000000001',
      '19000000-0000-0000-0000-000000000001'
    )
  $$,
  $$
    select id, artwork_version_id, 'print_ready'::text, true
    from first_release_snapshot
  $$,
  'currently authorized Designer may exact-replay Owner release'
);

reset role;
select results_eq(
  $$
    select pg_temp.c3a_full_state_snapshot(
      '17000000-0000-0000-0000-000000000001'
    )
  $$,
  $$select snapshot from first_replay_state_snapshot$$,
  'replay preserves exact release, timestamp, actor, placement, package, decision, version, asset, intake, Storage, and audit rows'
);
select results_eq(
  $$
    select count(*)
    from public.audit_events
    where entity_id in (
      '17000000-0000-0000-0000-000000000001',
      (select id from first_release_snapshot)
    )
  $$,
  array[2::bigint],
  'replay writes no audit'
);

-- Administrator and Designer are also accepted on first execution and replay.
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000002';
select results_eq(
  $$select artwork_status, replayed from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000002','19000000-0000-0000-0000-000000000002')$$,
  $$values ('print_ready'::text, false)$$,
  'Administrator first execution succeeds'
);
select results_eq(
  $$select artwork_status, replayed from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000002','19000000-0000-0000-0000-000000000002')$$,
  $$values ('print_ready'::text, true)$$,
  'Administrator exact replay succeeds'
);

set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000003';
select results_eq(
  $$select artwork_status, replayed from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000003','19000000-0000-0000-0000-000000000003')$$,
  $$values ('print_ready'::text, false)$$,
  'Designer first execution succeeds'
);
select results_eq(
  $$select artwork_status, replayed from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000003','19000000-0000-0000-0000-000000000003')$$,
  $$values ('print_ready'::text, true)$$,
  'Designer exact replay succeeds'
);

-- Replay rejects changed locator, state, approval, placement, and authority.
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000001','19000000-0000-0000-0000-000000000002')$$,
  '55000', 'ARTWORK_PRINT_READY_STATE_CONFLICT',
  'replay rejects changed expected version'
);
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000002','19000000-0000-0000-0000-000000000001')$$,
  '55000', 'ARTWORK_PRINT_READY_STATE_CONFLICT',
  'replay rejects changed placement'
);

reset role;
insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
) values (
  '1c000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  '18000000-0000-0000-0000-000000000001',
  2,
  'designer_created',
  '12000000-0000-0000-0000-000000000003'
);
update public.artwork_packages
set current_version_id = '1c000000-0000-0000-0000-000000000001'
where id = '18000000-0000-0000-0000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000001','19000000-0000-0000-0000-000000000001')$$,
  '55000', 'ARTWORK_PRINT_READY_STATE_CONFLICT',
  'replay rejects changed package current-version pointer'
);
reset role;
update public.artwork_packages
set current_version_id = '19000000-0000-0000-0000-000000000001'
where id = '18000000-0000-0000-0000-000000000001';
select results_eq(
  $$
    select count(*)
    from public.artwork_print_ready_releases
    where artwork_version_id =
      '1c000000-0000-0000-0000-000000000001'
  $$,
  array[0::bigint],
  'historical version never receives a release'
);

reset role;
update public.placements set artwork_status = 'approved'
where id = '17000000-0000-0000-0000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000001','19000000-0000-0000-0000-000000000001')$$,
  '55000', 'ARTWORK_PRINT_READY_STATE_CONFLICT',
  'replay rejects regressed placement status'
);
reset role;
update public.placements set artwork_status = 'print_ready'
where id = '17000000-0000-0000-0000-000000000001';

set session_replication_role = replica;
update public.artwork_review_decisions set decision = 'request_revision', notes = 'x'
where id = '1a000000-0000-0000-0000-000000000001';
set session_replication_role = origin;
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000001','19000000-0000-0000-0000-000000000001')$$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'replay rejects changed approval decision'
);
reset role;
set session_replication_role = replica;
update public.artwork_review_decisions set decision = 'approve', notes = null
where id = '1a000000-0000-0000-0000-000000000001';
set session_replication_role = origin;

update public.organization_memberships set status = 'archived'
where id = '12000000-0000-0000-0000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000001','19000000-0000-0000-0000-000000000001')$$,
  '42501', 'NOT_AUTHORIZED',
  'replay rejects revoked caller authorization'
);
reset role;
update public.organization_memberships set status = 'active'
where id = '12000000-0000-0000-0000-000000000001';

-- Immutable trigger rejects even privileged update/delete.
select throws_ok(
  $$update public.artwork_print_ready_releases set created_at = now()$$,
  '55000', 'ARTWORK_PRINT_READY_RELEASE_IMMUTABLE',
  'privileged release UPDATE is rejected by immutable trigger'
);
select throws_ok(
  $$delete from public.artwork_print_ready_releases$$,
  '55000', 'ARTWORK_PRINT_READY_RELEASE_IMMUTABLE',
  'privileged release DELETE is rejected by immutable trigger'
);

-- Downstream audit failure proves release insert and status transition rollback.
create temporary table audit_failure_state_snapshot as
select pg_temp.c3a_full_state_snapshot(
  '17000000-0000-0000-0000-000000000016'
) as snapshot;

create function pg_temp.reject_release_audit()
returns trigger
language plpgsql
as $$
begin
  if new.event_type = 'artwork.print_ready_release_recorded' then
    raise exception using errcode = '55000', message = 'FORCED_AUDIT_FAILURE';
  end if;
  return new;
end
$$;

create trigger c3a_force_audit_failure
before insert on public.audit_events
for each row execute function pg_temp.reject_release_audit();

set local role authenticated;
set local "request.jwt.claim.sub" =
  '11000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.release_current_artwork_version_for_print('10000000-0000-0000-0000-000000000001','17000000-0000-0000-0000-000000000016','19000000-0000-0000-0000-000000000016')$$,
  '55000', 'FORCED_AUDIT_FAILURE',
  'downstream release audit failure is observable'
);
reset role;
drop trigger c3a_force_audit_failure on public.audit_events;

select results_eq(
  $$
    select pg_temp.c3a_full_state_snapshot(
      '17000000-0000-0000-0000-000000000016'
    )
  $$,
  $$select snapshot from audit_failure_state_snapshot$$,
  'audit failure rolls back exact release, status, package, decision, version, asset, intake, Storage, and audit state'
);
select results_eq(
  $$
    select artwork_status
    from public.placements
    where id = '17000000-0000-0000-0000-000000000016'
  $$,
  array['approved'::public.artwork_status],
  'audit failure rolls back placement transition'
);
select results_eq(
  $$
    select count(*)
    from public.audit_events
    where entity_id =
      '17000000-0000-0000-0000-000000000016'
  $$,
  array[0::bigint],
  'audit failure rolls back the earlier status audit'
);
select results_eq(
  $$
    select current_version_id
    from public.artwork_packages
    where id = '18000000-0000-0000-0000-000000000016'
  $$,
  array['19000000-0000-0000-0000-000000000016'::uuid],
  'audit failure leaves package pointer unchanged'
);
select results_eq(
  $$
    select count(*)
    from public.artwork_review_decisions
    where artwork_version_id =
      '19000000-0000-0000-0000-000000000016'
  $$,
  array[1::bigint],
  'audit failure leaves approval decision unchanged'
);
select results_eq(
  $$
    select count(*)
    from public.artwork_assets
    where artwork_version_id =
      '19000000-0000-0000-0000-000000000016'
  $$,
  array[1::bigint],
  'audit failure leaves assets unchanged'
);
select results_eq(
  $$
    select count(*)
    from public.artwork_asset_intakes
    where placement_id =
      '17000000-0000-0000-0000-000000000016'
  $$,
  array[0::bigint],
  'audit failure leaves artwork intakes unchanged'
);
select results_eq(
  $$
    select count(*)
    from storage.objects
    where bucket_id = 'artwork-assets'
      and name = 'release/16/final.png'
  $$,
  array[1::bigint],
  'audit failure leaves Storage unchanged'
);

-- Lifecycle: the immutable release permanently identifies version one.
select results_eq(
  $$
    select
      version.version_number,
      release.artwork_version_id,
      placement.artwork_status,
      count(*) over (
        partition by release.artwork_version_id
      ) as releases_for_version
    from public.artwork_print_ready_releases as release
    join public.artwork_versions as version
      on version.id = release.artwork_version_id
    join public.placements as placement
      on placement.id = release.placement_id
    where release.placement_id =
      '17000000-0000-0000-0000-000000000001'
  $$,
  $$values (
    1,
    '19000000-0000-0000-0000-000000000001'::uuid,
    'print_ready'::public.artwork_status,
    1::bigint
  )$$,
  'lifecycle permanently identifies exactly one released version one'
);

select * from finish();
rollback;

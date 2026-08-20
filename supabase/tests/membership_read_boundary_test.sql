begin;
create extension if not exists pgtap;
select no_plan();

select has_function('public', 'get_my_organization_choices', array[]::text[],
  'opaque self Organization-choice projection exists');
select has_function('public', 'get_current_membership_context', array[]::text[],
  'selected Membership context projection exists');
select has_function('public', 'set_active_organization_by_key', array['text'],
  'opaque Organization selection command exists');
select is(
  (
    select routine.provolatile
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.get_organization_member_display_names(uuid,uuid[])'::regprocedure
  ),
  'v'::"char",
  'locking member attribution RPC is PostgREST-compatible volatile'
);
select function_privs_are('public', 'get_my_organization_choices', array[]::text[],
  'authenticated', array['EXECUTE'], 'choices are authenticated-only');
select function_privs_are('public', 'get_current_membership_context', array[]::text[],
  'authenticated', array['EXECUTE'], 'current context is authenticated-only');
select function_privs_are('public', 'set_active_organization_by_key', array['text'],
  'authenticated', array['EXECUTE'], 'opaque selection is authenticated-only');
select ok(not pg_catalog.has_function_privilege(
  'anon', 'public.get_my_organization_choices()', 'EXECUTE'
), 'anonymous callers cannot list Organization choices');
select ok(not pg_catalog.has_function_privilege(
  'service_role', 'public.get_current_membership_context()', 'EXECUTE'
), 'service role cannot impersonate selected Membership context');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.organization_choice_key(uuid,uuid)', 'EXECUTE'
), 'opaque-key helper is private');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.set_active_organization(uuid)', 'EXECUTE'
), 'raw UUID Organization-selection command is no longer callable');
select ok(not pg_catalog.has_table_privilege(
  'authenticated', 'public.organization_memberships', 'SELECT'
), 'authenticated callers have no direct Membership table read');
select ok(not pg_catalog.has_table_privilege(
  'service_role', 'public.organization_memberships', 'SELECT'
), 'service role has no Membership table read grant');
select policies_are('public', 'organization_memberships', array[]::text[],
  'Membership table has no browser read policy');

insert into auth.users(id, email, encrypted_password, raw_user_meta_data, created_at, updated_at)
select
  ('1a000000-0000-4000-8000-' || lpad(user_no::text, 12, '0'))::uuid,
  'membership-boundary-' || user_no || '@example.com',
  'x', '{}', now(), now()
from generate_series(1, 9) as user_no;

insert into public.organizations(id, name, status)
values
  ('2a000000-0000-4000-8000-000000000001', 'Boundary Alpha', 'active'),
  ('2a000000-0000-4000-8000-000000000002', 'Boundary Beta', 'active'),
  ('2a000000-0000-4000-8000-000000000003', 'Boundary Archived', 'archived');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
)
values
  ('3a000000-0000-4000-8000-000000000001', '2a000000-0000-4000-8000-000000000001', '1a000000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('3a000000-0000-4000-8000-000000000002', '2a000000-0000-4000-8000-000000000001', '1a000000-0000-4000-8000-000000000002', 'salesperson', 'active'),
  ('3a000000-0000-4000-8000-000000000003', '2a000000-0000-4000-8000-000000000001', '1a000000-0000-4000-8000-000000000003', 'advertiser', 'active'),
  ('3a000000-0000-4000-8000-000000000004', '2a000000-0000-4000-8000-000000000001', '1a000000-0000-4000-8000-000000000004', 'owner', 'active'),
  ('3a000000-0000-4000-8000-000000000005', '2a000000-0000-4000-8000-000000000002', '1a000000-0000-4000-8000-000000000004', 'administrator', 'active'),
  ('3a000000-0000-4000-8000-000000000006', '2a000000-0000-4000-8000-000000000002', '1a000000-0000-4000-8000-000000000005', 'owner', 'archived'),
  ('3a000000-0000-4000-8000-000000000007', '2a000000-0000-4000-8000-000000000003', '1a000000-0000-4000-8000-000000000006', 'owner', 'active'),
  ('3a000000-0000-4000-8000-000000000008', '2a000000-0000-4000-8000-000000000001', '1a000000-0000-4000-8000-000000000007', 'sales_manager', 'active'),
  ('3a000000-0000-4000-8000-000000000009', '2a000000-0000-4000-8000-000000000001', '1a000000-0000-4000-8000-000000000008', 'designer', 'active'),
  ('3a000000-0000-4000-8000-000000000010', '2a000000-0000-4000-8000-000000000001', '1a000000-0000-4000-8000-000000000009', 'finance', 'active');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
)
select
  ('1a000000-0000-4000-8000-' || lpad(user_no::text, 12, '0'))::uuid,
  'Boundary User ' || user_no,
  'membership-boundary-' || user_no || '@example.com',
  case
    when user_no in (1, 2, 3, 4) then '2a000000-0000-4000-8000-000000000001'::uuid
    when user_no = 5 then '2a000000-0000-4000-8000-000000000002'::uuid
    when user_no = 6 then '2a000000-0000-4000-8000-000000000003'::uuid
    else '2a000000-0000-4000-8000-000000000001'::uuid
  end,
  'active'
from generate_series(1, 9) as user_no;

insert into public.advertisers(
  id, organization_id, name, normalized_name, category, status
) values (
  '4a000000-0000-4000-8000-000000000001',
  '2a000000-0000-4000-8000-000000000001',
  'Boundary Advertiser', 'boundary advertiser', 'services', 'active'
);
insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, status
) values (
  '5a000000-0000-4000-8000-000000000001',
  '2a000000-0000-4000-8000-000000000001',
  'Boundary Campaign', 'Boundary', 'print', 'USD',
  '2027-06-01', '2027-01-01', '2027-02-01', '2027-03-01',
  '2027-04-01', 100, 10000, 10000, 1, 10000, 'selling'
);
insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values (
  '6a000000-0000-4000-8000-000000000001',
  '2a000000-0000-4000-8000-000000000001',
  '5a000000-0000-4000-8000-000000000001',
  'Boundary Slot', 'A', 'reserved', 10000, 'USD'
);
insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage
) values (
  '7a000000-0000-4000-8000-000000000001',
  '2a000000-0000-4000-8000-000000000001',
  '4a000000-0000-4000-8000-000000000001',
  '5a000000-0000-4000-8000-000000000001',
  '3a000000-0000-4000-8000-000000000002', 'reserved'
);
insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency
) values (
  '8a000000-0000-4000-8000-000000000001',
  '2a000000-0000-4000-8000-000000000001',
  '5a000000-0000-4000-8000-000000000001',
  '6a000000-0000-4000-8000-000000000001',
  '4a000000-0000-4000-8000-000000000001',
  '7a000000-0000-4000-8000-000000000001',
  '3a000000-0000-4000-8000-000000000002', 'reserved', 10000, 'USD'
);
insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
) values (
  '9a000000-0000-4000-8000-000000000001',
  '2a000000-0000-4000-8000-000000000001',
  '8a000000-0000-4000-8000-000000000001',
  'Boundary artwork', 1, '2027-02-01T12:00:00Z',
  '3a000000-0000-4000-8000-000000000001'
);
insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
) values (
  'aa000000-0000-4000-8000-000000000001',
  '2a000000-0000-4000-8000-000000000001',
  '9a000000-0000-4000-8000-000000000001', 1,
  'designer_created', '3a000000-0000-4000-8000-000000000009'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000001', true);

select throws_ok(
  $$select * from public.organization_memberships$$,
  '42501', 'permission denied for table organization_memberships',
  'Owner cannot read raw Membership rows'
);
select results_eq(
  $$select organization_name, membership_role from public.get_my_organization_choices()$$,
  $$values ('Boundary Alpha'::text, 'owner'::public.organization_role)$$,
  'Owner sees only their own active Organization choice'
);

reset role;
update public.profiles
set status = 'archived'
where id = '1a000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000001', true);
select is(
  (select count(*) from public.get_my_organization_choices()),
  0::bigint,
  'archived Profile cannot enumerate otherwise active Organization choices'
);
reset role;
update public.profiles
set status = 'active'
where id = '1a000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000001', true);
select is(
  (select count(*) from public.get_my_organization_choices()
    where organization_key ~ '^org1_[0-9a-f]{64}$'),
  1::bigint,
  'Organization choices use one canonical opaque key'
);
select is(
  (select count(*) from public.get_my_organization_choices()
    where organization_key like '%2a000000%'),
  0::bigint,
  'Organization choices do not expose raw Organization UUIDs'
);
do $capture$
begin
  perform set_config(
    'atlas_test.user_one_choice_key',
    (select organization_key from public.get_my_organization_choices()),
    true
  );
end
$capture$;
select results_eq(
  $$
    select membership_id, organization_id, membership_role, membership_status
    from public.get_current_membership_context()
  $$,
  $$values (
    '3a000000-0000-4000-8000-000000000001'::uuid,
    '2a000000-0000-4000-8000-000000000001'::uuid,
    'owner'::public.organization_role,
    'active'::public.record_status
  )$$,
  'current context returns exactly the caller selected internal Membership'
);

select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000002', true);
select results_eq(
  $$select organization_name, membership_role from public.get_my_organization_choices()$$,
  $$values ('Boundary Alpha'::text, 'salesperson'::public.organization_role)$$,
  'Salesperson sees only their own Organization choice, not a member directory'
);
select is(
  (select count(*) from public.get_current_membership_context()),
  1::bigint,
  'Salesperson can resolve only their own selected context'
);
select is(
  (
    select count(*)
    from public.get_organization_member_display_names(
      '2a000000-0000-4000-8000-000000000001',
      array['3a000000-0000-4000-8000-000000000008']::uuid[]
    )
  ),
  0::bigint,
  'Salesperson cannot resolve a member outside visible Artwork lineage'
);
select results_eq(
  $$
    select membership_id
    from public.get_organization_member_display_names(
      '2a000000-0000-4000-8000-000000000001',
      array[
        '3a000000-0000-4000-8000-000000000001',
        '3a000000-0000-4000-8000-000000000002',
        '3a000000-0000-4000-8000-000000000009',
        '3a000000-0000-4000-8000-000000000010'
      ]::uuid[]
    )
    order by membership_id
  $$,
  $$values
    ('3a000000-0000-4000-8000-000000000001'::uuid),
    ('3a000000-0000-4000-8000-000000000002'::uuid),
    ('3a000000-0000-4000-8000-000000000009'::uuid)
  $$,
  'Salesperson resolves only self and members in visible Artwork lineage'
);

select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000003', true);
select is(
  (select count(*) from public.get_my_organization_choices()),
  1::bigint,
  'external Membership remains discoverable for safe workspace denial'
);
select is(
  (select count(*) from public.get_current_membership_context()),
  0::bigint,
  'external Membership cannot resolve internal workspace context'
);
select is(
  (
    select count(*) from public.get_organization_member_display_names(
      '2a000000-0000-4000-8000-000000000001',
      array['3a000000-0000-4000-8000-000000000001']::uuid[]
    )
  ),
  0::bigint,
  'external Membership cannot resolve internal attribution'
);

select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000007', true);
select results_eq(
  $$
    select membership_id
    from public.get_organization_member_display_names(
      '2a000000-0000-4000-8000-000000000001',
      array[
        '3a000000-0000-4000-8000-000000000002',
        '3a000000-0000-4000-8000-000000000008',
        '3a000000-0000-4000-8000-000000000009'
      ]::uuid[]
    )
    order by membership_id
  $$,
  $$values
    ('3a000000-0000-4000-8000-000000000002'::uuid),
    ('3a000000-0000-4000-8000-000000000008'::uuid)
  $$,
  'Sales Manager sees only the sales team, not Designer attribution'
);

select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000008', true);
select results_eq(
  $$
    select membership_id
    from public.get_organization_member_display_names(
      '2a000000-0000-4000-8000-000000000001',
      array[
        '3a000000-0000-4000-8000-000000000002',
        '3a000000-0000-4000-8000-000000000009',
        '3a000000-0000-4000-8000-000000000010'
      ]::uuid[]
    )
    order by membership_id
  $$,
  $$values
    ('3a000000-0000-4000-8000-000000000002'::uuid),
    ('3a000000-0000-4000-8000-000000000009'::uuid)
  $$,
  'Designer resolves only self and visible Artwork lineage'
);

select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000009', true);
select is(
  (
    select count(*)
    from public.get_organization_member_display_names(
      '2a000000-0000-4000-8000-000000000001',
      array['3a000000-0000-4000-8000-000000000001']::uuid[]
    )
  ),
  0::bigint,
  'Finance cannot enumerate Artwork member attribution'
);

select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000004', true);
select is(
  (select count(*) from public.get_my_organization_choices()),
  2::bigint,
  'multi-Membership user sees exactly their two own active choices'
);
select isnt(
  current_setting('atlas_test.user_one_choice_key'),
  (select organization_key from public.get_my_organization_choices()
    where organization_name = 'Boundary Alpha'),
  'choice keys are bound to the authenticated user as well as Organization'
);
select lives_ok(
  format('select public.set_active_organization_by_key(%L)',
    (select organization_key from public.get_my_organization_choices()
      where organization_name = 'Boundary Beta')),
  'opaque self-choice switches selected Organization'
);
select is(
  (select active_organization_id from public.profiles
    where id = '1a000000-0000-4000-8000-000000000004'),
  '2a000000-0000-4000-8000-000000000002'::uuid,
  'opaque selection updates only the caller Profile'
);
select results_eq(
  $$select organization_id, membership_role from public.get_current_membership_context()$$,
  $$values (
    '2a000000-0000-4000-8000-000000000002'::uuid,
    'administrator'::public.organization_role
  )$$,
  'current context follows the newly selected Organization'
);
select throws_ok(
  format('select public.set_active_organization_by_key(%L)',
    current_setting('atlas_test.user_one_choice_key')),
  '42501', 'INVALID_ACTIVE_ORGANIZATION',
  'another user opaque choice cannot be replayed'
);
select throws_ok(
  $$select public.set_active_organization_by_key('2a000000-0000-4000-8000-000000000001')$$,
  '22023', 'INVALID_ACTIVE_ORGANIZATION',
  'raw Organization UUID is rejected as a selection key'
);

reset role;
delete from public.profiles
where id = '1a000000-0000-4000-8000-000000000004';
set local role authenticated;
select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000004', true);
select is(
  (select count(*) from public.get_my_organization_choices()),
  2::bigint,
  'Profile-less internal member can recover their own choices'
);
select lives_ok(
  format('select public.set_active_organization_by_key(%L)',
    (select organization_key from public.get_my_organization_choices()
      where organization_name = 'Boundary Alpha')),
  'opaque selection recreates a missing active Profile'
);
select results_eq(
  $$
    select status, active_organization_id
    from public.profiles
    where id = '1a000000-0000-4000-8000-000000000004'
  $$,
  $$values (
    'active'::public.record_status,
    '2a000000-0000-4000-8000-000000000001'::uuid
  )$$,
  'recovered Profile stores only the selected authorized Organization'
);

select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000005', true);
select is(
  (select count(*) from public.get_my_organization_choices()),
  0::bigint,
  'archived Membership does not produce an Organization choice'
);
select is(
  (select count(*) from public.get_current_membership_context()),
  0::bigint,
  'archived Membership does not produce current context'
);

select set_config('request.jwt.claim.sub', '1a000000-0000-4000-8000-000000000006', true);
select is(
  (select count(*) from public.get_my_organization_choices()),
  0::bigint,
  'archived Organization does not produce an Organization choice'
);
select is(
  (select count(*) from public.get_current_membership_context()),
  0::bigint,
  'archived Organization does not produce current context'
);

reset role;
select * from finish();
rollback;

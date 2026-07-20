begin;
create extension if not exists pgtap;

select plan(29);

select is(
  (
    select count(*)
    from pg_catalog.pg_proc as routine
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = routine.pronamespace
    where namespace.nspname = 'public'
      and routine.proname = 'get_organization_member_display_names'
  ),
  1::bigint,
  'exactly one member display-name RPC overload exists'
);
select has_function(
  'public',
  'get_organization_member_display_names',
  array['uuid', 'uuid[]'],
  'member display-name RPC has the exact argument types'
);
select function_returns(
  'public',
  'get_organization_member_display_names',
  array['uuid', 'uuid[]'],
  'setof record',
  'member display-name RPC returns a table record'
);
select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[3:5]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[3:5])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.get_organization_member_display_names(uuid,uuid[])'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'membership_id',
      'display_name',
      'membership_status'
    ]::text[]),
    'types',
    to_jsonb(array[
      'uuid',
      'text',
      'record_status'
    ]::text[])
  ),
  'member display-name return columns and types are exact'
);
select is_definer(
  'public',
  'get_organization_member_display_names',
  array['uuid', 'uuid[]'],
  'member display-name RPC is security definer'
);
select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.get_organization_member_display_names(uuid,uuid[])'::regprocedure
  ),
  array['search_path=""']::text[],
  'member display-name RPC has an empty search path'
);
select ok(
  not has_function_privilege(
    'public',
    'public.get_organization_member_display_names(uuid,uuid[])',
    'EXECUTE'
  ),
  'PUBLIC cannot execute member display-name RPC'
);
select function_privs_are(
  'public',
  'get_organization_member_display_names',
  array['uuid', 'uuid[]'],
  'anon',
  array[]::text[],
  'anon cannot execute member display-name RPC'
);
select function_privs_are(
  'public',
  'get_organization_member_display_names',
  array['uuid', 'uuid[]'],
  'authenticated',
  array['EXECUTE'],
  'authenticated can execute member display-name RPC'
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
  ('16000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'b5a-user-' || user_no || '@example.com',
  'x',
  '{}',
  now(),
  now()
from generate_series(1, 9) as user_no;

insert into public.organizations(id, name, status)
values
  ('26000000-0000-0000-0000-000000000001', 'Atlas B5A', 'active'),
  ('26000000-0000-0000-0000-000000000002', 'Atlas B5A Other', 'active'),
  ('26000000-0000-0000-0000-000000000003', 'Atlas B5A Inactive', 'archived');

insert into public.organization_memberships(
  id,
  organization_id,
  user_id,
  role,
  status
)
values
  ('36000000-0000-0000-0000-000000000001', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000002', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000002', 'designer', 'active'),
  ('36000000-0000-0000-0000-000000000003', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000003', 'salesperson', 'archived'),
  ('36000000-0000-0000-0000-000000000004', '26000000-0000-0000-0000-000000000002', '16000000-0000-0000-0000-000000000004', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000005', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000005', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000006', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000006', 'owner', 'archived'),
  ('36000000-0000-0000-0000-000000000007', '26000000-0000-0000-0000-000000000003', '16000000-0000-0000-0000-000000000007', 'owner', 'active'),
  ('36000000-0000-0000-0000-000000000008', '26000000-0000-0000-0000-000000000001', '16000000-0000-0000-0000-000000000008', 'owner', 'active');

insert into public.profiles(
  id,
  display_name,
  normalized_email,
  active_organization_id,
  status
)
values
  ('16000000-0000-0000-0000-000000000001', ' Caller Active ', 'b5a-user-1@example.com', '26000000-0000-0000-0000-000000000001', 'active'),
  ('16000000-0000-0000-0000-000000000002', ' Teammate Active ', 'b5a-user-2@example.com', '26000000-0000-0000-0000-000000000001', 'active'),
  ('16000000-0000-0000-0000-000000000003', ' Former Teammate ', 'b5a-user-3@example.com', '26000000-0000-0000-0000-000000000001', 'active'),
  ('16000000-0000-0000-0000-000000000004', ' Other Organization ', 'b5a-user-4@example.com', '26000000-0000-0000-0000-000000000002', 'active'),
  ('16000000-0000-0000-0000-000000000005', ' Inactive Profile ', 'b5a-user-5@example.com', '26000000-0000-0000-0000-000000000001', 'archived'),
  ('16000000-0000-0000-0000-000000000006', ' Inactive Membership ', 'b5a-user-6@example.com', '26000000-0000-0000-0000-000000000001', 'active'),
  ('16000000-0000-0000-0000-000000000007', ' Inactive Organization ', 'b5a-user-7@example.com', '26000000-0000-0000-0000-000000000003', 'active'),
  ('16000000-0000-0000-0000-000000000008', ' Mismatched Organization ', 'b5a-user-8@example.com', '26000000-0000-0000-0000-000000000002', 'active'),
  ('16000000-0000-0000-0000-000000000009', ' No Membership ', 'b5a-user-9@example.com', '26000000-0000-0000-0000-000000000001', 'active');

select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000001', array[]::uuid[])$$,
  '28000',
  'AUTH_REQUIRED',
  'member display-name RPC requires auth.uid()'
);

set local role authenticated;

set local "request.jwt.claim.sub" = '16000000-0000-0000-0000-000000000005';
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000001', array[]::uuid[])$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive caller profile is denied'
);

set local "request.jwt.claim.sub" = '16000000-0000-0000-0000-000000000006';
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000001', array[]::uuid[])$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive caller membership is denied'
);

set local "request.jwt.claim.sub" = '16000000-0000-0000-0000-000000000007';
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000003', array[]::uuid[])$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive organization is denied'
);

set local "request.jwt.claim.sub" = '16000000-0000-0000-0000-000000000008';
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000001', array[]::uuid[])$$,
  '42501',
  'NOT_AUTHORIZED',
  'active-organization mismatch is denied'
);

set local "request.jwt.claim.sub" = '16000000-0000-0000-0000-000000000009';
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000001', array[]::uuid[])$$,
  '42501',
  'NOT_AUTHORIZED',
  'caller without a requested-organization membership is denied'
);

set local "request.jwt.claim.sub" = '16000000-0000-0000-0000-000000000001';

select results_eq(
  $$
    select membership_id, display_name, membership_status
    from public.get_organization_member_display_names(
      '26000000-0000-0000-0000-000000000001',
      array[
        '36000000-0000-0000-0000-000000000001',
        '36000000-0000-0000-0000-000000000002',
        '36000000-0000-0000-0000-000000000003'
      ]::uuid[]
    )
    order by membership_id
  $$,
  $$
    values
      ('36000000-0000-0000-0000-000000000001'::uuid, 'Caller Active'::text, 'active'::public.record_status),
      ('36000000-0000-0000-0000-000000000002'::uuid, 'Teammate Active'::text, 'active'::public.record_status),
      ('36000000-0000-0000-0000-000000000003'::uuid, 'Former Teammate'::text, 'archived'::public.record_status)
  $$,
  'same-organization active and archived memberships return exact safe display fields'
);
select is(
  (
    select count(*)
    from public.get_organization_member_display_names(
      '26000000-0000-0000-0000-000000000001',
      array['36000000-0000-0000-0000-000000000004']::uuid[]
    )
  ),
  0::bigint,
  'cross-organization membership ID returns no row'
);
select results_eq(
  $$
    select membership_id
    from public.get_organization_member_display_names(
      '26000000-0000-0000-0000-000000000001',
      array[
        '36000000-0000-0000-0000-000000000002',
        '36000000-0000-0000-0000-000000000004'
      ]::uuid[]
    )
  $$,
  $$values ('36000000-0000-0000-0000-000000000002'::uuid)$$,
  'mixed membership IDs return only same-organization rows'
);
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000002', array['36000000-0000-0000-0000-000000000004']::uuid[])$$,
  '42501',
  'NOT_AUTHORIZED',
  'caller cannot select another organization through p_org_id'
);
select is(
  (
    select count(*)
    from public.get_organization_member_display_names(
      '26000000-0000-0000-0000-000000000001',
      array['ffffffff-ffff-ffff-ffff-ffffffffffff']::uuid[]
    )
  ),
  0::bigint,
  'nonexistent membership ID returns no row'
);
select is(
  (
    select count(*)
    from public.get_organization_member_display_names(
      '26000000-0000-0000-0000-000000000001',
      array[]::uuid[]
    )
  ),
  0::bigint,
  'empty membership array returns zero rows'
);
select is(
  (
    select count(*)
    from public.get_organization_member_display_names(
      '26000000-0000-0000-0000-000000000001',
      array[
        '36000000-0000-0000-0000-000000000002',
        '36000000-0000-0000-0000-000000000002'
      ]::uuid[]
    )
  ),
  1::bigint,
  'duplicate membership IDs return one row per membership'
);
select throws_ok(
  $$select * from public.get_organization_member_display_names(null, array[]::uuid[])$$,
  '22023',
  'INVALID_MEMBER_DISPLAY_REQUEST',
  'null organization ID is rejected safely'
);
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000001', null)$$,
  '22023',
  'INVALID_MEMBER_DISPLAY_REQUEST',
  'null membership array is rejected safely'
);
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000001', array['36000000-0000-0000-0000-000000000001'::uuid, null])$$,
  '22023',
  'INVALID_MEMBER_DISPLAY_REQUEST',
  'null membership array element is rejected safely'
);
select throws_ok(
  $$select * from public.get_organization_member_display_names('26000000-0000-0000-0000-000000000001', array(select gen_random_uuid() from generate_series(1, 501)))$$,
  '22023',
  'INVALID_MEMBER_DISPLAY_REQUEST',
  'oversized membership array is rejected safely'
);
select results_eq(
  $$select id from public.profiles order by id$$,
  $$values ('16000000-0000-0000-0000-000000000001'::uuid)$$,
  'direct authenticated profile selection remains self-only'
);

reset role;

select policies_are(
  'public',
  'profiles',
  array['profiles_select_self', 'profiles_update_self'],
  'existing profile RLS policies are unchanged'
);
select table_privs_are(
  'public',
  'profiles',
  'authenticated',
  array['SELECT'],
  'authenticated profile-table grants are unchanged'
);

select * from finish();
rollback;

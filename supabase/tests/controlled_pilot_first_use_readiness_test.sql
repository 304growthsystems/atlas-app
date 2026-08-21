begin;
create extension if not exists pgtap;
select no_plan();

select has_function(
  'public', 'get_selected_organization_first_use_readiness', array['uuid'],
  'Controlled Pilot first-use readiness RPC exists'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_selected_organization_first_use_readiness(uuid)'::regprocedure
  ),
  'TABLE(setup_state text, projection text, timezone_state text, has_active_service boolean, has_active_client boolean, has_active_client_service boolean, has_active_obligation boolean)',
  'readiness result shape is exact and identifier-free'
);
select ok((
  select procedure.prosecdef
    and procedure.provolatile = 's'
    and procedure.proconfig = array['search_path=""']::text[]
  from pg_catalog.pg_proc as procedure
  where procedure.oid =
    'public.get_selected_organization_first_use_readiness(uuid)'::regprocedure
), 'readiness RPC is stable SECURITY DEFINER with an empty search path');
select function_privs_are(
  'public', 'get_selected_organization_first_use_readiness', array['uuid'],
  'authenticated', array['EXECUTE'],
  'authenticated is the only application role with EXECUTE'
);
select ok(not pg_catalog.has_function_privilege(
  'anon',
  'public.get_selected_organization_first_use_readiness(uuid)',
  'EXECUTE'
), 'anonymous callers have no EXECUTE');
select ok(not pg_catalog.has_function_privilege(
  'service_role',
  'public.get_selected_organization_first_use_readiness(uuid)',
  'EXECUTE'
), 'service role has no EXECUTE');
select ok(not exists (
  select 1
  from pg_catalog.pg_proc as procedure
  cross join lateral pg_catalog.aclexplode(
    coalesce(procedure.proacl, pg_catalog.acldefault('f', procedure.proowner))
  ) as privilege
  where procedure.oid =
    'public.get_selected_organization_first_use_readiness(uuid)'::regprocedure
    and privilege.grantee = 0
    and privilege.privilege_type = 'EXECUTE'
), 'PUBLIC receives no implicit execution privilege');
select ok(
  pg_catalog.pg_get_function_result(
    'public.get_selected_organization_first_use_readiness(uuid)'::regprocedure
  ) !~* '(uuid|_id|count|name)',
  'result contract exposes no identifier, count, or name field'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('c8100000-0000-4000-8000-000000000001', 'readiness-owner@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000002', 'readiness-admin@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000003', 'readiness-manager@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000004', 'readiness-sales@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000005', 'readiness-designer@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000006', 'readiness-finance@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000007', 'readiness-advertiser@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000008', 'readiness-wrong-selection@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000009', 'readiness-inactive-profile@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000010', 'readiness-inactive-member@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000011', 'readiness-inactive-org@example.com', 'x', '{}', now(), now()),
  ('c8100000-0000-4000-8000-000000000012', 'readiness-multi@example.com', 'x', '{}', now(), now());

insert into public.organizations(
  id, name, status, timezone, timezone_confirmed
) values
  ('c8200000-0000-4000-8000-000000000001', 'Readiness Primary', 'active', 'Not/A_Timezone', false),
  ('c8200000-0000-4000-8000-000000000002', 'Readiness Foreign', 'active', 'UTC', true),
  ('c8200000-0000-4000-8000-000000000003', 'Readiness Archived', 'archived', 'UTC', true);

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('c8300000-0000-4000-8000-000000000001', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('c8300000-0000-4000-8000-000000000002', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000002', 'administrator', 'active'),
  ('c8300000-0000-4000-8000-000000000003', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000003', 'sales_manager', 'active'),
  ('c8300000-0000-4000-8000-000000000004', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000004', 'salesperson', 'active'),
  ('c8300000-0000-4000-8000-000000000005', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000005', 'designer', 'active'),
  ('c8300000-0000-4000-8000-000000000006', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000006', 'finance', 'active'),
  ('c8300000-0000-4000-8000-000000000007', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000007', 'advertiser', 'active'),
  ('c8300000-0000-4000-8000-000000000008', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000008', 'administrator', 'active'),
  ('c8300000-0000-4000-8000-000000000009', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000009', 'administrator', 'active'),
  ('c8300000-0000-4000-8000-000000000010', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000010', 'administrator', 'archived'),
  ('c8300000-0000-4000-8000-000000000011', 'c8200000-0000-4000-8000-000000000003', 'c8100000-0000-4000-8000-000000000011', 'owner', 'active'),
  ('c8300000-0000-4000-8000-000000000012', 'c8200000-0000-4000-8000-000000000001', 'c8100000-0000-4000-8000-000000000012', 'sales_manager', 'active'),
  ('c8300000-0000-4000-8000-000000000013', 'c8200000-0000-4000-8000-000000000002', 'c8100000-0000-4000-8000-000000000012', 'sales_manager', 'active'),
  ('c8300000-0000-4000-8000-000000000014', 'c8200000-0000-4000-8000-000000000002', 'c8100000-0000-4000-8000-000000000001', 'owner', 'active');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values
  ('c8100000-0000-4000-8000-000000000001', 'Readiness Owner', 'readiness-owner@example.com', 'c8200000-0000-4000-8000-000000000001', 'active'),
  ('c8100000-0000-4000-8000-000000000002', 'Readiness Admin', 'readiness-admin@example.com', 'c8200000-0000-4000-8000-000000000001', 'active'),
  ('c8100000-0000-4000-8000-000000000003', 'Readiness Manager', 'readiness-manager@example.com', 'c8200000-0000-4000-8000-000000000001', 'active'),
  ('c8100000-0000-4000-8000-000000000004', 'Readiness Sales', 'readiness-sales@example.com', 'c8200000-0000-4000-8000-000000000001', 'active'),
  ('c8100000-0000-4000-8000-000000000005', 'Readiness Designer', 'readiness-designer@example.com', 'c8200000-0000-4000-8000-000000000001', 'active'),
  ('c8100000-0000-4000-8000-000000000006', 'Readiness Finance', 'readiness-finance@example.com', 'c8200000-0000-4000-8000-000000000001', 'active'),
  ('c8100000-0000-4000-8000-000000000007', 'Readiness Advertiser', 'readiness-advertiser@example.com', 'c8200000-0000-4000-8000-000000000001', 'active'),
  ('c8100000-0000-4000-8000-000000000008', 'Readiness Wrong Selection', 'readiness-wrong-selection@example.com', 'c8200000-0000-4000-8000-000000000002', 'active'),
  ('c8100000-0000-4000-8000-000000000009', 'Readiness Inactive Profile', 'readiness-inactive-profile@example.com', 'c8200000-0000-4000-8000-000000000001', 'archived'),
  ('c8100000-0000-4000-8000-000000000010', 'Readiness Inactive Member', 'readiness-inactive-member@example.com', 'c8200000-0000-4000-8000-000000000001', 'active'),
  ('c8100000-0000-4000-8000-000000000011', 'Readiness Inactive Org', 'readiness-inactive-org@example.com', 'c8200000-0000-4000-8000-000000000003', 'active'),
  ('c8100000-0000-4000-8000-000000000012', 'Readiness Multi', 'readiness-multi@example.com', 'c8200000-0000-4000-8000-000000000002', 'active');

-- Foreign active data and local non-operational lifecycle rows must not make
-- the selected Organization look operational.
insert into public.service_definitions(
  id, organization_id, code, name, status
) values
  ('c8500000-0000-4000-8000-000000000001', 'c8200000-0000-4000-8000-000000000001', 'local_draft', 'Local Draft', 'draft'),
  ('c8500000-0000-4000-8000-000000000002', 'c8200000-0000-4000-8000-000000000001', 'local_retired', 'Local Retired', 'retired'),
  ('c8500000-0000-4000-8000-000000000003', 'c8200000-0000-4000-8000-000000000002', 'foreign_active', 'Foreign Active', 'active');

insert into public.clients(
  id, organization_id, name, normalized_name, status,
  primary_account_owner_membership_id
) values
  ('c8400000-0000-4000-8000-000000000001', 'c8200000-0000-4000-8000-000000000001', 'Local Archived', 'local archived', 'archived', 'c8300000-0000-4000-8000-000000000001'),
  ('c8400000-0000-4000-8000-000000000002', 'c8200000-0000-4000-8000-000000000002', 'Foreign Active', 'foreign active', 'active', 'c8300000-0000-4000-8000-000000000014');

insert into public.client_services(
  id, organization_id, client_id, service_definition_id, status,
  primary_owner_membership_id, started_on, ended_on
) values
  ('c8600000-0000-4000-8000-000000000001', 'c8200000-0000-4000-8000-000000000001', 'c8400000-0000-4000-8000-000000000001', 'c8500000-0000-4000-8000-000000000002', 'ended', 'c8300000-0000-4000-8000-000000000001', current_date - 10, current_date - 1),
  ('c8600000-0000-4000-8000-000000000002', 'c8200000-0000-4000-8000-000000000002', 'c8400000-0000-4000-8000-000000000002', 'c8500000-0000-4000-8000-000000000003', 'active', 'c8300000-0000-4000-8000-000000000014', current_date - 10, null);

insert into public.service_obligations(
  id, organization_id, client_service_id, code, title, status,
  schedule_type, anchor_on
) values
  ('c8700000-0000-4000-8000-000000000001', 'c8200000-0000-4000-8000-000000000001', 'c8600000-0000-4000-8000-000000000001', 'ended_active', 'Ended Active', 'active', 'weekly', current_date),
  ('c8700000-0000-4000-8000-000000000002', 'c8200000-0000-4000-8000-000000000001', 'c8600000-0000-4000-8000-000000000001', 'ended_draft', 'Ended Draft', 'draft', 'monthly', current_date),
  ('c8700000-0000-4000-8000-000000000003', 'c8200000-0000-4000-8000-000000000001', 'c8600000-0000-4000-8000-000000000001', 'ended_retired', 'Ended Retired', 'retired', 'one_time', current_date),
  ('c8700000-0000-4000-8000-000000000004', 'c8200000-0000-4000-8000-000000000002', 'c8600000-0000-4000-8000-000000000002', 'foreign_active', 'Foreign Active', 'active', 'weekly', current_date);

set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000001', true);
select results_eq(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('action_required'::text, 'detailed'::text, 'invalid'::text, false, false, false, false)$$,
  'draft, archived, ended, retired, and foreign rows cannot satisfy readiness'
);
select is((
  select count(*)
  from public.get_selected_organization_first_use_readiness(
    'c8200000-0000-4000-8000-000000000001'
  )
), 1::bigint, 'authorized reads return exactly one row');
select ok((
  select pg_catalog.to_jsonb(readiness)::text
    !~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  from public.get_selected_organization_first_use_readiness(
    'c8200000-0000-4000-8000-000000000001'
  ) as readiness
), 'runtime projection contains no UUID value');

reset role;
update public.organizations
set timezone = 'UTC', timezone_confirmed = false
where id = 'c8200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000001', true);
select is((select timezone_state
  from public.get_selected_organization_first_use_readiness(
    'c8200000-0000-4000-8000-000000000001'
  )), 'unconfirmed', 'valid but unconfirmed timezone remains action-required');

reset role;
update public.organizations set timezone_confirmed = true
where id = 'c8200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000001', true);
select results_eq(
  $$select setup_state, timezone_state, has_active_service, has_active_client, has_active_client_service, has_active_obligation from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('action_required'::text, 'confirmed'::text, false, false, false, false)$$,
  'timezone confirmation alone does not overstate readiness'
);

reset role;
insert into public.service_definitions(
  id, organization_id, code, name, status
) values (
  'c8500000-0000-4000-8000-000000000004',
  'c8200000-0000-4000-8000-000000000001',
  'local_active', 'Local Active', 'active'
);
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000001', true);
select results_eq(
  $$select has_active_service, has_active_client, has_active_client_service, has_active_obligation from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values (true, false, false, false)$$,
  'an active Service Definition advances only its factual stage'
);

reset role;
insert into public.clients(
  id, organization_id, name, normalized_name, status,
  primary_account_owner_membership_id
) values (
  'c8400000-0000-4000-8000-000000000003',
  'c8200000-0000-4000-8000-000000000001',
  'Local Active', 'local active', 'active',
  'c8300000-0000-4000-8000-000000000001'
);
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000001', true);
select results_eq(
  $$select has_active_service, has_active_client, has_active_client_service, has_active_obligation from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values (true, true, false, false)$$,
  'an active Client advances only its factual stage'
);

reset role;
insert into public.client_services(
  id, organization_id, client_id, service_definition_id, status,
  primary_owner_membership_id, started_on, ended_on
) values (
  'c8600000-0000-4000-8000-000000000003',
  'c8200000-0000-4000-8000-000000000001',
  'c8400000-0000-4000-8000-000000000003',
  'c8500000-0000-4000-8000-000000000004',
  'active', 'c8300000-0000-4000-8000-000000000001',
  current_date, null
);
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000001', true);
select results_eq(
  $$select has_active_service, has_active_client, has_active_client_service, has_active_obligation from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values (true, true, true, false)$$,
  'only a Client Service joined to an active Client and Service advances its stage'
);

reset role;
insert into public.service_obligations(
  id, organization_id, client_service_id, code, title, status,
  schedule_type, anchor_on
) values (
  'c8700000-0000-4000-8000-000000000005',
  'c8200000-0000-4000-8000-000000000001',
  'c8600000-0000-4000-8000-000000000003',
  'local_one_time', 'Local One Time', 'active', 'one_time', current_date
);
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000001', true);
select results_eq(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('operational'::text, 'detailed'::text, 'confirmed'::text, true, true, true, true)$$,
  'an active one-time obligation through the active chain completes readiness'
);

select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000002', true);
select results_eq(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('operational'::text, 'detailed'::text, 'confirmed'::text, true, true, true, true)$$,
  'Administrator receives the same populated factual projection as Owner'
);

select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000003', true);
select results_eq(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('operational'::text, 'coarse'::text, null::text, null::boolean, null::boolean, null::boolean, null::boolean)$$,
  'Sales Manager receives operational state with all cross-domain facts redacted'
);
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000004', true);
select results_eq(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('operational'::text, 'coarse'::text, null::text, null::boolean, null::boolean, null::boolean, null::boolean)$$,
  'Salesperson receives only coarse operational state'
);
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000005', true);
select results_eq(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('operational'::text, 'coarse'::text, null::text, null::boolean, null::boolean, null::boolean, null::boolean)$$,
  'Designer receives only coarse operational state'
);
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000006', true);
select results_eq(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('operational'::text, 'coarse'::text, null::text, null::boolean, null::boolean, null::boolean, null::boolean)$$,
  'Finance receives only coarse operational state'
);

reset role;
update public.organizations set timezone_confirmed = false
where id = 'c8200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000003', true);
select results_eq(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  $$values ('administrator_required'::text, 'coarse'::text, null::text, null::boolean, null::boolean, null::boolean, null::boolean)$$,
  'incomplete coarse projection reports only an administrator-required blocker'
);
reset role;
update public.organizations set timezone_confirmed = true
where id = 'c8200000-0000-4000-8000-000000000001';

-- Selected-Organization authority remains exact for multi-membership users.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000012', true);
select is((select setup_state
  from public.get_selected_organization_first_use_readiness(
    'c8200000-0000-4000-8000-000000000002'
  )), 'operational', 'multi-membership user can read the actively selected Organization');
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  '42501', 'NOT_AUTHORIZED',
  'multi-membership user cannot read a non-selected Organization'
);
reset role;
update public.profiles
set active_organization_id = 'c8200000-0000-4000-8000-000000000001'
where id = 'c8100000-0000-4000-8000-000000000012';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000012', true);
select is((select setup_state
  from public.get_selected_organization_first_use_readiness(
    'c8200000-0000-4000-8000-000000000001'
  )), 'operational', 'switching selection moves readiness authority to the new Organization');
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000002')$$,
  '42501', 'NOT_AUTHORIZED',
  'switching selection removes readiness authority from the prior Organization'
);

select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000008', true);
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  '42501', 'NOT_AUTHORIZED',
  'wrong selected Organization is denied without readiness disclosure'
);
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000009', true);
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  '42501', 'NOT_AUTHORIZED', 'inactive Profile is denied'
);
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000010', true);
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  '42501', 'NOT_AUTHORIZED', 'inactive Membership is denied'
);
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000011', true);
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000003')$$,
  '42501', 'NOT_AUTHORIZED', 'inactive Organization is denied'
);
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000007', true);
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  '42501', 'NOT_AUTHORIZED', 'external advertiser role is denied'
);
select set_config('request.jwt.claim.sub', 'c8100000-0000-4000-8000-000000000001', true);
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness(null)$$,
  '22023', 'TASK_INVALID_INPUT', 'null Organization input is rejected'
);
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('not-a-uuid')$$,
  '22P02', null, 'malformed Organization input is rejected before execution'
);

reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '', true);
select throws_ok(
  $$select * from public.get_selected_organization_first_use_readiness('c8200000-0000-4000-8000-000000000001')$$,
  '28000', 'AUTH_REQUIRED', 'authenticated caller without identity is denied'
);

reset role;
select * from finish();
rollback;

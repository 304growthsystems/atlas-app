begin;
create extension if not exists pgtap;
select no_plan();

select has_function(
  'public', 'get_client_360_summary', array['uuid', 'uuid'],
  'Client 360 summary read model exists'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_client_360_summary(uuid,uuid)'::regprocedure
  ),
  'TABLE(projection text, service_delivery_enabled boolean, has_primary_contact boolean, has_primary_location boolean, current_service_count integer, active_service_count integer, active_obligation_count integer, open_occurrence_count integer)',
  'Client 360 result shape is exact and identifier-free'
);
select ok((
  select procedure.prosecdef
    and procedure.provolatile = 'v'
    and procedure.proconfig = array['search_path=""']::text[]
  from pg_catalog.pg_proc as procedure
  where procedure.oid = 'public.get_client_360_summary(uuid,uuid)'::regprocedure
), 'Client 360 is volatile SECURITY DEFINER for locked authority resolution');
select function_privs_are(
  'public', 'get_client_360_summary', array['uuid', 'uuid'],
  'authenticated', array['EXECUTE'],
  'authenticated receives only the controlled Client 360 projection'
);
select function_privs_are(
  'public', 'get_client_360_summary', array['uuid', 'uuid'],
  'anon', array[]::text[], 'anonymous cannot execute Client 360'
);
select function_privs_are(
  'public', 'get_client_360_summary', array['uuid', 'uuid'],
  'service_role', array[]::text[], 'service role cannot execute Client 360'
);
select ok(
  pg_catalog.pg_get_function_result(
    'public.get_client_360_summary(uuid,uuid)'::regprocedure
  ) !~* '(uuid|_id|name|email|phone|address)',
  'Client 360 contract exposes no identity, locator, or resource detail field'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('e9100000-0000-4000-8000-000000000001', 'client360-owner@example.com', 'x', '{}', now(), now()),
  ('e9100000-0000-4000-8000-000000000002', 'client360-finance@example.com', 'x', '{}', now(), now()),
  ('e9100000-0000-4000-8000-000000000003', 'client360-sales@example.com', 'x', '{}', now(), now()),
  ('e9100000-0000-4000-8000-000000000004', 'client360-designer@example.com', 'x', '{}', now(), now()),
  ('e9100000-0000-4000-8000-000000000005', 'client360-external@example.com', 'x', '{}', now(), now()),
  ('e9100000-0000-4000-8000-000000000006', 'client360-other@example.com', 'x', '{}', now(), now());

insert into public.organizations(id, name, status) values
  ('e9200000-0000-4000-8000-000000000001', 'Client 360 Primary', 'active'),
  ('e9200000-0000-4000-8000-000000000002', 'Client 360 Foreign', 'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('e9300000-0000-4000-8000-000000000001', 'e9200000-0000-4000-8000-000000000001', 'e9100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('e9300000-0000-4000-8000-000000000002', 'e9200000-0000-4000-8000-000000000001', 'e9100000-0000-4000-8000-000000000002', 'finance', 'active'),
  ('e9300000-0000-4000-8000-000000000003', 'e9200000-0000-4000-8000-000000000001', 'e9100000-0000-4000-8000-000000000003', 'salesperson', 'active'),
  ('e9300000-0000-4000-8000-000000000004', 'e9200000-0000-4000-8000-000000000001', 'e9100000-0000-4000-8000-000000000004', 'designer', 'active'),
  ('e9300000-0000-4000-8000-000000000005', 'e9200000-0000-4000-8000-000000000001', 'e9100000-0000-4000-8000-000000000005', 'advertiser', 'active'),
  ('e9300000-0000-4000-8000-000000000006', 'e9200000-0000-4000-8000-000000000002', 'e9100000-0000-4000-8000-000000000006', 'owner', 'active');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values
  ('e9100000-0000-4000-8000-000000000001', 'Client 360 Owner', 'client360-owner@example.com', 'e9200000-0000-4000-8000-000000000001', 'active'),
  ('e9100000-0000-4000-8000-000000000002', 'Client 360 Finance', 'client360-finance@example.com', 'e9200000-0000-4000-8000-000000000001', 'active'),
  ('e9100000-0000-4000-8000-000000000003', 'Client 360 Sales', 'client360-sales@example.com', 'e9200000-0000-4000-8000-000000000001', 'active'),
  ('e9100000-0000-4000-8000-000000000004', 'Client 360 Designer', 'client360-designer@example.com', 'e9200000-0000-4000-8000-000000000001', 'active'),
  ('e9100000-0000-4000-8000-000000000005', 'Client 360 External', 'client360-external@example.com', 'e9200000-0000-4000-8000-000000000001', 'active'),
  ('e9100000-0000-4000-8000-000000000006', 'Client 360 Other', 'client360-other@example.com', 'e9200000-0000-4000-8000-000000000002', 'active')
on conflict(id) do update set
  active_organization_id = excluded.active_organization_id,
  status = excluded.status;

insert into public.clients(
  id, organization_id, name, normalized_name, status,
  primary_account_owner_membership_id
) values
  ('e9400000-0000-4000-8000-000000000001', 'e9200000-0000-4000-8000-000000000001', 'Client 360 Assigned', 'client 360 assigned', 'active', 'e9300000-0000-4000-8000-000000000003'),
  ('e9400000-0000-4000-8000-000000000002', 'e9200000-0000-4000-8000-000000000001', 'Client 360 Unassigned', 'client 360 unassigned', 'active', null),
  ('e9400000-0000-4000-8000-000000000003', 'e9200000-0000-4000-8000-000000000002', 'Client 360 Foreign', 'client 360 foreign', 'active', 'e9300000-0000-4000-8000-000000000006');

insert into public.advertiser_contacts(
  id, organization_id, advertiser_id, client_id, name, status
) values (
  'e9500000-0000-4000-8000-000000000001',
  'e9200000-0000-4000-8000-000000000001', null,
  'e9400000-0000-4000-8000-000000000001', 'Primary Contact', 'active'
);
insert into public.client_contact_purposes(
  organization_id, client_id, contact_id, purpose
) values (
  'e9200000-0000-4000-8000-000000000001',
  'e9400000-0000-4000-8000-000000000001',
  'e9500000-0000-4000-8000-000000000001', 'primary'
);

insert into public.advertiser_locations(
  id, organization_id, advertiser_id, client_id,
  address_line_1, city, state, postal_code, status
) values (
  'e9600000-0000-4000-8000-000000000001',
  'e9200000-0000-4000-8000-000000000001', null,
  'e9400000-0000-4000-8000-000000000001',
  '1 Atlas Way', 'Morgantown', 'WV', '26501', 'active'
);
insert into public.client_location_purposes(
  organization_id, client_id, location_id, purpose
) values (
  'e9200000-0000-4000-8000-000000000001',
  'e9400000-0000-4000-8000-000000000001',
  'e9600000-0000-4000-8000-000000000001', 'primary'
);

insert into public.service_definitions(
  id, organization_id, code, name, status
) values
  ('e9700000-0000-4000-8000-000000000001', 'e9200000-0000-4000-8000-000000000001', 'client360_active', 'Client 360 Active', 'active'),
  ('e9700000-0000-4000-8000-000000000002', 'e9200000-0000-4000-8000-000000000001', 'client360_paused', 'Client 360 Paused', 'active'),
  ('e9700000-0000-4000-8000-000000000003', 'e9200000-0000-4000-8000-000000000001', 'client360_draft', 'Client 360 Draft', 'active'),
  ('e9700000-0000-4000-8000-000000000004', 'e9200000-0000-4000-8000-000000000001', 'client360_ended', 'Client 360 Ended', 'retired'),
  ('e9700000-0000-4000-8000-000000000005', 'e9200000-0000-4000-8000-000000000002', 'client360_foreign', 'Client 360 Foreign', 'active');

insert into public.client_services(
  id, organization_id, client_id, service_definition_id, status,
  primary_owner_membership_id, started_on, ended_on
) values
  ('e9800000-0000-4000-8000-000000000001', 'e9200000-0000-4000-8000-000000000001', 'e9400000-0000-4000-8000-000000000001', 'e9700000-0000-4000-8000-000000000001', 'active', 'e9300000-0000-4000-8000-000000000001', current_date - 10, null),
  ('e9800000-0000-4000-8000-000000000002', 'e9200000-0000-4000-8000-000000000001', 'e9400000-0000-4000-8000-000000000001', 'e9700000-0000-4000-8000-000000000002', 'paused', 'e9300000-0000-4000-8000-000000000001', current_date - 10, null),
  ('e9800000-0000-4000-8000-000000000003', 'e9200000-0000-4000-8000-000000000001', 'e9400000-0000-4000-8000-000000000001', 'e9700000-0000-4000-8000-000000000003', 'draft', null, null, null),
  ('e9800000-0000-4000-8000-000000000004', 'e9200000-0000-4000-8000-000000000001', 'e9400000-0000-4000-8000-000000000001', 'e9700000-0000-4000-8000-000000000004', 'ended', 'e9300000-0000-4000-8000-000000000001', current_date - 20, current_date - 1),
  ('e9800000-0000-4000-8000-000000000005', 'e9200000-0000-4000-8000-000000000001', 'e9400000-0000-4000-8000-000000000002', 'e9700000-0000-4000-8000-000000000001', 'active', 'e9300000-0000-4000-8000-000000000001', current_date - 10, null),
  ('e9800000-0000-4000-8000-000000000006', 'e9200000-0000-4000-8000-000000000002', 'e9400000-0000-4000-8000-000000000003', 'e9700000-0000-4000-8000-000000000005', 'active', 'e9300000-0000-4000-8000-000000000006', current_date - 10, null);

insert into public.service_obligations(
  id, organization_id, client_service_id, code, title, status,
  schedule_type, anchor_on
) values
  ('e9900000-0000-4000-8000-000000000001', 'e9200000-0000-4000-8000-000000000001', 'e9800000-0000-4000-8000-000000000001', 'active_one', 'Active One', 'active', 'weekly', current_date - 20),
  ('e9900000-0000-4000-8000-000000000002', 'e9200000-0000-4000-8000-000000000001', 'e9800000-0000-4000-8000-000000000001', 'active_two', 'Active Two', 'active', 'monthly', current_date - 20),
  ('e9900000-0000-4000-8000-000000000003', 'e9200000-0000-4000-8000-000000000001', 'e9800000-0000-4000-8000-000000000001', 'retired_one', 'Retired One', 'retired', 'one_time', current_date - 20),
  ('e9900000-0000-4000-8000-000000000004', 'e9200000-0000-4000-8000-000000000001', 'e9800000-0000-4000-8000-000000000002', 'paused_one', 'Paused One', 'active', 'weekly', current_date - 20),
  ('e9900000-0000-4000-8000-000000000005', 'e9200000-0000-4000-8000-000000000002', 'e9800000-0000-4000-8000-000000000006', 'foreign_one', 'Foreign One', 'active', 'weekly', current_date - 20);

insert into public.service_obligation_occurrences(
  id, organization_id, service_obligation_id, client_service_id,
  scheduled_on, status, obligation_code_snapshot,
  obligation_title_snapshot, schedule_type_snapshot, anchor_on_snapshot,
  satisfied_at
) values
  ('ea000000-0000-4000-8000-000000000001', 'e9200000-0000-4000-8000-000000000001', 'e9900000-0000-4000-8000-000000000001', 'e9800000-0000-4000-8000-000000000001', current_date - 7, 'open', 'active_one', 'Active One', 'weekly', current_date - 20, null),
  ('ea000000-0000-4000-8000-000000000002', 'e9200000-0000-4000-8000-000000000001', 'e9900000-0000-4000-8000-000000000002', 'e9800000-0000-4000-8000-000000000001', current_date - 6, 'open', 'active_two', 'Active Two', 'monthly', current_date - 20, null),
  ('ea000000-0000-4000-8000-000000000003', 'e9200000-0000-4000-8000-000000000001', 'e9900000-0000-4000-8000-000000000001', 'e9800000-0000-4000-8000-000000000001', current_date - 14, 'satisfied', 'active_one', 'Active One', 'weekly', current_date - 20, now()),
  ('ea000000-0000-4000-8000-000000000004', 'e9200000-0000-4000-8000-000000000001', 'e9900000-0000-4000-8000-000000000004', 'e9800000-0000-4000-8000-000000000002', current_date - 5, 'open', 'paused_one', 'Paused One', 'weekly', current_date - 20, null),
  ('ea000000-0000-4000-8000-000000000005', 'e9200000-0000-4000-8000-000000000002', 'e9900000-0000-4000-8000-000000000005', 'e9800000-0000-4000-8000-000000000006', current_date - 5, 'open', 'foreign_one', 'Foreign One', 'weekly', current_date - 20, null);

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e9100000-0000-4000-8000-000000000001', true);
select results_eq(
  $$select * from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000001'
  )$$,
  $$values ('operational'::text, true, true, true, 3, 1, 2, 2)$$,
  'Owner receives current relationship and active delivery facts only'
);
select ok((
  select pg_catalog.to_jsonb(summary)::text
    !~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000001'
  ) as summary
), 'runtime Client 360 projection contains no UUID value');
select is((
  select count(*) from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000009999'
  )
), 0::bigint, 'missing Client is safely empty');
select throws_ok(
  $$select * from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001', null
  )$$,
  '22023', 'CLIENT_INVALID_INPUT', 'null Client input is rejected'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e9100000-0000-4000-8000-000000000002', true);
select results_eq(
  $$select * from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000001'
  )$$,
  $$values ('commercial'::text, true, null::boolean, null::boolean, 3, 1, null::integer, null::integer)$$,
  'Finance receives Service counts but no relationship or delivery-detail oracle'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e9100000-0000-4000-8000-000000000003', true);
select results_eq(
  $$select * from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000001'
  )$$,
  $$values ('operational'::text, true, true, true, 3, 1, 2, 2)$$,
  'assigned Salesperson receives the accepted operational projection'
);
select is((
  select count(*) from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000002'
  )
), 0::bigint, 'Salesperson receives no unassigned Client summary oracle');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e9100000-0000-4000-8000-000000000004', true);
select is((
  select count(*) from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000001'
  )
), 0::bigint, 'Designer receives no Client 360 projection');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e9100000-0000-4000-8000-000000000005', true);
select throws_ok(
  $$select * from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000001'
  )$$,
  '42501', 'NOT_AUTHORIZED', 'external role is denied'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e9100000-0000-4000-8000-000000000001', true);
select throws_ok(
  $$select * from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000002',
    'e9400000-0000-4000-8000-000000000003'
  )$$,
  '42501', 'NOT_AUTHORIZED', 'cross-tenant request is denied before disclosure'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e9100000-0000-4000-8000-000000000001', true);
select lives_ok(
  $$select * from public.satisfy_service_obligation_occurrence(
    'e9200000-0000-4000-8000-000000000001',
    'ea000000-0000-4000-8000-000000000001',
    'eb000000-0000-4000-8000-000000000001',
    'Completed for Client 360 derivation proof.'
  )$$,
  'authoritative occurrence resolution updates the derived summary source'
);
select lives_ok(
  $$select * from public.archive_client_contact(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000001',
    'e9500000-0000-4000-8000-000000000001',
    'eb000000-0000-4000-8000-000000000002'
  )$$,
  'authoritative Contact archival updates relationship readiness source'
);
select results_eq(
  $$select has_primary_contact, open_occurrence_count
    from public.get_client_360_summary(
      'e9200000-0000-4000-8000-000000000001',
      'e9400000-0000-4000-8000-000000000001'
    )$$,
  $$values (false, 1)$$,
  'summary derives current state and stores no duplicate snapshot'
);
reset role;

update public.organization_client_operations_entitlements
set enabled = false
where organization_id = 'e9200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e9100000-0000-4000-8000-000000000001', true);
select results_eq(
  $$select * from public.get_client_360_summary(
    'e9200000-0000-4000-8000-000000000001',
    'e9400000-0000-4000-8000-000000000001'
  )$$,
  $$values (
    'operational'::text, false, false, true,
    null::integer, null::integer, null::integer, null::integer
  )$$,
  'Client 360 keeps Core facts and withholds unavailable Service Delivery facts'
);
reset role;

select * from finish();
rollback;

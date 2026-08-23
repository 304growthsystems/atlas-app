begin;
create extension if not exists pgtap;
select no_plan();

-- Exact browser contracts and least privilege.
select has_function(
  'public', 'get_managed_client_portfolio', array['integer'],
  'provider portfolio snapshot RPC exists'
);
select has_function(
  'public', 'enter_managed_client_portfolio_item', array['text'],
  'item-bound managed entry RPC exists'
);
select has_function(
  'public', 'get_managed_client_portfolio_focus', array['text'],
  'managed item focus RPC exists'
);
select has_function(
  'public', 'resolve_managed_client_portfolio_occurrence',
  array['text', 'uuid', 'text', 'text'],
  'opaque occurrence resolution RPC exists'
);

select is(
  pg_catalog.pg_get_function_result(
    'public.get_managed_client_portfolio(integer)'::regprocedure
  ),
  'TABLE(item_key text, queue_code text, urgency_code text, responsibility_code text, managed_client_name text, client_name text, service_name text, work_title text, reason text, assigned_operator_name text, scheduled_on date, evaluated_relationship_count integer, evaluated_service_queue_count integer, is_truncated boolean, evaluation_complete boolean)',
  'portfolio snapshot has the exact safe row shape'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_managed_client_portfolio_focus(text)'::regprocedure
  ),
  'TABLE(item_key text, queue_code text, urgency_code text, responsibility_code text, managed_client_name text, client_name text, service_name text, work_title text, reason text, assigned_operator_name text, scheduled_on date, can_resolve boolean, is_current boolean)',
  'portfolio focus has the exact safe row shape'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.enter_managed_client_portfolio_item(text)'::regprocedure
  ),
  'TABLE(item_key text, destination_kind text)',
  'portfolio entry has the exact identifier-free result shape'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.resolve_managed_client_portfolio_occurrence(text,uuid,text,text)'::regprocedure
  ),
  'TABLE(status text, scheduled_on date, replayed boolean)',
  'portfolio resolution has the exact identifier-free result shape'
);

select function_privs_are(
  'public', function_name, argument_types,
  'authenticated', array['EXECUTE'],
  function_name || ' is authenticated-only'
)
from (values
  ('get_managed_client_portfolio', array['integer']::text[]),
  ('enter_managed_client_portfolio_item', array['text']::text[]),
  ('get_managed_client_portfolio_focus', array['text']::text[]),
  ('resolve_managed_client_portfolio_occurrence',
    array['text', 'uuid', 'text', 'text']::text[])
) as functions(function_name, argument_types);
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.resolve_managed_client_portfolio_provider_context()',
  'EXECUTE'
), 'provider portfolio authority resolver remains private');
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.managed_client_portfolio_local_date(text,boolean,timestamptz)',
  'EXECUTE'
), 'portfolio local-date helper remains private');

-- Two providers, assigned and unassigned operators, and seven Client tenants.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('f6100000-0000-4000-8000-000000000001', 'portfolio-operator@example.com', 'x', '{}', now(), now()),
  ('f6100000-0000-4000-8000-000000000002', 'portfolio-other@example.com', 'x', '{}', now(), now()),
  ('f6100000-0000-4000-8000-000000000003', 'portfolio-client-owner@example.com', 'x', '{}', now(), now()),
  ('f6100000-0000-4000-8000-000000000004', 'portfolio-empty@example.com', 'x', '{}', now(), now());

insert into public.organizations(
  id, name, timezone, timezone_confirmed, status
) values
  ('f6200000-0000-4000-8000-000000000001', '304 Provider Alpha', 'UTC', true, 'active'),
  ('f6200000-0000-4000-8000-000000000002', 'Provider Beta', 'UTC', true, 'active'),
  ('f6200000-0000-4000-8000-000000000011', 'Managed North', 'UTC', true, 'active'),
  ('f6200000-0000-4000-8000-000000000012', 'Managed South', 'UTC', true, 'active'),
  ('f6200000-0000-4000-8000-000000000013', 'Managed Timezone Pending', 'UTC', false, 'active'),
  ('f6200000-0000-4000-8000-000000000014', 'Managed Scope Excluded', 'UTC', true, 'active'),
  ('f6200000-0000-4000-8000-000000000015', 'Managed Other Operator', 'UTC', true, 'active'),
  ('f6200000-0000-4000-8000-000000000016', 'Managed Other Provider', 'UTC', true, 'active'),
  ('f6200000-0000-4000-8000-000000000017', 'Managed Empty', 'UTC', true, 'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('f6300000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000001', 'f6100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('f6300000-0000-4000-8000-000000000002', 'f6200000-0000-4000-8000-000000000002', 'f6100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('f6300000-0000-4000-8000-000000000003', 'f6200000-0000-4000-8000-000000000001', 'f6100000-0000-4000-8000-000000000002', 'administrator', 'active'),
  ('f6300000-0000-4000-8000-000000000004', 'f6200000-0000-4000-8000-000000000001', 'f6100000-0000-4000-8000-000000000004', 'administrator', 'active'),
  ('f6300000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000011', 'f6100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('f6300000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000012', 'f6100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('f6300000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000013', 'f6100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('f6300000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000014', 'f6100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('f6300000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000015', 'f6100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('f6300000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000016', 'f6100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('f6300000-0000-4000-8000-000000000017', 'f6200000-0000-4000-8000-000000000017', 'f6100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('f6310000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000011', 'f6100000-0000-4000-8000-000000000001', 'administrator', 'archived'),
  ('f6310000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000012', 'f6100000-0000-4000-8000-000000000001', 'administrator', 'archived'),
  ('f6310000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000013', 'f6100000-0000-4000-8000-000000000001', 'administrator', 'archived'),
  ('f6310000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000014', 'f6100000-0000-4000-8000-000000000001', 'administrator', 'archived'),
  ('f6310000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000015', 'f6100000-0000-4000-8000-000000000002', 'administrator', 'archived'),
  ('f6310000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000016', 'f6100000-0000-4000-8000-000000000001', 'administrator', 'archived'),
  ('f6310000-0000-4000-8000-000000000017', 'f6200000-0000-4000-8000-000000000017', 'f6100000-0000-4000-8000-000000000002', 'administrator', 'archived'),
  ('f6310000-0000-4000-8000-000000000018', 'f6200000-0000-4000-8000-000000000017', 'f6100000-0000-4000-8000-000000000004', 'administrator', 'archived');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values
  ('f6100000-0000-4000-8000-000000000001', 'Primary 304 Operator', 'portfolio-operator@example.com', 'f6200000-0000-4000-8000-000000000001', 'active'),
  ('f6100000-0000-4000-8000-000000000002', 'Other 304 Operator', 'portfolio-other@example.com', 'f6200000-0000-4000-8000-000000000001', 'active'),
  ('f6100000-0000-4000-8000-000000000003', 'Managed Client Owner', 'portfolio-client-owner@example.com', 'f6200000-0000-4000-8000-000000000011', 'active'),
  ('f6100000-0000-4000-8000-000000000004', 'Empty Portfolio Operator', 'portfolio-empty@example.com', 'f6200000-0000-4000-8000-000000000001', 'active');

insert into public.managed_service_relationships(
  id, provider_organization_id, client_organization_id, scopes
) values
  ('f6400000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000011', array['service_delivery']::public.managed_service_scope[]),
  ('f6400000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000012', array['service_delivery']::public.managed_service_scope[]),
  ('f6400000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000013', array['service_delivery']::public.managed_service_scope[]),
  ('f6400000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000014', array['client_core']::public.managed_service_scope[]),
  ('f6400000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000015', array['service_delivery']::public.managed_service_scope[]),
  ('f6400000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000002', 'f6200000-0000-4000-8000-000000000016', array['service_delivery']::public.managed_service_scope[]),
  ('f6400000-0000-4000-8000-000000000017', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000017', array['service_delivery']::public.managed_service_scope[]);

insert into public.managed_service_operator_assignments(
  id, relationship_id, provider_organization_id, client_organization_id,
  operator_user_id, provider_membership_id, execution_membership_id,
  effective_role, scopes
) values
  ('f6500000-0000-4000-8000-000000000011', 'f6400000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000011', 'f6100000-0000-4000-8000-000000000001', 'f6300000-0000-4000-8000-000000000001', 'f6310000-0000-4000-8000-000000000011', 'administrator', array['service_delivery']::public.managed_service_scope[]),
  ('f6500000-0000-4000-8000-000000000012', 'f6400000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000012', 'f6100000-0000-4000-8000-000000000001', 'f6300000-0000-4000-8000-000000000001', 'f6310000-0000-4000-8000-000000000012', 'administrator', array['service_delivery']::public.managed_service_scope[]),
  ('f6500000-0000-4000-8000-000000000013', 'f6400000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000013', 'f6100000-0000-4000-8000-000000000001', 'f6300000-0000-4000-8000-000000000001', 'f6310000-0000-4000-8000-000000000013', 'administrator', array['service_delivery']::public.managed_service_scope[]),
  ('f6500000-0000-4000-8000-000000000014', 'f6400000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000014', 'f6100000-0000-4000-8000-000000000001', 'f6300000-0000-4000-8000-000000000001', 'f6310000-0000-4000-8000-000000000014', 'administrator', array['client_core']::public.managed_service_scope[]),
  ('f6500000-0000-4000-8000-000000000015', 'f6400000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000015', 'f6100000-0000-4000-8000-000000000002', 'f6300000-0000-4000-8000-000000000003', 'f6310000-0000-4000-8000-000000000015', 'administrator', array['service_delivery']::public.managed_service_scope[]),
  ('f6500000-0000-4000-8000-000000000016', 'f6400000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000002', 'f6200000-0000-4000-8000-000000000016', 'f6100000-0000-4000-8000-000000000001', 'f6300000-0000-4000-8000-000000000002', 'f6310000-0000-4000-8000-000000000016', 'administrator', array['service_delivery']::public.managed_service_scope[]),
  ('f6500000-0000-4000-8000-000000000017', 'f6400000-0000-4000-8000-000000000017', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000017', 'f6100000-0000-4000-8000-000000000002', 'f6300000-0000-4000-8000-000000000003', 'f6310000-0000-4000-8000-000000000017', 'administrator', array['service_delivery']::public.managed_service_scope[]),
  ('f6500000-0000-4000-8000-000000000018', 'f6400000-0000-4000-8000-000000000017', 'f6200000-0000-4000-8000-000000000001', 'f6200000-0000-4000-8000-000000000017', 'f6100000-0000-4000-8000-000000000004', 'f6300000-0000-4000-8000-000000000004', 'f6310000-0000-4000-8000-000000000018', 'administrator', array['service_delivery']::public.managed_service_scope[]);

-- Service evidence exists in visible, invalid-timezone, scope-excluded,
-- unassigned, and wrong-provider tenants.
insert into public.clients(
  id, organization_id, name, normalized_name, status
) values
  ('f6600000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000011', 'North Business', 'north business', 'active'),
  ('f6600000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000012', 'South Business', 'south business', 'active'),
  ('f6600000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000013', 'Pending Business', 'pending business', 'active'),
  ('f6600000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000014', 'Scope Secret Business', 'scope secret business', 'active'),
  ('f6600000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000015', 'Assignment Secret Business', 'assignment secret business', 'active'),
  ('f6600000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000016', 'Provider Secret Business', 'provider secret business', 'active');

insert into public.service_definitions(
  id, organization_id, code, name, status
) values
  ('f6700000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000011', 'north_service', 'North Service', 'active'),
  ('f6700000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000012', 'south_service', 'South Service', 'active'),
  ('f6700000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000013', 'pending_service', 'Pending Service', 'active'),
  ('f6700000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000014', 'scope_secret', 'Scope Secret Service', 'active'),
  ('f6700000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000015', 'assignment_secret', 'Assignment Secret Service', 'active'),
  ('f6700000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000016', 'provider_secret', 'Provider Secret Service', 'active');

insert into public.client_services(
  id, organization_id, client_id, service_definition_id, status,
  primary_owner_membership_id, started_on
) values
  ('f6800000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000011', 'f6600000-0000-4000-8000-000000000011', 'f6700000-0000-4000-8000-000000000011', 'active', 'f6300000-0000-4000-8000-000000000011', current_date - 30),
  ('f6800000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000012', 'f6600000-0000-4000-8000-000000000012', 'f6700000-0000-4000-8000-000000000012', 'active', 'f6300000-0000-4000-8000-000000000012', current_date - 30),
  ('f6800000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000013', 'f6600000-0000-4000-8000-000000000013', 'f6700000-0000-4000-8000-000000000013', 'active', 'f6300000-0000-4000-8000-000000000013', current_date - 30),
  ('f6800000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000014', 'f6600000-0000-4000-8000-000000000014', 'f6700000-0000-4000-8000-000000000014', 'active', 'f6300000-0000-4000-8000-000000000014', current_date - 30),
  ('f6800000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000015', 'f6600000-0000-4000-8000-000000000015', 'f6700000-0000-4000-8000-000000000015', 'active', 'f6300000-0000-4000-8000-000000000015', current_date - 30),
  ('f6800000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000016', 'f6600000-0000-4000-8000-000000000016', 'f6700000-0000-4000-8000-000000000016', 'active', 'f6300000-0000-4000-8000-000000000016', current_date - 30);

insert into public.service_obligations(
  id, organization_id, client_service_id, code, title,
  status, schedule_type, anchor_on
) values
  ('f6900000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000011', 'f6800000-0000-4000-8000-000000000011', 'north_due', 'North Due Work', 'active', 'weekly', current_date - 28),
  ('f6900000-0000-4000-8000-000000000021', 'f6200000-0000-4000-8000-000000000011', 'f6800000-0000-4000-8000-000000000011', 'north_upcoming', 'North Upcoming Work', 'active', 'one_time', current_date + 3),
  ('f6900000-0000-4000-8000-000000000031', 'f6200000-0000-4000-8000-000000000011', 'f6800000-0000-4000-8000-000000000011', 'north_recent', 'North Completed Work', 'active', 'one_time', current_date - 10),
  ('f6900000-0000-4000-8000-000000000041', 'f6200000-0000-4000-8000-000000000011', 'f6800000-0000-4000-8000-000000000011', 'north_stale', 'North Stale Upcoming Work', 'active', 'one_time', current_date + 4),
  ('f6900000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000012', 'f6800000-0000-4000-8000-000000000012', 'south_due', 'South Due Work', 'active', 'weekly', current_date - 28),
  ('f6900000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000013', 'f6800000-0000-4000-8000-000000000013', 'pending_due', 'Pending Due Work', 'active', 'weekly', current_date - 28),
  ('f6900000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000014', 'f6800000-0000-4000-8000-000000000014', 'scope_due', 'Scope Secret Work', 'active', 'weekly', current_date - 28),
  ('f6900000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000015', 'f6800000-0000-4000-8000-000000000015', 'assignment_due', 'Assignment Secret Work', 'active', 'weekly', current_date - 28),
  ('f6900000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000016', 'f6800000-0000-4000-8000-000000000016', 'provider_due', 'Provider Secret Work', 'active', 'weekly', current_date - 28);

insert into public.service_obligation_occurrences(
  id, organization_id, service_obligation_id, client_service_id,
  scheduled_on, status, obligation_code_snapshot,
  obligation_title_snapshot, schedule_type_snapshot, anchor_on_snapshot,
  satisfied_at
) values
  ('f6a00000-0000-4000-8000-000000000011', 'f6200000-0000-4000-8000-000000000011', 'f6900000-0000-4000-8000-000000000011', 'f6800000-0000-4000-8000-000000000011', current_date - 1, 'open', 'north_due', 'North Due Work', 'weekly', current_date - 28, null),
  ('f6a00000-0000-4000-8000-000000000031', 'f6200000-0000-4000-8000-000000000011', 'f6900000-0000-4000-8000-000000000031', 'f6800000-0000-4000-8000-000000000011', current_date - 10, 'satisfied', 'north_recent', 'North Completed Work', 'one_time', current_date - 10, statement_timestamp()),
  ('f6a00000-0000-4000-8000-000000000012', 'f6200000-0000-4000-8000-000000000012', 'f6900000-0000-4000-8000-000000000012', 'f6800000-0000-4000-8000-000000000012', current_date, 'open', 'south_due', 'South Due Work', 'weekly', current_date - 28, null),
  ('f6a00000-0000-4000-8000-000000000013', 'f6200000-0000-4000-8000-000000000013', 'f6900000-0000-4000-8000-000000000013', 'f6800000-0000-4000-8000-000000000013', current_date - 1, 'open', 'pending_due', 'Pending Due Work', 'weekly', current_date - 28, null),
  ('f6a00000-0000-4000-8000-000000000014', 'f6200000-0000-4000-8000-000000000014', 'f6900000-0000-4000-8000-000000000014', 'f6800000-0000-4000-8000-000000000014', current_date - 1, 'open', 'scope_due', 'Scope Secret Work', 'weekly', current_date - 28, null),
  ('f6a00000-0000-4000-8000-000000000015', 'f6200000-0000-4000-8000-000000000015', 'f6900000-0000-4000-8000-000000000015', 'f6800000-0000-4000-8000-000000000015', current_date - 1, 'open', 'assignment_due', 'Assignment Secret Work', 'weekly', current_date - 28, null),
  ('f6a00000-0000-4000-8000-000000000016', 'f6200000-0000-4000-8000-000000000016', 'f6900000-0000-4000-8000-000000000016', 'f6800000-0000-4000-8000-000000000016', current_date - 1, 'open', 'provider_due', 'Provider Secret Work', 'weekly', current_date - 28, null);

create temporary table portfolio_test_keys(key_name text primary key, item_key text);
insert into portfolio_test_keys values
  ('north_due', public.managed_service_opaque_key(
    'portfolio-occurrence', 'f6100000-0000-4000-8000-000000000001',
    'f6a00000-0000-4000-8000-000000000011',
    'f6500000-0000-4000-8000-000000000011'
  )),
  ('south_due', public.managed_service_opaque_key(
    'portfolio-occurrence', 'f6100000-0000-4000-8000-000000000001',
    'f6a00000-0000-4000-8000-000000000012',
    'f6500000-0000-4000-8000-000000000012'
  )),
  ('north_stale', public.managed_service_opaque_key(
    'portfolio-obligation', 'f6100000-0000-4000-8000-000000000001',
    'f6900000-0000-4000-8000-000000000041',
    'f6500000-0000-4000-8000-000000000011'
  ));
grant select on portfolio_test_keys to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'f6100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

select is(
  (select count(*) from public.get_managed_client_portfolio(100)
    where item_key is not null),
  5::bigint,
  'one snapshot aggregates all current Service evidence across assigned Clients'
);
select results_eq(
  $$select distinct managed_client_name
    from public.get_managed_client_portfolio(100)
    where item_key is not null order by managed_client_name$$,
  $$values ('Managed North'::text), ('Managed South'::text)$$,
  'cross-client aggregation includes both authorized managed Clients'
);
select is(
  (select count(*) from public.get_managed_client_portfolio(100)
    where managed_client_name = 'Managed Other Provider'),
  0::bigint,
  'selected provider context excludes the same operator other provider assignment'
);
select is(
  (select count(*) from public.get_managed_client_portfolio(100)
    where managed_client_name = 'Managed Scope Excluded'),
  0::bigint,
  'relationship and assignment scope filtering excludes unsupported Clients'
);
select is(
  (select count(*) from public.get_managed_client_portfolio(100)
    where managed_client_name = 'Managed Other Operator'),
  0::bigint,
  'individual assignment filtering excludes another operator Client'
);
select ok((
  select bool_and(item_key ~ '^msp1_[0-9a-f]{64}$')
  from public.get_managed_client_portfolio(100)
  where item_key is not null
), 'every browser item reference is an msp1 opaque key');
select ok((
  select row_to_json(portfolio_row)::text !~
    '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  from public.get_managed_client_portfolio(100) as portfolio_row
  limit 1
), 'portfolio rows expose no raw UUID');
select results_eq(
  $$select distinct queue_code
    from public.get_managed_client_portfolio(100)
    where item_key is not null order by queue_code$$,
  $$values ('human_action_required'::text),
    ('recently_completed'::text), ('upcoming'::text)$$,
  'V1 emits no inferred waiting-on-client or waiting-on-external queue'
);
select results_eq(
  $$select distinct evaluated_relationship_count,
      evaluated_service_queue_count, is_truncated, evaluation_complete
    from public.get_managed_client_portfolio(100)$$,
  $$values (3, 6, false, false)$$,
  'unconfirmed timezone is counted but makes queue evaluation incomplete'
);
select is(
  (select count(*) from public.get_managed_client_portfolio(3)),
  3::bigint,
  'portfolio result respects the requested bound'
);
select results_eq(
  $$select distinct is_truncated, evaluation_complete
    from public.get_managed_client_portfolio(3)$$,
  $$values (true, false)$$,
  'truncation is explicit and forbids a complete evaluation claim'
);
reset role;

update public.organizations set timezone_confirmed = true
where id = 'f6200000-0000-4000-8000-000000000013';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'f6100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select results_eq(
  $$select distinct evaluated_relationship_count,
      evaluated_service_queue_count, is_truncated, evaluation_complete
    from public.get_managed_client_portfolio(100)$$,
  $$values (3, 9, false, true)$$,
  'all three Service queues per relationship produce a complete snapshot'
);
reset role;

-- An assigned operator with no evidence gets one complete metadata sentinel.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'f6100000-0000-4000-8000-000000000004', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select results_eq(
  $$select item_key, evaluated_relationship_count,
      evaluated_service_queue_count, is_truncated, evaluation_complete
    from public.get_managed_client_portfolio(100)$$,
  $$values (null::text, 1, 3, false, true)$$,
  'no candidates returns one complete sentinel with explicit evaluation metadata'
);
reset role;

-- Forged and stale item entry leaves provider context unchanged.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'f6100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$select * from public.enter_managed_client_portfolio_item(
    'msp1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
  )$$,
  '42501', 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE',
  'forged opaque entry fails closed'
);
select results_eq(
  $$select active_organization_id, active_managed_service_assignment_id
    from public.profiles
    where id = 'f6100000-0000-4000-8000-000000000001'$$,
  $$values (
    'f6200000-0000-4000-8000-000000000001'::uuid, null::uuid
  )$$,
  'failed forged entry does not change Profile context'
);
reset role;

update public.service_obligations set status = 'retired'
where id = 'f6900000-0000-4000-8000-000000000041';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'f6100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$select * from public.enter_managed_client_portfolio_item(
    (select item_key from portfolio_test_keys where key_name = 'north_stale')
  )$$,
  '42501', 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE',
  'stale current-condition key cannot enter a managed Client'
);
select is(
  (select active_managed_service_assignment_id from public.profiles
    where id = 'f6100000-0000-4000-8000-000000000001'),
  null::uuid,
  'failed stale entry leaves managed context unset'
);
select results_eq(
  $$select item_key, destination_kind
    from public.enter_managed_client_portfolio_item(
      (select item_key from portfolio_test_keys where key_name = 'north_due')
    )$$,
  $$select item_key, 'managed_service_work'::text
    from portfolio_test_keys where key_name = 'north_due'$$,
  'current item entry returns only its opaque key and safe destination kind'
);
select results_eq(
  $$select active_organization_id,
      active_managed_service_assignment_id is not null
    from public.profiles
    where id = 'f6100000-0000-4000-8000-000000000001'$$,
  $$values ('f6200000-0000-4000-8000-000000000011'::uuid, true)$$,
  'successful entry selects exactly the item managed Client and assignment'
);
select results_eq(
  $$select queue_code, urgency_code, can_resolve, is_current
    from public.get_managed_client_portfolio_focus(
      (select item_key from portfolio_test_keys where key_name = 'north_due')
    )$$,
  $$values ('human_action_required'::text, 'overdue'::text, true, true)$$,
  'focus revalidates the current due item in active managed context'
);
select ok((
  select row_to_json(focus_row)::text !~
    '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  from public.get_managed_client_portfolio_focus(
    (select item_key from portfolio_test_keys where key_name = 'north_due')
  ) as focus_row
), 'focused work projection exposes no raw UUID');

select results_eq(
  $$select status, scheduled_on, replayed
    from public.resolve_managed_client_portfolio_occurrence(
      (select item_key from portfolio_test_keys where key_name = 'north_due'),
      'f6b00000-0000-4000-8000-000000000001',
      'Completed through the provider portfolio.', 'satisfy'
    )$$,
  $$values ('satisfied'::text, current_date - 1, false)$$,
  'opaque satisfy delegates to authoritative occurrence resolution'
);
select results_eq(
  $$select status, scheduled_on, replayed
    from public.resolve_managed_client_portfolio_occurrence(
      (select item_key from portfolio_test_keys where key_name = 'north_due'),
      'f6b00000-0000-4000-8000-000000000001',
      'Completed through the provider portfolio.', 'satisfy'
    )$$,
  $$values ('satisfied'::text, current_date - 1, true)$$,
  'opaque satisfy preserves exact replay'
);
select throws_ok(
  $$select * from public.resolve_managed_client_portfolio_occurrence(
    (select item_key from portfolio_test_keys where key_name = 'north_due'),
    'f6b00000-0000-4000-8000-000000000001',
    'Changed replay summary.', 'satisfy'
  )$$,
  '55000', 'SERVICE_OCCURRENCE_OPERATION_CONFLICT',
  'opaque resolution preserves changed-replay conflict'
);
select results_eq(
  $$select queue_code, urgency_code, can_resolve, is_current
    from public.get_managed_client_portfolio_focus(
      (select item_key from portfolio_test_keys where key_name = 'north_due')
    )$$,
  $$values ('recently_completed'::text, 'recent'::text, false, true)$$,
  'satisfied work remains available only as recent completion evidence'
);
select lives_ok(
  $$select public.return_to_managed_service_provider()$$,
  'operator returns to selected provider without reauthentication'
);
select results_eq(
  $$select destination_kind
    from public.enter_managed_client_portfolio_item(
      (select item_key from portfolio_test_keys where key_name = 'south_due')
    )$$,
  $$values ('managed_service_work'::text)$$,
  'operator can enter a second assigned Client from the same provider'
);
select results_eq(
  $$select status, scheduled_on, replayed
    from public.resolve_managed_client_portfolio_occurrence(
      (select item_key from portfolio_test_keys where key_name = 'south_due'),
      'f6b00000-0000-4000-8000-000000000002',
      'Waived with documented business reason.', 'waive'
    )$$,
  $$values ('waived'::text, current_date, false)$$,
  'opaque waive delegates to authoritative occurrence resolution'
);
select results_eq(
  $$select status, scheduled_on, replayed
    from public.resolve_managed_client_portfolio_occurrence(
      (select item_key from portfolio_test_keys where key_name = 'south_due'),
      'f6b00000-0000-4000-8000-000000000002',
      'Waived with documented business reason.', 'waive'
    )$$,
  $$values ('waived'::text, current_date, true)$$,
  'opaque waive preserves exact replay'
);
select throws_ok(
  $$select * from public.resolve_managed_client_portfolio_occurrence(
    (select item_key from portfolio_test_keys where key_name = 'south_due'),
    'f6b00000-0000-4000-8000-000000000003',
    'Second terminal transition.', 'waive'
  )$$,
  '55000', 'SERVICE_OCCURRENCE_INVALID_STATE',
  'new operation cannot resolve terminal work again'
);
reset role;

-- Revocation invalidates focus and replay immediately, even with a stale marker.
update public.managed_service_operator_assignments
set status = 'revoked', version = version + 1,
    revoked_at = pg_catalog.statement_timestamp()
where id = 'f6500000-0000-4000-8000-000000000012';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'f6100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$select * from public.get_managed_client_portfolio_focus(
    (select item_key from portfolio_test_keys where key_name = 'south_due')
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'assignment revocation immediately invalidates focused managed context'
);
select throws_ok(
  $$select * from public.resolve_managed_client_portfolio_occurrence(
    (select item_key from portfolio_test_keys where key_name = 'south_due'),
    'f6b00000-0000-4000-8000-000000000002',
    'Waived with documented business reason.', 'waive'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'revocation denies even an otherwise exact occurrence replay'
);
reset role;

select * from finish();
rollback;

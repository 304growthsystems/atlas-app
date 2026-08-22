begin;
create extension if not exists pgtap;
select plan(123);

-- Exact private schema, public contracts, and least privilege.
select has_type('public', 'managed_service_scope',
  'Managed Service scope enum exists');
select enum_has_labels(
  'public', 'managed_service_scope',
  array[
    'client_core', 'sales', 'service_delivery',
    'client_requests', 'reporting', 'financial_read'
  ],
  'scope families are exact and omit financial write and Direct Mail'
);
select has_table('public', 'managed_service_relationships',
  'private provider-to-client relationships exist');
select has_table('public', 'managed_service_operator_assignments',
  'private individual operator assignments exist');
select has_table('public', 'managed_service_events',
  'immutable Managed Service evidence exists');
select has_table('public', 'managed_service_control_operations',
  'immutable Managed Service replay evidence exists');
select has_column('public', 'profiles',
  'active_managed_service_assignment_id',
  'Profile carries private active managed assignment lineage');

select table_privs_are(
  'public', private_table, application_role, array[]::text[],
  application_role || ' has no privileges on ' || private_table
)
from (values
  ('managed_service_relationships'),
  ('managed_service_operator_assignments'),
  ('managed_service_events'),
  ('managed_service_control_operations')
) as private_tables(private_table)
cross join (values ('anon'), ('authenticated'), ('service_role'))
  as application_roles(application_role);
select policies_are('public', 'managed_service_relationships', array[]::text[],
  'relationship table has no RLS policy');
select policies_are('public', 'managed_service_operator_assignments', array[]::text[],
  'assignment table has no RLS policy');
select policies_are('public', 'managed_service_events', array[]::text[],
  'event table has no RLS policy');
select policies_are('public', 'managed_service_control_operations', array[]::text[],
  'operation table has no RLS policy');

select has_function(
  'public', 'provision_managed_service_relationship',
  array['uuid', 'uuid', 'managed_service_scope[]', 'uuid'],
  'service-role relationship provisioning exists'
);
select function_privs_are(
  'public', 'provision_managed_service_relationship',
  array['uuid', 'uuid', 'managed_service_scope[]', 'uuid'],
  'service_role', array['EXECUTE'],
  'only service role receives provisioning execute authority'
);
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.provision_managed_service_relationship(uuid,uuid,public.managed_service_scope[],uuid)',
  'EXECUTE'
), 'ordinary authenticated users cannot provision relationships');

select is(
  pg_catalog.pg_get_function_result(
    'public.get_current_membership_context()'::regprocedure
  ),
  'TABLE(membership_id uuid, organization_id uuid, organization_name text, membership_role organization_role, membership_status record_status)',
  'current Membership context preserves its exact five-column shape'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_my_organization_choices()'::regprocedure
  ),
  'TABLE(organization_key text, organization_name text, membership_role organization_role)',
  'Organization choices preserve their exact three-column shape'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_current_managed_service_context()'::regprocedure
  ),
  'TABLE(provider_name text, client_name text, effective_role organization_role, scopes managed_service_scope[])',
  'current managed context is exact and identifier-free'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_provider_managed_relationships()'::regprocedure
  ),
  'TABLE(relationship_key text, client_name text, relationship_status managed_service_relationship_status, scopes managed_service_scope[], relationship_version bigint)',
  'provider relationship projection is exact and opaque'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_provider_managed_operator_candidates(text)'::regprocedure
  ),
  'TABLE(operator_key text, operator_name text, provider_role organization_role)',
  'operator candidate projection is exact and opaque'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_provider_managed_operator_assignments(text)'::regprocedure
  ),
  'TABLE(assignment_key text, operator_name text, effective_role organization_role, scopes managed_service_scope[], assignment_status managed_service_assignment_status, assignment_version bigint)',
  'provider assignment projection is exact and opaque'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_client_managed_relationships()'::regprocedure
  ),
  'TABLE(relationship_key text, provider_name text, relationship_status managed_service_relationship_status, scopes managed_service_scope[], relationship_version bigint)',
  'client relationship projection is exact and opaque'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_selected_organization_module_access(uuid)'::regprocedure
  ),
  'TABLE(client_operations_enabled boolean, direct_mail_enabled boolean)',
  'module projection remains exact and boolean-only'
);

select function_privs_are(
  'public', function_name, argument_types,
  'authenticated', array['EXECUTE'],
  function_name || ' is authenticated-only'
)
from (values
  ('set_active_managed_organization_by_key', array['text']::text[]),
  ('return_to_managed_service_provider', array[]::text[]),
  ('get_current_managed_service_context', array[]::text[]),
  ('get_provider_managed_relationships', array[]::text[]),
  ('get_provider_managed_operator_candidates', array['text']::text[]),
  ('get_provider_managed_operator_assignments', array['text']::text[]),
  ('get_client_managed_relationships', array[]::text[]),
  ('assign_managed_service_operator', array[
    'text', 'text', 'organization_role',
    'managed_service_scope[]', 'uuid', 'bigint'
  ]::text[]),
  ('revoke_managed_service_operator', array['text', 'uuid', 'bigint']::text[]),
  ('revoke_managed_service_relationship', array['text', 'uuid', 'bigint']::text[])
) as functions(function_name, argument_types);
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.resolve_active_managed_service_context(uuid,public.managed_service_scope)',
  'EXECUTE'
), 'authenticated callers cannot invoke the internal managed resolver');
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.managed_service_opaque_key(text,uuid,uuid,uuid)',
  'EXECUTE'
), 'opaque-key derivation remains private');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.resolve_client_actor_context(uuid)', 'EXECUTE'
), 'Client Core resolver remains private');
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.resolve_service_definition_actor_context(uuid)', 'EXECUTE'
), 'Service Definition resolver remains private');
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.resolve_client_service_actor_context(uuid)', 'EXECUTE'
), 'Client Service resolver remains private');

-- Provider, client, unrelated Organization, and individual operator fixtures.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('e5100000-0000-4000-8000-000000000001', 'msp-provider-owner@example.com', 'x', '{}', now(), now()),
  ('e5100000-0000-4000-8000-000000000002', 'msp-provider-sales@example.com', 'x', '{}', now(), now()),
  ('e5100000-0000-4000-8000-000000000003', 'msp-client-owner@example.com', 'x', '{}', now(), now()),
  ('e5100000-0000-4000-8000-000000000004', 'msp-unrelated-owner@example.com', 'x', '{}', now(), now()),
  ('e5100000-0000-4000-8000-000000000005', 'msp-provider-advertiser@example.com', 'x', '{}', now(), now());

insert into public.organizations(id, name, status) values
  ('e5200000-0000-4000-8000-000000000001', '304 Provider', 'active'),
  ('e5200000-0000-4000-8000-000000000002', 'Managed Client', 'active'),
  ('e5200000-0000-4000-8000-000000000003', 'Unrelated Tenant', 'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('e5300000-0000-4000-8000-000000000001', 'e5200000-0000-4000-8000-000000000001', 'e5100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('e5300000-0000-4000-8000-000000000002', 'e5200000-0000-4000-8000-000000000001', 'e5100000-0000-4000-8000-000000000002', 'salesperson', 'active'),
  ('e5300000-0000-4000-8000-000000000003', 'e5200000-0000-4000-8000-000000000002', 'e5100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('e5300000-0000-4000-8000-000000000004', 'e5200000-0000-4000-8000-000000000003', 'e5100000-0000-4000-8000-000000000004', 'owner', 'active'),
  ('e5300000-0000-4000-8000-000000000005', 'e5200000-0000-4000-8000-000000000001', 'e5100000-0000-4000-8000-000000000005', 'advertiser', 'active'),
  ('e5300000-0000-4000-8000-000000000006', 'e5200000-0000-4000-8000-000000000003', 'e5100000-0000-4000-8000-000000000002', 'designer', 'active'),
  ('e5300000-0000-4000-8000-000000000007', 'e5200000-0000-4000-8000-000000000003', 'e5100000-0000-4000-8000-000000000001', 'administrator', 'active');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values
  ('e5100000-0000-4000-8000-000000000001', 'Provider Owner', 'msp-provider-owner@example.com', 'e5200000-0000-4000-8000-000000000001', 'active'),
  ('e5100000-0000-4000-8000-000000000002', 'Provider Sales', 'msp-provider-sales@example.com', 'e5200000-0000-4000-8000-000000000001', 'active'),
  ('e5100000-0000-4000-8000-000000000003', 'Client Owner', 'msp-client-owner@example.com', 'e5200000-0000-4000-8000-000000000002', 'active'),
  ('e5100000-0000-4000-8000-000000000004', 'Unrelated Owner', 'msp-unrelated-owner@example.com', 'e5200000-0000-4000-8000-000000000003', 'active'),
  ('e5100000-0000-4000-8000-000000000005', 'Provider Advertiser', 'msp-provider-advertiser@example.com', 'e5200000-0000-4000-8000-000000000001', 'active');

-- Platform provisioning, exact replay, changed replay, and no reactivation.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$select * from public.provision_managed_service_relationship(
    'e5200000-0000-4000-8000-000000000001',
    'e5200000-0000-4000-8000-000000000002',
    array['client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000001'
  )$$,
  '42501', 'permission denied for function provision_managed_service_relationship',
  'authenticated provider Owner cannot provision a relationship'
);
reset role;

set local role service_role;
select set_config('request.jwt.claim.role', 'service_role', true);
select lives_ok(
  $$select * from public.provision_managed_service_relationship(
    'e5200000-0000-4000-8000-000000000001',
    'e5200000-0000-4000-8000-000000000002',
    array['service_delivery','client_core','financial_read']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000001'
  )$$,
  'service role provisions an active scoped relationship'
);
select lives_ok(
  $$select * from public.provision_managed_service_relationship(
    'e5200000-0000-4000-8000-000000000001',
    'e5200000-0000-4000-8000-000000000002',
    array['financial_read','client_core','service_delivery']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000001'
  )$$,
  'canonical exact provisioning replay succeeds'
);
select throws_ok(
  $$select * from public.provision_managed_service_relationship(
    'e5200000-0000-4000-8000-000000000001',
    'e5200000-0000-4000-8000-000000000002',
    array['client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000001'
  )$$,
  '23505', 'MANAGED_SERVICE_OPERATION_CONFLICT',
  'changed provisioning replay conflicts'
);
reset role;

select is((
  select count(*) from public.managed_service_relationships
), 1::bigint, 'provisioning replay creates exactly one relationship');
select results_eq(
  $$select scopes from public.managed_service_relationships$$,
  $$values (array['client_core','financial_read','service_delivery']::public.managed_service_scope[])$$,
  'relationship scopes are canonical and duplicate-free'
);
select is((
  select count(*) from public.managed_service_control_operations
  where command_type = 'provision_relationship'
), 1::bigint, 'provisioning stores one immutable operation');
select is((
  select count(*) from public.managed_service_events
  where action = 'relationship_provisioned'
), 1::bigint, 'provisioning stores one immutable event');

-- Provider administration uses caller-bound opaque relationship/operator keys.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select results_eq(
  $$select client_name, relationship_status, scopes, relationship_version
    from public.get_provider_managed_relationships()$$,
  $$values (
    'Managed Client'::text,
    'active'::public.managed_service_relationship_status,
    array['client_core','financial_read','service_delivery']::public.managed_service_scope[],
    1::bigint
  )$$,
  'provider Owner sees the safe scoped relationship projection'
);
select ok((
  select relationship_key ~ '^msp1_[0-9a-f]{64}$'
    and row_to_json(projected)::text !~
      '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  from public.get_provider_managed_relationships() as projected
), 'provider projection contains only opaque locator and no UUID');
select results_eq(
  $$select operator_name, provider_role
    from public.get_provider_managed_operator_candidates(
      (select relationship_key from public.get_provider_managed_relationships())
    ) order by operator_name$$,
  $$values
    ('Provider Owner'::text, 'owner'::public.organization_role),
    ('Provider Sales'::text, 'salesperson'::public.organization_role)$$,
  'provider candidates are active internal provider members only'
);
select set_config(
  'atlas_test.provider_relationship_key',
  (select relationship_key from public.get_provider_managed_relationships()),
  true
);
select set_config(
  'atlas_test.provider_owner_key',
  (select operator_key
    from public.get_provider_managed_operator_candidates(
      (select relationship_key from public.get_provider_managed_relationships())
    ) where operator_name = 'Provider Owner'),
  true
);
select set_config(
  'atlas_test.provider_sales_key',
  (select operator_key
    from public.get_provider_managed_operator_candidates(
      (select relationship_key from public.get_provider_managed_relationships())
    ) where operator_name = 'Provider Sales'),
  true
);

select throws_ok(
  $$select * from public.assign_managed_service_operator(
    current_setting('atlas_test.provider_relationship_key'),
    current_setting('atlas_test.provider_owner_key'),
    'owner', array['client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000002', 1
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'delegated Owner role is forbidden'
);
select throws_ok(
  $$select * from public.assign_managed_service_operator(
    current_setting('atlas_test.provider_relationship_key'),
    current_setting('atlas_test.provider_sales_key'),
    'salesperson', array['sales']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000003', 1
  )$$,
  '42501', 'MANAGED_SERVICE_SCOPE_NOT_PERMITTED',
  'assignment scopes must be a subset of relationship scopes'
);
select throws_ok(
  $$select * from public.assign_managed_service_operator(
    current_setting('atlas_test.provider_relationship_key'),
    current_setting('atlas_test.provider_sales_key'),
    'administrator', array['client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000011', 1
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'effective role cannot exceed the operator active provider Membership role'
);
select lives_ok(
  $$select * from public.assign_managed_service_operator(
    current_setting('atlas_test.provider_relationship_key'),
    current_setting('atlas_test.provider_owner_key'),
    'administrator',
    array['service_delivery','financial_read','client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000004', 1
  )$$,
  'provider Owner delegates a bounded Administrator assignment'
);
select lives_ok(
  $$select * from public.assign_managed_service_operator(
    current_setting('atlas_test.provider_relationship_key'),
    current_setting('atlas_test.provider_owner_key'),
    'administrator',
    array['client_core','financial_read','service_delivery']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000004', 1
  )$$,
  'exact assignment replay succeeds before stale evaluation'
);
select throws_ok(
  $$select * from public.assign_managed_service_operator(
    current_setting('atlas_test.provider_relationship_key'),
    current_setting('atlas_test.provider_sales_key'),
    'salesperson', array['client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000004', 1
  )$$,
  '23505', 'MANAGED_SERVICE_OPERATION_CONFLICT',
  'changed assignment operation reuse conflicts before stale evaluation'
);
select throws_ok(
  $$select * from public.assign_managed_service_operator(
    current_setting('atlas_test.provider_relationship_key'),
    current_setting('atlas_test.provider_sales_key'),
    'salesperson', array['client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000005', 1
  )$$,
  '40001', 'MANAGED_SERVICE_STALE_VERSION',
  'stale relationship version rejects a second assignment'
);
reset role;
select is((
  select count(*) from public.managed_service_control_operations
  where operation_id in (
    'e5400000-0000-4000-8000-000000000002',
    'e5400000-0000-4000-8000-000000000003',
    'e5400000-0000-4000-8000-000000000005',
    'e5400000-0000-4000-8000-000000000011'
  )
), 0::bigint, 'failed assignment operations leave no evidence residue');

select results_eq(
  $$select status, role from public.organization_memberships
    where organization_id = 'e5200000-0000-4000-8000-000000000002'
      and user_id = 'e5100000-0000-4000-8000-000000000001'$$,
  $$values ('archived'::public.record_status, 'administrator'::public.organization_role)$$,
  'assignment creates only an archived client execution Membership'
);
select is((
  select count(*) from public.organization_memberships
  where organization_id = 'e5200000-0000-4000-8000-000000000002'
    and user_id = 'e5100000-0000-4000-8000-000000000001'
    and status = 'active'
), 0::bigint, 'no active convenience client Membership exists');

-- Opaque selection, exact compatibility projection, resolver opt-ins, and denials.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is((
  select count(*) from public.get_my_organization_choices()
  where organization_key ~ '^msp1_[0-9a-f]{64}$'
    and organization_name = 'Managed Client'
), 1::bigint, 'active assignment adds one distinct opaque managed choice');
select throws_ok(
  $$select public.set_active_organization_by_key(
    (select organization_key from public.get_my_organization_choices()
      where organization_name = 'Managed Client')
  )$$,
  '22023', 'INVALID_ACTIVE_ORGANIZATION',
  'managed choice cannot resolve through the direct selection command'
);
select lives_ok(
  $$select public.set_active_managed_organization_by_key(
    (select organization_key from public.get_my_organization_choices()
      where organization_name = 'Managed Client')
  )$$,
  'managed selection resolves only through its assignment-bound command'
);
select results_eq(
  $$select organization_name, membership_role, membership_status
    from public.get_current_membership_context()$$,
  $$values (
    'Managed Client'::text,
    'administrator'::public.organization_role,
    'active'::public.record_status
  )$$,
  'five-column context synthesizes active authority from archived execution lineage'
);
select results_eq(
  $$select * from public.get_current_managed_service_context()$$,
  $$values (
    '304 Provider'::text, 'Managed Client'::text,
    'administrator'::public.organization_role,
    array['client_core','financial_read','service_delivery']::public.managed_service_scope[]
  )$$,
  'managed context exposes only safe names, role, and scopes'
);
select lives_ok(
  $$select * from public.get_command_center_service_attention(
    'e5200000-0000-4000-8000-000000000002'::uuid, 100
  )$$,
  'managed Service Delivery context can load its authoritative attention queue'
);
select ok((
  select row_to_json(context_row)::text !~
    '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  from public.get_current_managed_service_context() as context_row
), 'current managed context contains no raw identifier');
select results_eq(
  $$select * from public.get_selected_organization_module_access(
    'e5200000-0000-4000-8000-000000000002'
  )$$,
  $$values (true, false)$$,
  'managed Service Delivery requires assignment scope plus client entitlement and Direct Mail stays false'
);
select lives_ok(
  $$select * from public.get_clients(
    'e5200000-0000-4000-8000-000000000002', 'active', 100
  )$$,
  'Client Core read is allowed by explicit client_core scope'
);
select lives_ok(
  $$select * from public.get_service_definitions(
    'e5200000-0000-4000-8000-000000000002', 'all', 100
  )$$,
  'Service Catalog read is allowed by explicit service_delivery scope'
);
select lives_ok(
  $$select * from public.create_client(
    'e5200000-0000-4000-8000-000000000002',
    'e5500000-0000-4000-8000-000000000001',
    'Managed Core Client', null
  )$$,
  'delegated Client Core mutation succeeds through the scoped resolver'
);
select lives_ok(
  $$select * from public.create_service_definition(
    'e5200000-0000-4000-8000-000000000002',
    'e5500000-0000-4000-8000-000000000002',
    'managed_delivery', 'Managed Delivery', null
  )$$,
  'delegated Service Delivery mutation succeeds through the scoped resolver'
);
select throws_ok(
  $$select * from public.get_tasks(
    'e5200000-0000-4000-8000-000000000002', 'active', 100
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'Tasks do not accept managed assignment authority'
);
select throws_ok(
  $$select * from public.list_payment_receipt_summaries(
    'e5200000-0000-4000-8000-000000000002'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'financial reads do not accept managed assignment authority yet'
);
select is(
  public.has_selected_direct_mail_access(
    'e5200000-0000-4000-8000-000000000002'
  ), false,
  'Direct Mail authority is always absent in managed context'
);
select throws_ok(
  $$select * from public.clients$$,
  '42501', 'permission denied for table clients',
  'managed operator receives no raw Client table read'
);
select throws_ok(
  $$select * from public.organization_memberships$$,
  '42501', 'permission denied for table organization_memberships',
  'managed operator receives no raw Membership table read'
);
reset role;

select results_eq(
  $$select scope, action from public.managed_service_events
    where event_kind = 'delegated_mutation'
    order by scope, action$$,
  $$values
    ('client_core'::public.managed_service_scope, 'create_client'::text),
    ('service_delivery'::public.managed_service_scope, 'create_service_definition'::text)$$,
  'delegated mutation evidence records actual scope and action'
);
select ok((
  select bool_and(
    actor_user_id = 'e5100000-0000-4000-8000-000000000001'
    and provider_organization_id = 'e5200000-0000-4000-8000-000000000001'
    and client_organization_id = 'e5200000-0000-4000-8000-000000000002'
    and relationship_id is not null
    and assignment_id is not null
    and occurred_at is not null
  )
  from public.managed_service_events
  where event_kind = 'delegated_mutation'
), 'delegated evidence captures actor, provider, client, relationship, assignment, and timestamp');
select throws_ok(
  $$update public.managed_service_events set action = 'tampered'
    where event_kind = 'delegated_mutation'$$,
  '55000', 'MANAGED_SERVICE_EVIDENCE_IMMUTABLE',
  'delegated lineage evidence is immutable'
);
select throws_ok(
  $$delete from public.managed_service_control_operations
    where command_type = 'assign_operator'$$,
  '55000', 'MANAGED_SERVICE_EVIDENCE_IMMUTABLE',
  'control operation evidence is immutable'
);

-- Return and direct selection clear the marker; wrong provider selection fails.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select lives_ok(
  $$select public.set_active_organization_by_key(
    (select organization_key from public.get_my_organization_choices()
      where organization_name = '304 Provider')
  )$$,
  'direct Organization selection succeeds from managed context'
);
select is((
  select active_managed_service_assignment_id
  from public.profiles
  where id = 'e5100000-0000-4000-8000-000000000001'
), null::uuid, 'direct Organization selection clears the managed marker');
select lives_ok(
  $$select public.set_active_managed_organization_by_key(
    (select organization_key from public.get_my_organization_choices()
      where organization_name = 'Managed Client')
  )$$,
  'managed context can be entered again from the provider'
);
select lives_ok(
  $$select public.return_to_managed_service_provider()$$,
  'no-argument return restores the direct provider context'
);
select results_eq(
  $$select organization_name, membership_role
    from public.get_current_membership_context()$$,
  $$values ('304 Provider'::text, 'owner'::public.organization_role)$$,
  'return-to-provider restores ordinary direct Membership context'
);
reset role;

update public.profiles
set active_organization_id = 'e5200000-0000-4000-8000-000000000003'
where id = 'e5100000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$select public.set_active_managed_organization_by_key(
    (select organization_key from public.get_my_organization_choices()
      where organization_name = 'Managed Client')
  )$$,
  '42501', 'INVALID_ACTIVE_ORGANIZATION',
  'managed selection derives and enforces the directly selected provider'
);
reset role;
update public.profiles
set active_organization_id = 'e5200000-0000-4000-8000-000000000001'
where id = 'e5100000-0000-4000-8000-000000000001';

-- Assignment revocation is terminal and invalidates active managed context.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select lives_ok(
  $$select * from public.revoke_managed_service_operator(
    (select assignment_key
      from public.get_provider_managed_operator_assignments(
        (select relationship_key from public.get_provider_managed_relationships())
      ) where operator_name = 'Provider Owner'),
    'e5400000-0000-4000-8000-000000000006', 1
  )$$,
  'provider Owner revokes an operator assignment'
);
select lives_ok(
  $$select * from public.revoke_managed_service_operator(
    (select assignment_key
      from public.get_provider_managed_operator_assignments(
        (select relationship_key from public.get_provider_managed_relationships())
      ) where operator_name = 'Provider Owner'),
    'e5400000-0000-4000-8000-000000000006', 1
  )$$,
  'exact assignment revocation replay succeeds before inactive-state checks'
);
select throws_ok(
  $$select * from public.revoke_managed_service_operator(
    (select assignment_key
      from public.get_provider_managed_operator_assignments(
        (select relationship_key from public.get_provider_managed_relationships())
      ) where operator_name = 'Provider Owner'),
    'e5400000-0000-4000-8000-000000000006', 2
  )$$,
  '23505', 'MANAGED_SERVICE_OPERATION_CONFLICT',
  'changed assignment revocation replay conflicts'
);
reset role;
select throws_ok(
  $$update public.managed_service_operator_assignments
    set status = 'active', version = version + 1, revoked_at = null
    where operator_user_id = 'e5100000-0000-4000-8000-000000000001'$$,
  '55000', 'MANAGED_SERVICE_ASSIGNMENT_IMMUTABLE',
  'revoked assignments cannot reactivate'
);
update public.profiles
set active_organization_id = 'e5200000-0000-4000-8000-000000000002',
    active_managed_service_assignment_id = (
      select id from public.managed_service_operator_assignments
      where operator_user_id = 'e5100000-0000-4000-8000-000000000001'
    )
where id = 'e5100000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is((select count(*) from public.get_current_managed_service_context()), 0::bigint,
  'revoked assignment invalidates a stale managed Profile marker immediately');
select throws_ok(
  $$select * from public.get_clients(
    'e5200000-0000-4000-8000-000000000002', 'active', 100
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'revoked assignment denies delegated Client Core immediately'
);
reset role;
update public.profiles
set active_organization_id = 'e5200000-0000-4000-8000-000000000001',
    active_managed_service_assignment_id = null
where id = 'e5100000-0000-4000-8000-000000000001';

-- Assign a second operator for independent provider/profile/relation invalidation.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select lives_ok(
  $$select * from public.assign_managed_service_operator(
    (select relationship_key from public.get_provider_managed_relationships()),
    (select operator_key from public.get_provider_managed_operator_candidates(
      (select relationship_key from public.get_provider_managed_relationships())
    ) where operator_name = 'Provider Sales'),
    'salesperson', array['client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000007', 3
  )$$,
  'provider Owner assigns a least-privilege Salesperson operator'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select lives_ok(
  $$select public.set_active_managed_organization_by_key(
    (select organization_key from public.get_my_organization_choices()
      where organization_name = 'Managed Client')
  )$$,
  'second operator enters the managed client'
);
select lives_ok(
  $$select * from public.get_clients(
    'e5200000-0000-4000-8000-000000000002', 'active', 100
  )$$,
  'client_core-only operator can read Client Core'
);
select throws_ok(
  $$select * from public.get_service_definitions(
    'e5200000-0000-4000-8000-000000000002', 'all', 100
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'client_core-only operator cannot use Service Delivery resolver'
);
reset role;

update public.organization_memberships
set status = 'archived'
where id = 'e5300000-0000-4000-8000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is((select count(*) from public.get_current_managed_service_context()), 0::bigint,
  'provider Membership revocation invalidates managed context immediately');
select throws_ok(
  $$select * from public.get_clients(
    'e5200000-0000-4000-8000-000000000002', 'active', 100
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'provider Membership revocation denies delegated Client Core');
reset role;
update public.organization_memberships
set status = 'active'
where id = 'e5300000-0000-4000-8000-000000000002';

update public.profiles set status = 'archived'
where id = 'e5100000-0000-4000-8000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is((select count(*) from public.get_current_membership_context()), 0::bigint,
  'inactive Profile invalidates synthesized Membership context');
reset role;
update public.profiles set status = 'active'
where id = 'e5100000-0000-4000-8000-000000000002';

-- Client Owner alone can revoke; relationship revocation immediately denies operator.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000004', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is((select count(*) from public.get_client_managed_relationships()), 0::bigint,
  'unrelated Organization Owner cannot discover a relationship');
select throws_ok(
  $$select * from public.revoke_managed_service_relationship(
    'msp1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    'e5400000-0000-4000-8000-000000000008', 4
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'unrelated caller cannot use a forged relationship locator'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select results_eq(
  $$select provider_name, relationship_status, relationship_version
    from public.get_client_managed_relationships()$$,
  $$values (
    '304 Provider'::text,
    'active'::public.managed_service_relationship_status,
    4::bigint
  )$$,
  'client Owner sees only safe provider relationship facts'
);
select lives_ok(
  $$select * from public.revoke_managed_service_relationship(
    (select relationship_key from public.get_client_managed_relationships()),
    'e5400000-0000-4000-8000-000000000009', 4
  )$$,
  'client Owner revokes the relationship at the expected version'
);
select lives_ok(
  $$select * from public.revoke_managed_service_relationship(
    (select relationship_key from public.get_client_managed_relationships()),
    'e5400000-0000-4000-8000-000000000009', 4
  )$$,
  'exact relationship revocation replay succeeds before revoked-state checks'
);
select throws_ok(
  $$select * from public.revoke_managed_service_relationship(
    (select relationship_key from public.get_client_managed_relationships()),
    'e5400000-0000-4000-8000-000000000009', 5
  )$$,
  '23505', 'MANAGED_SERVICE_OPERATION_CONFLICT',
  'changed relationship revocation replay conflicts'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e5100000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is((select count(*) from public.get_current_managed_service_context()), 0::bigint,
  'client revocation invalidates managed context immediately');
select throws_ok(
  $$select * from public.get_clients(
    'e5200000-0000-4000-8000-000000000002', 'active', 100
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'client revocation immediately denies delegated Client Core');
reset role;

select results_eq(
  $$select status, version, revoked_at is not null
    from public.managed_service_relationships$$,
  $$values (
    'revoked'::public.managed_service_relationship_status,
    5::bigint, true
  )$$,
  'relationship has terminal revocation lineage and monotonic version'
);
select is((
  select count(*) from public.managed_service_operator_assignments
  where status = 'active'
), 0::bigint, 'relationship revocation revokes every active assignment');
select throws_ok(
  $$update public.managed_service_relationships
    set status = 'active', version = version + 1, revoked_at = null$$,
  '55000', 'MANAGED_SERVICE_RELATIONSHIP_IMMUTABLE',
  'revoked relationship cannot reactivate'
);

set local role service_role;
select set_config('request.jwt.claim.role', 'service_role', true);
select lives_ok(
  $$select * from public.provision_managed_service_relationship(
    'e5200000-0000-4000-8000-000000000001',
    'e5200000-0000-4000-8000-000000000002',
    array['client_core']::public.managed_service_scope[],
    'e5400000-0000-4000-8000-000000000010'
  )$$,
  'fresh platform authorization creates new relationship lineage'
);
reset role;
select results_eq(
  $$select status, version, (
      select count(*) from public.managed_service_control_operations
      where operation_id = 'e5400000-0000-4000-8000-000000000010'
    ) as operation_count
    from public.managed_service_relationships
    order by status, version$$,
  $$values
    ('active'::public.managed_service_relationship_status, 1::bigint, 1::bigint),
    ('revoked'::public.managed_service_relationship_status, 5::bigint, 1::bigint)$$,
  'revoked lineage stays terminal and new authorization records fresh lineage'
);

select * from finish();
rollback;

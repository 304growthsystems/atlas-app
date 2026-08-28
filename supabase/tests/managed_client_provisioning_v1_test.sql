begin;
create extension if not exists pgtap;
select no_plan();

select has_type('public', 'managed_client_module', 'managed Client module enum exists');
select enum_has_labels(
  'public', 'managed_client_module',
  array['atlas_core', 'client_operations', 'sales', 'client_requests', 'reporting'],
  'only general customer modules are provisionable'
);
select has_table('public', 'platform_managed_client_provisioners',
  'individual platform capability records exist');
select has_table('public', 'managed_client_provisionings',
  'immutable provisioning evidence exists');
select has_table('public', 'managed_client_provisioning_operations',
  'immutable provisioning replay evidence exists');

select table_privs_are(
  'public', private_table, application_role, array[]::text[],
  application_role || ' has no direct privileges on ' || private_table
)
from (values
  ('platform_managed_client_provisioners'),
  ('managed_client_provisionings'),
  ('managed_client_provisioning_operations')
) as private_tables(private_table)
cross join (values ('anon'), ('authenticated'), ('service_role'))
  as application_roles(application_role);

select policies_are('public', private_table, array[]::text[],
  private_table || ' has zero RLS policies')
from (values
  ('platform_managed_client_provisioners'),
  ('managed_client_provisionings'),
  ('managed_client_provisioning_operations')
) as private_tables(private_table);

select function_privs_are(
  'public', function_name, argument_types, 'authenticated', array['EXECUTE'],
  function_name || ' is authenticated-only'
)
from (values
  ('get_managed_client_provisioning_context', array[]::text[]),
  ('get_managed_client_provisioning_organization_candidates', array[]::text[]),
  ('get_managed_client_provisioning_operator_candidates', array[]::text[]),
  ('provision_managed_client', array[
    'text', 'text', 'text', 'text', 'managed_client_module[]',
    'managed_service_scope[]', 'text', 'organization_role',
    'managed_service_scope[]', 'text', 'uuid'
  ]::text[])
) as functions(function_name, argument_types);
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.resolve_managed_client_provisioner()', 'EXECUTE'
), 'the platform-authority resolver is private');
select ok(not pg_catalog.has_function_privilege(
  'authenticated',
  'public.managed_client_provisioning_key(text,uuid,uuid,text)', 'EXECUTE'
), 'opaque provisioning key derivation is private');

insert into auth.users(id, email, encrypted_password, raw_user_meta_data, created_at, updated_at)
values
  ('f7100000-0000-4000-8000-000000000001', 'platform@pilot.example', 'x', '{}', now(), now()),
  ('f7100000-0000-4000-8000-000000000002', 'ordinary@pilot.example', 'x', '{}', now(), now());
insert into public.organizations(id, name, timezone, timezone_confirmed, status)
values
  ('f7200000-0000-4000-8000-000000000001', '304 Pilot Provider', 'America/New_York', true, 'active'),
  ('f7200000-0000-4000-8000-000000000002', 'Eligible Existing Client', 'America/Chicago', false, 'active'),
  ('f7200000-0000-4000-8000-000000000003', 'Selected Existing Client', 'America/Chicago', false, 'active');
insert into public.profiles(id, display_name, normalized_email, active_organization_id, status)
values
  ('f7100000-0000-4000-8000-000000000001', 'Platform Operator', 'platform@pilot.example', 'f7200000-0000-4000-8000-000000000001', 'active'),
  ('f7100000-0000-4000-8000-000000000002', 'Ordinary Owner', 'ordinary@pilot.example', 'f7200000-0000-4000-8000-000000000001', 'active');
insert into public.organization_memberships(id, organization_id, user_id, role, status)
values
  ('f7300000-0000-4000-8000-000000000001', 'f7200000-0000-4000-8000-000000000001', 'f7100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('f7300000-0000-4000-8000-000000000002', 'f7200000-0000-4000-8000-000000000001', 'f7100000-0000-4000-8000-000000000002', 'owner', 'active');
insert into public.platform_managed_client_provisioners(
  id, user_id, provider_organization_id, status
) values (
  'f7400000-0000-4000-8000-000000000001',
  'f7100000-0000-4000-8000-000000000001',
  'f7200000-0000-4000-8000-000000000001', 'active'
);

create temporary table mcp_test_keys(
  operator_key text, organization_key text, selected_organization_key text
);
insert into mcp_test_keys
select
  public.managed_client_provisioning_key(
    'provider-operator', 'f7100000-0000-4000-8000-000000000001',
    'f7300000-0000-4000-8000-000000000001',
    'f7400000-0000-4000-8000-000000000001'
  ),
  public.managed_client_provisioning_key(
    'eligible-organization', 'f7100000-0000-4000-8000-000000000001',
    'f7200000-0000-4000-8000-000000000002',
    pg_catalog.jsonb_build_array(
      (select name from public.organizations where id='f7200000-0000-4000-8000-000000000002'),
      (select timezone from public.organizations where id='f7200000-0000-4000-8000-000000000002'),
      (select timezone_confirmed from public.organizations where id='f7200000-0000-4000-8000-000000000002'),
      (select status from public.organizations where id='f7200000-0000-4000-8000-000000000002')
    )::text
  ),
  public.managed_client_provisioning_key(
    'eligible-organization', 'f7100000-0000-4000-8000-000000000001',
    'f7200000-0000-4000-8000-000000000003',
    pg_catalog.jsonb_build_array(name, timezone, timezone_confirmed, status)::text
  )
from public.organizations where id='f7200000-0000-4000-8000-000000000003';
grant select on mcp_test_keys to authenticated;

set local request.jwt.claim.sub = 'f7100000-0000-4000-8000-000000000002';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.get_managed_client_provisioning_context()$$,
  '42501', 'NOT_AUTHORIZED',
  'an ordinary provider Owner has no platform provisioning authority'
);
select throws_ok(
  $$select * from public.provision_managed_client(
    'create', null, 'Denied Client', 'America/New_York',
    array['atlas_core']::public.managed_client_module[],
    array['client_core']::public.managed_service_scope[],
    (select operator_key from mcp_test_keys), 'administrator',
    array['client_core']::public.managed_service_scope[],
    'owner@denied.example', 'f7500000-0000-4000-8000-000000000001'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'ordinary Organization authority cannot provision a managed Client'
);
reset role;

set local request.jwt.claim.sub = 'f7100000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select results_eq(
  $$select provider_name from public.get_managed_client_provisioning_context()$$,
  $$values ('304 Pilot Provider'::text)$$,
  'the explicit platform actor receives only safe provider context'
);
select is(
  (select count(*)::integer from public.get_managed_client_provisioning_operator_candidates()),
  2,
  'eligible provider candidates are individually projected'
);
select ok(
  (select bool_and(operator_key ~ '^mcp1_[0-9a-f]{64}$')
   from public.get_managed_client_provisioning_operator_candidates()),
  'operator candidates use opaque keys only'
);

select lives_ok(
  $$select * from public.provision_managed_client(
    'create', null, 'Fictional Pilot Client', 'America/Los_Angeles',
    array['reporting','atlas_core','sales','client_requests','client_operations']::public.managed_client_module[],
    array['reporting','client_core','sales','client_requests','service_delivery']::public.managed_service_scope[],
    (select operator_key from mcp_test_keys), 'administrator',
    array['reporting','client_core','sales','client_requests','service_delivery']::public.managed_service_scope[],
    'OWNER@Pilot.Example', 'f7500000-0000-4000-8000-000000000002'
  )$$,
  'explicit platform authority provisions the complete managed Client atomically'
);
reset role;

select is((select count(*)::integer from public.organizations where name = 'Fictional Pilot Client'), 1,
  'one Client Organization was created');
select results_eq(
  $$select timezone, timezone_confirmed from public.organizations where name = 'Fictional Pilot Client'$$,
  $$values ('America/Los_Angeles'::text, true)$$,
  'the IANA timezone is explicitly confirmed'
);
select results_eq(
  $$select modules::text, initial_owner_normalized_email
    from public.managed_client_provisionings
    where client_organization_id = (select id from public.organizations where name = 'Fictional Pilot Client')$$,
  $$values ('{atlas_core,client_operations,client_requests,reporting,sales}'::text, 'owner@pilot.example'::text)$$,
  'general modules and normalized initial Owner preparation are immutable evidence'
);
select is((select count(*)::integer from public.managed_service_relationships r join public.organizations o on o.id=r.client_organization_id where o.name='Fictional Pilot Client'), 1,
  'one managed relationship exists');
select is((select count(*)::integer from public.managed_service_operator_assignments a join public.organizations o on o.id=a.client_organization_id where o.name='Fictional Pilot Client'), 1,
  'one named provider assignment exists');
select is((select count(*)::integer from public.organization_memberships m join public.organizations o on o.id=m.organization_id where o.name='Fictional Pilot Client' and m.status='archived'), 1,
  'delegated execution uses one archived Membership lineage');
select is((select count(*)::integer from public.managed_service_events e join public.organizations o on o.id=e.client_organization_id where o.name='Fictional Pilot Client'), 2,
  'relationship and assignment events are immutable evidence');
select is((select count(*)::integer from public.managed_client_provisioning_operations), 1,
  'one provisioning operation is recorded');
select is((select count(*)::integer from public.organization_direct_mail_entitlements d join public.organizations o on o.id=d.organization_id where o.name='Fictional Pilot Client' and d.enabled), 0,
  'managed Client provisioning never enables Direct Mail');

set local request.jwt.claim.sub = 'f7100000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select results_eq(
  $$select relationship_status::text, replayed from public.provision_managed_client(
    'create', null, 'Fictional Pilot Client', 'America/Los_Angeles',
    array['reporting','atlas_core','sales','client_requests','client_operations']::public.managed_client_module[],
    array['reporting','client_core','sales','client_requests','service_delivery']::public.managed_service_scope[],
    (select operator_key from mcp_test_keys), 'administrator',
    array['reporting','client_core','sales','client_requests','service_delivery']::public.managed_service_scope[],
    'OWNER@Pilot.Example', 'f7500000-0000-4000-8000-000000000002'
  )$$,
  $$values ('active'::text, true)$$,
  'exact operation replay returns the established result'
);
select throws_ok(
  $$select * from public.provision_managed_client(
    'create', null, 'Changed Replay Client', 'America/Los_Angeles',
    array['atlas_core']::public.managed_client_module[],
    array['client_core']::public.managed_service_scope[],
    (select operator_key from mcp_test_keys), 'administrator',
    array['client_core']::public.managed_service_scope[],
    'owner@pilot.example', 'f7500000-0000-4000-8000-000000000002'
  )$$,
  '23505', 'MANAGED_CLIENT_PROVISIONING_CONFLICT',
  'changed operation replay conflicts safely'
);
select throws_ok(
  $$select * from public.provision_managed_client(
    'create', null, 'Scope Escalation Client', 'America/New_York',
    array['atlas_core']::public.managed_client_module[],
    array['client_core']::public.managed_service_scope[],
    (select operator_key from mcp_test_keys), 'administrator',
    array['client_core','reporting']::public.managed_service_scope[],
    'owner@scope.example', 'f7500000-0000-4000-8000-000000000003'
  )$$,
  '42501', 'MANAGED_CLIENT_PROVISIONING_SCOPE_CONFLICT',
  'assignment scope cannot exceed relationship or module scope'
);
select throws_ok(
  $$select * from public.provision_managed_client(
    'create', null, 'Financial Scope Client', 'America/New_York',
    array['atlas_core','reporting']::public.managed_client_module[],
    array['client_core','financial_read']::public.managed_service_scope[],
    (select operator_key from mcp_test_keys), 'finance',
    array['client_core','financial_read']::public.managed_service_scope[],
    'owner@financial.example', 'f7500000-0000-4000-8000-000000000006'
  )$$,
  '42501', 'MANAGED_CLIENT_PROVISIONING_SCOPE_CONFLICT',
  'V1 managed Client provisioning does not grant financial scope'
);
select lives_ok(
  $$select * from public.provision_managed_client(
    'existing', (select selected_organization_key from mcp_test_keys),
    'Selected Existing Client', 'America/Denver',
    array['atlas_core','sales']::public.managed_client_module[],
    array['client_core','sales']::public.managed_service_scope[],
    (select operator_key from mcp_test_keys), 'administrator',
    array['client_core','sales']::public.managed_service_scope[],
    'owner@selected.example', 'f7500000-0000-4000-8000-000000000005'
  )$$,
  'an eligible existing Organization is provisioned without replacement'
);
reset role;
select is((select count(*)::integer from public.organizations where name='Scope Escalation Client'), 0,
  'a failed command leaves no partial Organization residue');
select is((select count(*)::integer from public.managed_client_provisioning_operations where operation_id='f7500000-0000-4000-8000-000000000003'), 0,
  'a failed command leaves no operation residue');
select is((select count(*)::integer from public.organizations where id='f7200000-0000-4000-8000-000000000003'), 1,
  'existing-Organization provisioning creates no replacement Organization');
select results_eq(
  $$select timezone, timezone_confirmed from public.organizations where id='f7200000-0000-4000-8000-000000000003'$$,
  $$values ('America/Denver'::text, true)$$,
  'existing-Organization provisioning explicitly confirms the selected IANA timezone'
);

update public.organizations set name = 'Eligible Existing Client Updated'
where id = 'f7200000-0000-4000-8000-000000000002';
set local request.jwt.claim.sub = 'f7100000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.provision_managed_client(
    'existing', (select organization_key from mcp_test_keys),
    'Eligible Existing Client Updated', 'America/New_York',
    array['atlas_core']::public.managed_client_module[],
    array['client_core']::public.managed_service_scope[],
    (select operator_key from mcp_test_keys), 'administrator',
    array['client_core']::public.managed_service_scope[],
    'owner@existing.example', 'f7500000-0000-4000-8000-000000000004'
  )$$,
  '40001', 'MANAGED_CLIENT_PROVISIONING_STALE',
  'a stale eligible-Organization key fails closed'
);
reset role;
select is((select count(*)::integer from public.managed_service_relationships where client_organization_id='f7200000-0000-4000-8000-000000000002'), 0,
  'stale selection leaves no relationship residue');

select throws_ok(
  $$update public.managed_client_provisionings set initial_owner_normalized_email='changed@example.com'$$,
  '55000', 'MANAGED_CLIENT_PROVISIONING_IMMUTABLE',
  'provisioning evidence rejects mutation'
);
select throws_ok(
  $$delete from public.managed_client_provisioning_operations$$,
  '55000', 'MANAGED_CLIENT_PROVISIONING_IMMUTABLE',
  'operation evidence rejects deletion'
);
select lives_ok(
  $$update public.platform_managed_client_provisioners
    set status='archived', revoked_at=pg_catalog.transaction_timestamp()
    where id='f7400000-0000-4000-8000-000000000001'$$,
  'platform provisioning capability supports only terminal revocation'
);
select throws_ok(
  $$update public.platform_managed_client_provisioners
    set status='active', revoked_at=null
    where id='f7400000-0000-4000-8000-000000000001'$$,
  '55000', 'MANAGED_CLIENT_PROVISIONER_IMMUTABLE',
  'revoked platform capability cannot be reactivated'
);

select * from finish();
rollback;

begin;
create extension if not exists pgtap;
select no_plan();

select has_table(
  'public', 'organization_client_operations_entitlements',
  'private Client Operations entitlement authority exists'
);
select col_is_pk(
  'public', 'organization_client_operations_entitlements', 'organization_id',
  'each Organization has at most one Client Operations entitlement'
);
select col_not_null(
  'public', 'organization_client_operations_entitlements', 'enabled',
  'entitlement state cannot be ambiguous'
);
select has_trigger(
  'public', 'organizations', 'initialize_client_operations_entitlement',
  'new Organizations receive explicit Client Operations authority'
);
select table_privs_are(
  'public', 'organization_client_operations_entitlements', 'anon',
  array[]::text[], 'anonymous has no entitlement table privileges'
);
select table_privs_are(
  'public', 'organization_client_operations_entitlements', 'authenticated',
  array[]::text[], 'authenticated has no entitlement table privileges'
);
select table_privs_are(
  'public', 'organization_client_operations_entitlements', 'service_role',
  array[]::text[], 'service role has no entitlement table privileges'
);
select is(
  (select count(*) from public.organization_client_operations_entitlements),
  (select count(*) from public.organizations),
  'migration backfills every existing Organization'
);

select has_function(
  'public', 'get_selected_organization_module_access', array['uuid'],
  'selected Organization module access projection exists'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_selected_organization_module_access(uuid)'::regprocedure
  ),
  'TABLE(client_operations_enabled boolean, direct_mail_enabled boolean)',
  'module access projection is exact, boolean-only, and identifier-free'
);
select ok((
  select procedure.prosecdef
    and procedure.provolatile = 's'
    and procedure.proconfig = array['search_path=""']::text[]
  from pg_catalog.pg_proc as procedure
  where procedure.oid =
    'public.get_selected_organization_module_access(uuid)'::regprocedure
), 'module access projection is stable SECURITY DEFINER with an empty search path');
select function_privs_are(
  'public', 'get_selected_organization_module_access', array['uuid'],
  'authenticated', array['EXECUTE'],
  'authenticated receives only the narrow module projection'
);
select ok(not pg_catalog.has_function_privilege(
  'anon', 'public.get_selected_organization_module_access(uuid)', 'EXECUTE'
), 'anonymous cannot execute the module projection');
select ok(not pg_catalog.has_function_privilege(
  'service_role', 'public.get_selected_organization_module_access(uuid)', 'EXECUTE'
), 'service role cannot execute the application projection');
select ok(
  pg_catalog.pg_get_functiondef(
    'public.resolve_client_actor_context(uuid)'::regprocedure
  ) not like '%organization_client_operations_entitlements%',
  'Client Core authority is independent from the Service Delivery entitlement'
);
select ok(
  pg_catalog.pg_get_functiondef(
    'public.resolve_client_service_actor_context(uuid)'::regprocedure
  ) like '%organization_client_operations_entitlements%',
  'Client Service and Obligation authority checks the private entitlement'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('d9100000-0000-4000-8000-000000000001', 'entitlement-owner@example.com', 'x', '{}', now(), now());

insert into public.organizations(id, name, status) values
  ('d9200000-0000-4000-8000-000000000001', 'Entitlement Primary', 'active'),
  ('d9200000-0000-4000-8000-000000000002', 'Entitlement Foreign', 'active');

select results_eq(
  $$select organization_id, enabled
    from public.organization_client_operations_entitlements
    where organization_id in (
      'd9200000-0000-4000-8000-000000000001'::uuid,
      'd9200000-0000-4000-8000-000000000002'::uuid
    ) order by organization_id$$,
  $$values
    ('d9200000-0000-4000-8000-000000000001'::uuid, true),
    ('d9200000-0000-4000-8000-000000000002'::uuid, true)$$,
  'the Organization trigger enables new tenants without onboarding rewrites'
);

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('d9300000-0000-4000-8000-000000000001', 'd9200000-0000-4000-8000-000000000001', 'd9100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('d9300000-0000-4000-8000-000000000002', 'd9200000-0000-4000-8000-000000000002', 'd9100000-0000-4000-8000-000000000001', 'owner', 'active');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values (
  'd9100000-0000-4000-8000-000000000001', 'Entitlement Owner',
  'entitlement-owner@example.com',
  'd9200000-0000-4000-8000-000000000001', 'active'
);

insert into public.clients(
  id, organization_id, name, normalized_name, status
) values (
  'd9400000-0000-4000-8000-000000000001',
  'd9200000-0000-4000-8000-000000000001',
  'Core Client', 'core client', 'active'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'd9100000-0000-4000-8000-000000000001', true
);
select results_eq(
  $$select * from public.get_selected_organization_module_access(
    'd9200000-0000-4000-8000-000000000001'
  )$$,
  $$values (true, false)$$,
  'selected active Organization receives its enabled projection'
);
select throws_ok(
  $$select * from public.get_selected_organization_module_access(
    'd9200000-0000-4000-8000-000000000002'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'a membership in another non-selected Organization does not grant authority'
);
select throws_ok(
  $$select * from public.organization_client_operations_entitlements$$,
  '42501', null,
  'authenticated cannot inspect private entitlement rows directly'
);

reset role;
update public.organization_client_operations_entitlements
set enabled = false
where organization_id = 'd9200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'd9100000-0000-4000-8000-000000000001', true
);
select results_eq(
  $$select * from public.get_selected_organization_module_access(
    'd9200000-0000-4000-8000-000000000001'
  )$$,
  $$values (false, false)$$,
  'disabled entitlement is projected without revealing private table context'
);
select is((
  select pg_catalog.count(*) from public.get_clients(
    'd9200000-0000-4000-8000-000000000001'
  )
), 1::bigint,
  'disabled Service Delivery still permits selected-Organization Client Core reads'
);
select throws_ok(
  $$select * from public.get_client_services(
    'd9200000-0000-4000-8000-000000000001',
    'd9400000-0000-4000-8000-000000000001'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'disabled entitlement denies Client Service and Obligation authority'
);

reset role;
delete from public.organization_client_operations_entitlements
where organization_id = 'd9200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'd9100000-0000-4000-8000-000000000001', true
);
select results_eq(
  $$select * from public.get_selected_organization_module_access(
    'd9200000-0000-4000-8000-000000000001'
  )$$,
  $$values (false, false)$$,
  'missing private authority fails closed'
);
select is((
  select pg_catalog.count(*) from public.get_clients(
    'd9200000-0000-4000-8000-000000000001'
  )
), 1::bigint,
  'missing Service Delivery authority still permits Client Core access'
);

reset role;
select * from finish();
rollback;

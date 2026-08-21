begin;
create extension if not exists pgtap;
select no_plan();

select has_table(
  'public', 'organization_direct_mail_entitlements',
  'private Direct Mail entitlement authority exists'
);
select col_is_pk(
  'public', 'organization_direct_mail_entitlements', 'organization_id',
  'each Organization has at most one Direct Mail entitlement'
);
select table_privs_are(
  'public', 'organization_direct_mail_entitlements', 'authenticated',
  array[]::text[], 'authenticated cannot inspect or provision Direct Mail'
);
select table_privs_are(
  'public', 'organization_direct_mail_entitlements', 'service_role',
  array[]::text[], 'service role cannot inspect or provision Direct Mail'
);
select function_privs_are(
  'public', 'has_selected_direct_mail_access', array['uuid'],
  'authenticated', array['EXECUTE'],
  'authenticated receives only the selected-Organization access predicate'
);
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.require_selected_direct_mail_access(uuid)', 'EXECUTE'
), 'authenticated cannot invoke the internal enforcement helper directly');
select is(
  pg_catalog.pg_get_function_result(
    'public.get_selected_organization_module_access(uuid)'::regprocedure
  ),
  'TABLE(client_operations_enabled boolean, direct_mail_enabled boolean)',
  'module access projection is exact, boolean-only, and identifier-free'
);
select ok(
  pg_catalog.pg_get_functiondef(
    'public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure
  ) like '%require_selected_direct_mail_access(org_id)%',
  'authenticated Direct Mail mutation checks selected entitlement first'
);
select ok(
  pg_catalog.pg_get_functiondef(
    'public.get_operational_attention(uuid,integer)'::regprocedure
  ) like '%require_selected_direct_mail_read_access(p_org_id)%',
  'authenticated Direct Mail reads check selected entitlement first'
);
select results_eq(
  $$select owner.rolname
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_roles as owner on owner.oid=procedure.proowner
    where procedure.oid='public.get_clients(uuid,text,integer)'::regprocedure$$,
  $$values ('postgres'::name)$$,
  'Client Operations compatibility remains independent of Direct Mail'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values (
  'da100000-0000-4000-8000-000000000001',
  'direct-mail-owner@example.com', 'x', '{}', now(), now()
);
insert into public.organizations(id, name, status) values
  ('da200000-0000-4000-8000-000000000001', 'General Client Organization', 'active'),
  ('da200000-0000-4000-8000-000000000002', 'Provisioned Direct Mail Organization', 'active');
insert into public.organization_direct_mail_entitlements(organization_id, enabled)
values
  ('da200000-0000-4000-8000-000000000001', false),
  ('da200000-0000-4000-8000-000000000002', true);
insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('da300000-0000-4000-8000-000000000001', 'da200000-0000-4000-8000-000000000001', 'da100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('da300000-0000-4000-8000-000000000002', 'da200000-0000-4000-8000-000000000002', 'da100000-0000-4000-8000-000000000001', 'owner', 'active');
insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values (
  'da100000-0000-4000-8000-000000000001', 'Direct Mail Owner',
  'direct-mail-owner@example.com',
  'da200000-0000-4000-8000-000000000001', 'active'
);
insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, status
) values
  (
    'da400000-0000-4000-8000-000000000001',
    'da200000-0000-4000-8000-000000000001', 'Hidden Campaign',
    'North', 'Postcard', 'USD', current_date + 50, current_date + 10,
    current_date + 20, current_date + 30, current_date + 40,
    1000, 10000, 20000, 1, 30000, 'selling'
  ),
  (
    'da400000-0000-4000-8000-000000000002',
    'da200000-0000-4000-8000-000000000002', 'Visible Campaign',
    'South', 'Postcard', 'USD', current_date + 50, current_date + 10,
    current_date + 20, current_date + 30, current_date + 40,
    1000, 10000, 20000, 1, 30000, 'selling'
  );
insert into public.tasks(
  id, organization_id, title, status, priority, created_by_membership_id,
  related_entity_type, related_entity_id, origin, sensitivity
) values
  (
    'da500000-0000-4000-8000-000000000001',
    'da200000-0000-4000-8000-000000000001', 'General follow-up',
    'open', 'normal', 'da300000-0000-4000-8000-000000000001',
    null, null, 'manual', 'restricted'
  ),
  (
    'da500000-0000-4000-8000-000000000002',
    'da200000-0000-4000-8000-000000000001', 'Private campaign follow-up',
    'open', 'normal', 'da300000-0000-4000-8000-000000000001',
    'campaign', 'da400000-0000-4000-8000-000000000001',
    'manual', 'restricted'
  );

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'da100000-0000-4000-8000-000000000001', true
);
select results_eq(
  $$select * from public.get_selected_organization_module_access(
    'da200000-0000-4000-8000-000000000001'
  )$$,
  $$values (true, false)$$,
  'new general Organization receives Client Operations but not Direct Mail'
);
select throws_ok(
  $$select * from public.organization_direct_mail_entitlements$$,
  '42501', null,
  'authenticated cannot inspect private entitlement rows'
);
select is(
  (select count(*) from public.campaigns), 0::bigint,
  'raw Direct Mail rows are hidden when entitlement is absent'
);
select throws_ok(
  $$select * from public.transition_campaign_status(
    'da200000-0000-4000-8000-000000000001',
    'da400000-0000-4000-8000-000000000001', 'artwork_collection'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'Direct Mail mutation RPC denies a non-entitled actor before resource access'
);
select is(
  (select count(*) from public.get_clients(
    'da200000-0000-4000-8000-000000000001', 'active', 100
  )), 0::bigint,
  'Client Operations remains usable without Direct Mail'
);
select results_eq(
  $$select task_id from public.get_tasks(
    'da200000-0000-4000-8000-000000000001', 'active', 100
  ) order by task_id$$,
  $$values ('da500000-0000-4000-8000-000000000001'::uuid)$$,
  'general tasks remain visible while Direct Mail tasks stay hidden'
);
select throws_ok(
  $$select * from public.get_selected_organization_module_access(
    'da200000-0000-4000-8000-000000000002'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'membership in a non-selected entitled Organization grants no authority'
);

reset role;
update public.profiles
set active_organization_id='da200000-0000-4000-8000-000000000002'
where id='da100000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'da100000-0000-4000-8000-000000000001', true
);
select results_eq(
  $$select * from public.get_selected_organization_module_access(
    'da200000-0000-4000-8000-000000000002'
  )$$,
  $$values (true, true)$$,
  'switching to the explicitly provisioned Organization enables Direct Mail'
);
select results_eq(
  $$select id from public.campaigns order by id$$,
  $$values ('da400000-0000-4000-8000-000000000002'::uuid)$$,
  'entitled selected Organization can read only its Direct Mail rows'
);
select results_eq(
  $$select authoritative_campaign_id, status
    from public.transition_campaign_status(
      'da200000-0000-4000-8000-000000000002',
      'da400000-0000-4000-8000-000000000002', 'artwork_collection'
    )$$,
  $$values (
    'da400000-0000-4000-8000-000000000002'::uuid,
    'artwork_collection'::public.campaign_status
  )$$,
  'entitled Direct Mail mutation remains operational'
);

reset role;
select * from finish();
rollback;

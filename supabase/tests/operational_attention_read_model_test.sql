begin;
create extension if not exists pgtap;
select plan(98);

-- Exact public contract, execution boundary, and non-persistence inventory.
select has_function(
  'public', 'get_operational_attention', array['uuid', 'integer'],
  'operational attention RPC exists with one organization/limit overload'
);
select is(
  pg_catalog.pg_get_function_arguments(
    'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'p_org_id uuid, p_limit integer DEFAULT 100',
  'RPC signature exposes only trusted organization and bounded limit inputs'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'TABLE(attention_key text, condition_code text, kind text, severity text, queue_scope text, subject_type text, subject_id uuid, campaign_id uuid, display_title text, display_detail text, due_on date, due_at timestamp with time zone, days_until_due integer, action_code text, can_act boolean)',
  'RPC returned row schema, order, and types are exact'
);
select is_definer(
  'public', 'get_operational_attention', array['uuid', 'integer'],
  'RPC is SECURITY DEFINER'
);
select is(
  (
    select pg_catalog.pg_get_userbyid(procedure.proowner)
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'postgres',
  'RPC owner is postgres'
);
select is(
  (
    select procedure.proconfig
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  array['search_path=""']::text[],
  'RPC has an empty search path'
);
select is(
  (
    select procedure.provolatile
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  's'::"char",
  'RPC is STABLE'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname = 'get_operational_attention'
  ),
  1::bigint,
  'RPC has exactly one overload'
);
select ok(
  not exists (
    select 1
    from pg_catalog.pg_proc as procedure
    cross join lateral pg_catalog.aclexplode(
      coalesce(
        procedure.proacl,
        pg_catalog.acldefault('f', procedure.proowner)
      )
    ) as privilege
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
      and privilege.grantee = 0
      and privilege.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute the RPC'
);
select function_privs_are(
  'public', 'get_operational_attention', array['uuid', 'integer'],
  'anon', array[]::text[], 'anon cannot execute the RPC'
);
select function_privs_are(
  'public', 'get_operational_attention', array['uuid', 'integer'],
  'authenticated', array['EXECUTE'],
  'authenticated alone can execute the RPC'
);
select function_privs_are(
  'public', 'get_operational_attention', array['uuid', 'integer'],
  'service_role', array[]::text[], 'service role cannot execute the RPC'
);
select ok(
  (
    select procedure.prosrc !~* '\m(insert|update|delete|merge|truncate)\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'RPC source contains no data mutation statement'
);
select ok(
  (
    select procedure.prosrc !~* '\mexecute\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'RPC contains no dynamic SQL'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc,
      'public.calculate_placement_financial_clearance'
    ) > 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'RPC reuses the accepted placement financial calculator'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc,
      'public.calculate_campaign_production_readiness'
    ) > 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'RPC reuses the accepted campaign production-readiness calculator'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc,
      '(v_statement_at at time zone v_organization_timezone)::date'
    ) > 0
      and procedure.prosrc !~* '\mcurrent_date\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'organization today is derived exactly from the stable instant and authoritative timezone'
);
select is(
  (
    select (
      pg_catalog.length(procedure.prosrc)
      - pg_catalog.length(
        pg_catalog.replace(procedure.prosrc, 'statement_timestamp', '')
      )
    ) / pg_catalog.length('statement_timestamp')
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  1,
  'one statement-stable timestamp is captured exactly once'
);
select ok(
  pg_catalog.pg_get_function_arguments(
    'public.get_operational_attention(uuid,integer)'::regprocedure
  ) !~* '(role|membership|assignee|actor|financial)',
  'RPC accepts no browser-supplied authority or financial visibility facts'
);
select ok(
  pg_catalog.pg_get_function_result(
    'public.get_operational_attention(uuid,integer)'::regprocedure
  ) !~* '(organization_id|membership_id|assignee_id|actor_id|opportunity_id|receipt_id|allocation_id|waiver_id|amount|storage|url)',
  'RPC schema excludes internal identities, financial evidence, amounts, Storage, and URLs'
);
select is(
  (
    select pg_catalog.array_agg(
      relation.relname order by relation.relname::text collate "C"
    )
    from pg_catalog.pg_class as relation
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = relation.relnamespace
    where namespace.nspname = 'public'
      and relation.relkind in ('r', 'p', 'v', 'm')
      and relation.relname ~* '(attention|alert|notification)'
  ),
  array[
    'client_action_notification_operations'::name,
    'client_action_notification_receipt_events'::name,
    'client_action_notification_receipts'::name
  ],
  'attention remains derived; only bounded notification receipt and operation evidence persists'
);
select policies_are(
  'storage', 'objects', array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory remains exactly unchanged'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_policies
    where schemaname = 'storage'
  ),
  1::bigint,
  'Storage retains exactly one policy'
);
select has_index(
  'public', 'campaigns', 'operational_attention_active_campaigns_idx',
  'active Campaign bound has a focused partial covering index'
);
select has_index(
  'public', 'placements', 'operational_attention_active_placements_idx',
  'active Placement bound has a focused partial covering index'
);

-- Trusted role, selected workspace, and active-work fixtures.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
)
select
  ('f1000000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'f1-user-' || n || '@example.com',
  'x', '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
from pg_catalog.generate_series(1, 13) as n;

insert into public.organizations(
  id, name, default_currency, timezone, status
) values
  (
    'f1100000-0000-0000-0000-000000000001',
    'F1 Primary', 'USD', 'America/New_York', 'active'
  ),
  (
    'f1100000-0000-0000-0000-000000000002',
    'F1 Foreign', 'USD', 'America/New_York', 'active'
  ),
  (
    'f1100000-0000-0000-0000-000000000003',
    'F1 Inactive', 'USD', 'America/New_York', 'archived'
  );

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('f1200000-0000-0000-0000-000000000001', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('f1200000-0000-0000-0000-000000000002', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('f1200000-0000-0000-0000-000000000003', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000003', 'finance', 'active'),
  ('f1200000-0000-0000-0000-000000000004', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000004', 'sales_manager', 'active'),
  ('f1200000-0000-0000-0000-000000000005', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000005', 'designer', 'active'),
  ('f1200000-0000-0000-0000-000000000006', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000006', 'salesperson', 'active'),
  ('f1200000-0000-0000-0000-000000000007', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000007', 'salesperson', 'active'),
  ('f1200000-0000-0000-0000-000000000008', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000008', 'advertiser', 'active'),
  ('f1200000-0000-0000-0000-000000000009', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000009', 'owner', 'archived'),
  ('f1200000-0000-0000-0000-000000000010', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000010', 'owner', 'active'),
  ('f1200000-0000-0000-0000-000000000011', 'f1100000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000011', 'owner', 'active'),
  ('f1200000-0000-0000-0000-000000000012', 'f1100000-0000-0000-0000-000000000003', 'f1000000-0000-0000-0000-000000000012', 'owner', 'active'),
  ('f1200000-0000-0000-0000-000000000013', 'f1100000-0000-0000-0000-000000000002', 'f1000000-0000-0000-0000-000000000013', 'owner', 'active');

insert into public.profiles(
  id, normalized_email, active_organization_id, status
)
select
  ('f1000000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'f1-user-' || n || '@example.com',
  case
    when n = 11 then 'f1100000-0000-0000-0000-000000000002'::uuid
    when n = 12 then 'f1100000-0000-0000-0000-000000000003'::uuid
    when n = 13 then 'f1100000-0000-0000-0000-000000000002'::uuid
    else 'f1100000-0000-0000-0000-000000000001'::uuid
  end,
  case when n = 10 then 'archived'::public.record_status
    else 'active'::public.record_status end
from pg_catalog.generate_series(1, 13) as n;

insert into public.advertisers(
  id, organization_id, name, normalized_name, category, status
) values (
  'f1300000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'F1 Advertiser', 'f1 advertiser', 'Retail', 'active'
);

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, category_exclusivity_enabled, status
)
select
  fixture.id,
  'f1100000-0000-0000-0000-000000000001'::uuid,
  fixture.name,
  'North', 'Postcard', 'USD',
  today.local_today + fixture.publication_delta,
  today.local_today + fixture.sales_delta,
  today.local_today + fixture.artwork_delta,
  today.local_today + fixture.proof_delta,
  today.local_today + fixture.print_delta,
  1000, 10000, 20000, 1, 1000, false,
  fixture.status::public.campaign_status
from (
  values
    ('f1400000-0000-0000-0000-000000000001'::uuid, 'F1 Placement', 3, -5, 0, 1, 2, 'selling'),
    ('f1400000-0000-0000-0000-000000000002'::uuid, 'F1 Sales', 4, 0, 1, 2, 3, 'selling'),
    ('f1400000-0000-0000-0000-000000000003'::uuid, 'F1 Proofing Blocked', 4, -4, -3, -2, -1, 'proofing'),
    ('f1400000-0000-0000-0000-000000000004'::uuid, 'F1 Mailing', 0, -4, -3, -2, -1, 'sent_to_printer'),
    ('f1400000-0000-0000-0000-000000000005'::uuid, 'F1 Canceled', 4, 0, 1, 2, 3, 'canceled'),
    ('f1400000-0000-0000-0000-000000000006'::uuid, 'F1 Completed', 4, 0, 1, 2, 3, 'completed')
) as fixture(
  id, name, publication_delta, sales_delta, artwork_delta,
  proof_delta, print_delta, status
)
cross join lateral (
  select (
    pg_catalog.statement_timestamp()
      at time zone 'America/New_York'
  )::date as local_today
) as today;

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values
  ('f1500000-0000-0000-0000-000000000001', 'f1100000-0000-0000-0000-000000000001', 'f1400000-0000-0000-0000-000000000001', 'Slot 1', 'Front', 'reserved', 1000, 'USD'),
  ('f1500000-0000-0000-0000-000000000002', 'f1100000-0000-0000-0000-000000000001', 'f1400000-0000-0000-0000-000000000002', 'Slot 1', 'Front', 'available', 1000, 'USD'),
  ('f1500000-0000-0000-0000-000000000005', 'f1100000-0000-0000-0000-000000000001', 'f1400000-0000-0000-0000-000000000005', 'Slot 1', 'Front', 'available', 1000, 'USD'),
  ('f1500000-0000-0000-0000-000000000006', 'f1100000-0000-0000-0000-000000000001', 'f1400000-0000-0000-0000-000000000006', 'Slot 1', 'Front', 'available', 1000, 'USD');

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage, estimated_value_cents
) values (
  'f1600000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1300000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  'f1200000-0000-0000-0000-000000000006',
  'reserved', 1000
);

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
) values (
  'f1700000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  'f1500000-0000-0000-0000-000000000001',
  'f1300000-0000-0000-0000-000000000001',
  'f1600000-0000-0000-0000-000000000001',
  'f1200000-0000-0000-0000-000000000006',
  'reserved', 1000, 'USD', 'Retail', 'not_requested'
);

-- Authentication and selected-workspace denial behavior.
set local role authenticated;
reset "request.jwt.claim.sub";
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001')$$,
  '28000', null, 'unauthenticated caller is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000009', true
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001')$$,
  '42501', null, 'inactive Membership is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000010', true
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001')$$,
  '42501', null, 'inactive Profile is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000011', true
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001')$$,
  '42501', null, 'wrong selected active Organization is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000012', true
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000003')$$,
  '42501', null, 'inactive Organization is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000013', true
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001')$$,
  '42501', null, 'foreign Organization is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000008', true
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001')$$,
  '42501', null, 'Advertiser is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001', 0)$$,
  '22023', null, 'limit zero is rejected'
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001', 201)$$,
  '22023', null, 'limit 201 is rejected'
);
select throws_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001', null)$$,
  '22023', null, 'null limit is rejected'
);
reset role;

-- Baseline role projection and coarse financial disclosure.
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'financial_requirement_missing'
      and subject_id = 'f1700000-0000-0000-0000-000000000001'
  ),
  1::bigint,
  'Owner receives precise missing-requirement attention'
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'placement_confirmation_required'
  ),
  0::bigint,
  'confirmation attention is suppressed while finance blocks confirmation'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000002', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'financial_requirement_missing'
  ),
  1::bigint,
  'Administrator receives precise financial attention'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000003', true
);
select results_eq(
  $$
    select condition_code || '|' || queue_scope || '|' || can_act
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
  $$,
  array['financial_requirement_missing|organization|true']::text[],
  'Finance receives only exact relevant financial attention'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000004', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code like 'financial_%'
  ),
  0::bigint,
  'Sales Manager receives no exact placement financial row'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000005', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code like 'financial_%'
  ),
  0::bigint,
  'Designer receives no exact placement financial row'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000006', true
);
select results_eq(
  $$
    select condition_code || '|' || queue_scope || '|' || display_title
      || '|' || display_detail || '|' || can_act
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where kind = 'financial'
  $$,
  array[
    'financial_resolve|personal|Payment coordination required|Payment action is required before this reservation can progress.|false'
  ]::text[],
  'assigned Salesperson receives one fixed coarse Placement condition'
);
select ok(
  not exists (
    select 1
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where display_title ~* '(amount|receipt|clearance|allocation|waiver|reversal|conflict|partial)'
      or display_detail ~* '(amount|receipt|clearance|allocation|waiver|reversal|conflict|partial)'
  ),
  'assigned Salesperson coarse text reveals no hidden financial subtype'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000007', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_type = 'placement'
  ),
  0::bigint,
  'unassigned Salesperson receives no Placement-derived personal row'
);
reset role;

-- Date conditions use authoritative organization today and exclude terminal work.
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select condition_code || '|' || days_until_due
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code in (
      'sales_inventory_due_today',
      'artwork_request_due_today',
      'campaign_mailing_record_due_today'
    )
    order by condition_code collate "C"
  $$,
  array[
    'artwork_request_due_today|0',
    'campaign_mailing_record_due_today|0',
    'sales_inventory_due_today|0'
  ]::text[],
  'Campaign date conditions emit on authoritative organization today'
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id in (
      'f1400000-0000-0000-0000-000000000005',
      'f1400000-0000-0000-0000-000000000006'
    )
  ),
  0::bigint,
  'canceled and completed Campaigns emit no active attention'
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where severity = 'upcoming'
  ),
  0::bigint,
  'F1 emits no upcoming attention rows'
);
reset role;

savepoint mailing_boundaries;
update public.campaigns
set publication_date = (
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date - 1
where id = 'f1400000-0000-0000-0000-000000000004';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000004'
  ),
  'campaign_mailing_record_overdue',
  'sent-to-printer Campaign past publication date emits mailing overdue'
);
reset role;
set local session_replication_role = replica;
update public.campaigns set status = 'mailed_or_published'
where id = 'f1400000-0000-0000-0000-000000000004';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000004'
  ),
  0::bigint,
  'mailed_or_published emits no automatic completion attention'
);
reset role;
rollback to mailing_boundaries;

savepoint date_boundaries;
update public.campaigns
set sales_deadline = (
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date + 1
where id = 'f1400000-0000-0000-0000-000000000002';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code like 'sales_inventory_%'
  ),
  0::bigint,
  'date one day in the future emits neither overdue nor due-today attention'
);
reset role;
update public.campaigns
set sales_deadline = (
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date - 1
where id = 'f1400000-0000-0000-0000-000000000002';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select condition_code, days_until_due
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000002'
  $$,
  $$values ('sales_inventory_overdue'::text, -1::integer)$$,
  'one day overdue emits the overdue condition'
);
reset role;
rollback to date_boundaries;

savepoint utc_midnight_boundary;
update public.organizations set timezone = 'Pacific/Kiritimati'
where id = 'f1100000-0000-0000-0000-000000000001';
update public.campaigns
set sales_deadline = (
  pg_catalog.statement_timestamp() at time zone 'Pacific/Kiritimati'
)::date
where id = 'f1400000-0000-0000-0000-000000000002';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000002'
      and kind = 'sales'
  ),
  'sales_inventory_due_today',
  'organization timezone controls today across the UTC-midnight boundary'
);
reset role;
rollback to utc_midnight_boundary;

savepoint invalid_timezone;
update public.organizations set timezone = 'Not/A-Timezone'
where id = 'f1100000-0000-0000-0000-000000000001';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select condition_code || '|' || severity || '|' || subject_type
      || '|' || action_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'organization_timezone_invalid'
  $$,
  array[
    'organization_timezone_invalid|critical|organization_configuration|system_investigate'
  ]::text[],
  'invalid timezone gives Owner exactly one critical configuration item'
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where due_on is not null or days_until_due is not null
  ),
  0::bigint,
  'invalid timezone suppresses date-relative attention'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000002', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'organization_timezone_invalid'
  ),
  1::bigint,
  'invalid timezone gives Administrator exactly one configuration item'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000004', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'organization_timezone_invalid'
  ),
  0::bigint,
  'invalid timezone internals are hidden from Sales Manager'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000006', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'organization_timezone_invalid'
  ),
  0::bigint,
  'invalid timezone internals are hidden from Salesperson'
);
reset role;
rollback to invalid_timezone;

-- Exact financial leaf conditions and coarse cardinality resistance.
savepoint financial_conditions;
set local session_replication_role = replica;
insert into public.placement_payment_requirements(
  id, organization_id, placement_id, advertiser_id, campaign_id,
  required_amount_cents, currency, requirement_basis,
  created_by_membership_id
) values (
  'f1800000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'f1300000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  1000, 'USD', 'full_sale_price',
  'f1200000-0000-0000-0000-000000000003'
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000003', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
  ),
  'financial_payment_unsatisfied',
  'unsatisfied requirement emits the exact payment condition'
);
reset role;

set local session_replication_role = replica;
insert into public.payment_receipts(
  id, organization_id, advertiser_id, gross_amount_cents, currency,
  received_at, payment_method, recorded_by_membership_id
) values
  ('f1810000-0000-0000-0000-000000000001', 'f1100000-0000-0000-0000-000000000001', 'f1300000-0000-0000-0000-000000000001', 1000, 'USD', pg_catalog.statement_timestamp() - interval '1 hour', 'ach', 'f1200000-0000-0000-0000-000000000003'),
  ('f1810000-0000-0000-0000-000000000002', 'f1100000-0000-0000-0000-000000000001', 'f1300000-0000-0000-0000-000000000001', 1000, 'USD', pg_catalog.statement_timestamp() - interval '2 hours', 'check', 'f1200000-0000-0000-0000-000000000003'),
  ('f1810000-0000-0000-0000-000000000003', 'f1100000-0000-0000-0000-000000000001', 'f1300000-0000-0000-0000-000000000001', 1000, 'USD', pg_catalog.statement_timestamp() - interval '3 hours', 'cash', 'f1200000-0000-0000-0000-000000000003');
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000003', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
  ),
  'financial_receipt_clearance_required',
  'relevant uncleared receipt emits the exact clearance condition'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000006', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'financial_resolve'
      and subject_id = 'f1700000-0000-0000-0000-000000000001'
  ),
  1::bigint,
  'three hidden receipts still produce one salesperson coarse row'
);
reset role;

set local session_replication_role = replica;
insert into public.payment_receipt_clearances(
  id, organization_id, receipt_id, cleared_by_membership_id, cleared_at
) values
  ('f1820000-0000-0000-0000-000000000001', 'f1100000-0000-0000-0000-000000000001', 'f1810000-0000-0000-0000-000000000001', 'f1200000-0000-0000-0000-000000000003', pg_catalog.statement_timestamp()),
  ('f1820000-0000-0000-0000-000000000002', 'f1100000-0000-0000-0000-000000000001', 'f1810000-0000-0000-0000-000000000002', 'f1200000-0000-0000-0000-000000000003', pg_catalog.statement_timestamp()),
  ('f1820000-0000-0000-0000-000000000003', 'f1100000-0000-0000-0000-000000000001', 'f1810000-0000-0000-0000-000000000003', 'f1200000-0000-0000-0000-000000000003', pg_catalog.statement_timestamp());
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000003', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
  ),
  'financial_receipt_allocation_required',
  'cleared unallocated funds emit the exact allocation condition'
);
reset role;

set local session_replication_role = replica;
update public.placement_payment_requirements
set required_amount_cents = 999
where id = 'f1800000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000003', true
);
select results_eq(
  $$
    select condition_code, severity, can_act
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
  $$,
  $$values ('financial_evidence_conflict'::text, 'critical'::text, false)$$,
  'financial evidence conflict is exact, critical, and non-action-authorizing'
);
reset role;
rollback to financial_conditions;

-- Satisfied authoritative finance enables controlled confirmation.
savepoint confirmation_ready;
set local session_replication_role = replica;
insert into public.placement_payment_requirements(
  id, organization_id, placement_id, advertiser_id, campaign_id,
  required_amount_cents, currency, requirement_basis,
  created_by_membership_id
) values (
  'f1800000-0000-0000-0000-000000000010',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'f1300000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  1000, 'USD', 'full_sale_price',
  'f1200000-0000-0000-0000-000000000003'
);
insert into public.placement_payment_waivers(
  id, organization_id, payment_requirement_id, placement_id,
  advertiser_id, waiving_membership_id, reason
) values (
  'f1830000-0000-0000-0000-000000000010',
  'f1100000-0000-0000-0000-000000000001',
  'f1800000-0000-0000-0000-000000000010',
  'f1700000-0000-0000-0000-000000000001',
  'f1300000-0000-0000-0000-000000000001',
  'f1200000-0000-0000-0000-000000000001',
  'Approved F1 waiver'
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'placement_confirmation_required'
      and subject_id = 'f1700000-0000-0000-0000-000000000001'
  ),
  1::bigint,
  'Owner receives confirmation only after financial readiness is satisfied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000004', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'placement_confirmation_required'
  ),
  1::bigint,
  'Sales Manager receives organization confirmation handoff'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000006', true
);
select results_eq(
  $$
    select condition_code, queue_scope, can_act
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'placement_confirmation_required'
  $$,
  $$values ('placement_confirmation_required'::text, 'personal'::text, true)$$,
  'assigned Salesperson receives actionable personal confirmation handoff'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000007', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'placement_confirmation_required'
  ),
  0::bigint,
  'unassigned Salesperson receives no confirmation handoff'
);
reset role;
rollback to confirmation_ready;

-- Artwork date-relative conditions use one instant and immediate evidence.
savepoint artwork_request_overdue;
update public.campaigns
set artwork_deadline = (
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date - 1
where id = 'f1400000-0000-0000-0000-000000000001';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select condition_code, days_until_due
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  $$,
  $$values ('artwork_request_overdue'::text, -1::integer)$$,
  'artwork request overdue is derived from Campaign artwork date'
);
reset role;
rollback to artwork_request_overdue;

savepoint artwork_package_deadlines;
set local session_replication_role = replica;
update public.placements set artwork_status = 'requested'
where id = 'f1700000-0000-0000-0000-000000000001';
insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
) values (
  'f1900000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'F1 asset', 1,
  ((pg_catalog.statement_timestamp() at time zone 'America/New_York')::date
    + time '23:59:00') at time zone 'America/New_York',
  'f1200000-0000-0000-0000-000000000001'
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  ),
  'artwork_submission_due_today',
  'future local-today package timestamp emits submission due today'
);
reset role;

update public.artwork_packages
set due_at = pg_catalog.statement_timestamp() - interval '1 second'
where id = 'f1900000-0000-0000-0000-000000000001';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  ),
  'artwork_submission_overdue',
  'package timestamp before the stable instant emits submission overdue'
);
reset role;

set local session_replication_role = replica;
update public.placements set artwork_status = 'revision_required'
where id = 'f1700000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  ),
  'artwork_revision_overdue',
  'revision-required Placement uses the authoritative package timestamp'
);
reset role;

update public.artwork_packages
set due_at = ((
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date + time '23:59:00') at time zone 'America/New_York'
where id = 'f1900000-0000-0000-0000-000000000001';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  ),
  'artwork_revision_due_today',
  'future local-today revision timestamp emits due today'
);
reset role;

set local session_replication_role = replica;
insert into public.artwork_asset_intakes(
  id, organization_id, placement_id, artwork_package_id,
  created_by_membership_id, status, asset_role, original_filename,
  expected_mime_type, expected_byte_size, storage_object_path,
  uploaded_mime_type, uploaded_byte_size, uploaded_at
) values (
  'f1910000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'f1900000-0000-0000-0000-000000000001',
  'f1200000-0000-0000-0000-000000000006',
  'uploaded', 'final_artwork', 'f1.png', 'image/png', 100,
  'organizations/f1100000-0000-0000-0000-000000000001/artwork-intakes/f1910000-0000-0000-0000-000000000001',
  'image/png', 100, pg_catalog.statement_timestamp()
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000006', true
);
select results_eq(
  $$
    select condition_code, queue_scope, action_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  $$,
  $$values (
    'artwork_uploaded_intake_waiting'::text,
    'personal'::text,
    'artwork_version_record'::text
  )$$,
  'uploaded intake replaces deadline noise with one personal handoff'
);
reset role;
rollback to artwork_package_deadlines;

savepoint artwork_review_release;
set local session_replication_role = replica;
update public.placements set artwork_status = 'received'
where id = 'f1700000-0000-0000-0000-000000000001';
insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
) values (
  'f1900000-0000-0000-0000-000000000010',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'F1 asset', 1, pg_catalog.statement_timestamp() + interval '1 day',
  'f1200000-0000-0000-0000-000000000001'
);
insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
) values (
  'f1920000-0000-0000-0000-000000000010',
  'f1100000-0000-0000-0000-000000000001',
  'f1900000-0000-0000-0000-000000000010',
  1, 'designer_created',
  'f1200000-0000-0000-0000-000000000005'
);
update public.artwork_packages
set current_version_id = 'f1920000-0000-0000-0000-000000000010'
where id = 'f1900000-0000-0000-0000-000000000010';
insert into public.artwork_assets(
  id, organization_id, artwork_version_id, asset_role,
  storage_bucket, storage_object_path, original_filename,
  mime_type, byte_size, metadata
) values (
  'f1930000-0000-0000-0000-000000000010',
  'f1100000-0000-0000-0000-000000000001',
  'f1920000-0000-0000-0000-000000000010',
  'final_artwork', 'artwork-assets', 'f1/review.png', 'review.png',
  'image/png', 100, '{}'::jsonb
);
insert into storage.objects(bucket_id, name, metadata) values (
  'artwork-assets', 'f1/review.png',
  '{"size":"100","mimetype":"image/png"}'::jsonb
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000004', true
);
select is(
  (
    select condition_code
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  ),
  'artwork_review_required',
  'Sales Manager receives authoritative artwork review coordination'
);
reset role;

set local session_replication_role = replica;
insert into public.artwork_review_decisions(
  id, organization_id, placement_id, artwork_package_id,
  artwork_version_id, reviewing_membership_id, decision
) values (
  'f1940000-0000-0000-0000-000000000010',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'f1900000-0000-0000-0000-000000000010',
  'f1920000-0000-0000-0000-000000000010',
  'f1200000-0000-0000-0000-000000000001', 'approve'
);
update public.placements set artwork_status = 'approved'
where id = 'f1700000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000005', true
);
select results_eq(
  $$
    select condition_code, action_code, can_act
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  $$,
  $$values (
    'artwork_print_release_required'::text,
    'artwork_release_for_print'::text,
    true
  )$$,
  'Designer receives actionable approved-artwork print release'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000004', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'artwork_print_release_required'
  ),
  0::bigint,
  'Sales Manager is not offered the restricted print-release action'
);
reset role;

set local session_replication_role = replica;
delete from storage.objects
where bucket_id = 'artwork-assets' and name = 'f1/review.png';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select condition_code, severity, action_code, can_act
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where subject_id = 'f1700000-0000-0000-0000-000000000001'
      and kind = 'artwork'
  $$,
  $$values (
    'artwork_evidence_conflict'::text,
    'critical'::text,
    'system_investigate'::text,
    false
  )$$,
  'missing authoritative Storage evidence becomes one critical artwork conflict'
);
reset role;
rollback to artwork_review_release;

-- Campaign production coarsening, release, package, and submission handoffs.
savepoint production_flow;
set local session_replication_role = replica;
update public.campaigns set status = 'proofing'
where id = 'f1400000-0000-0000-0000-000000000001';
update public.campaign_slots set status = 'sold'
where id = 'f1500000-0000-0000-0000-000000000001';
update public.opportunities set stage = 'won'
where id = 'f1600000-0000-0000-0000-000000000001';
update public.placements
set status = 'confirmed', artwork_status = 'print_ready'
where id = 'f1700000-0000-0000-0000-000000000001';
insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
) values (
  'f1900000-0000-0000-0000-000000000020',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'F1 final asset', 1, pg_catalog.statement_timestamp() + interval '1 day',
  'f1200000-0000-0000-0000-000000000001'
);
insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
) values (
  'f1920000-0000-0000-0000-000000000020',
  'f1100000-0000-0000-0000-000000000001',
  'f1900000-0000-0000-0000-000000000020',
  1, 'designer_created',
  'f1200000-0000-0000-0000-000000000005'
);
update public.artwork_packages
set current_version_id = 'f1920000-0000-0000-0000-000000000020'
where id = 'f1900000-0000-0000-0000-000000000020';
insert into public.artwork_assets(
  id, organization_id, artwork_version_id, asset_role,
  storage_bucket, storage_object_path, original_filename,
  mime_type, byte_size, metadata
) values (
  'f1930000-0000-0000-0000-000000000020',
  'f1100000-0000-0000-0000-000000000001',
  'f1920000-0000-0000-0000-000000000020',
  'final_artwork', 'artwork-assets', 'f1/production.png',
  'production.png', 'image/png', 100, '{}'::jsonb
);
insert into storage.objects(bucket_id, name, metadata) values (
  'artwork-assets', 'f1/production.png',
  '{"size":"100","mimetype":"image/png"}'::jsonb
);
insert into public.artwork_review_decisions(
  id, organization_id, placement_id, artwork_package_id,
  artwork_version_id, reviewing_membership_id, decision
) values (
  'f1940000-0000-0000-0000-000000000020',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'f1900000-0000-0000-0000-000000000020',
  'f1920000-0000-0000-0000-000000000020',
  'f1200000-0000-0000-0000-000000000001', 'approve'
);
insert into public.artwork_print_ready_releases(
  id, organization_id, placement_id, artwork_package_id,
  artwork_version_id, approval_review_decision_id,
  releasing_membership_id
) values (
  'f1950000-0000-0000-0000-000000000020',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'f1900000-0000-0000-0000-000000000020',
  'f1920000-0000-0000-0000-000000000020',
  'f1940000-0000-0000-0000-000000000020',
  'f1200000-0000-0000-0000-000000000005'
);
set local session_replication_role = origin;

set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000004', true
);
select results_eq(
  $$
    select condition_code, display_detail, can_act
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000001'
  $$,
  $$values (
    'campaign_production_blocked'::text,
    'Financial requirements are blocking production.'::text,
    false
  )$$,
  'Sales Manager receives one Campaign-level coarse financial blocker'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000005', true
);
select results_eq(
  $$
    select condition_code, display_detail, can_act
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000001'
  $$,
  $$values (
    'campaign_production_blocked'::text,
    'Financial requirements are blocking production.'::text,
    false
  )$$,
  'Designer receives the same one Campaign-level coarse blocker'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000001'
      and condition_code = 'campaign_production_blocked'
  ),
  0::bigint,
  'Owner generic production blocker is suppressed when exact finance leaf is visible'
);
select results_eq(
  $$
    select condition_code, severity
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000003'
  $$,
  $$values (
    'campaign_production_blocked'::text,
    'action_required'::text
  )$$,
  'composition-only proofing blocker emits one generic Campaign condition'
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000003'
      and condition_code = 'campaign_release_required'
  ),
  0::bigint,
  'blocked proofing Campaign emits no release handoff until fully ready'
);
reset role;

set local session_replication_role = replica;
insert into public.placement_payment_requirements(
  id, organization_id, placement_id, advertiser_id, campaign_id,
  required_amount_cents, currency, requirement_basis,
  created_by_membership_id
) values (
  'f1800000-0000-0000-0000-000000000020',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'f1300000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  1000, 'USD', 'full_sale_price',
  'f1200000-0000-0000-0000-000000000003'
);
insert into public.placement_payment_waivers(
  id, organization_id, payment_requirement_id, placement_id,
  advertiser_id, waiving_membership_id, reason
) values (
  'f1830000-0000-0000-0000-000000000020',
  'f1100000-0000-0000-0000-000000000001',
  'f1800000-0000-0000-0000-000000000020',
  'f1700000-0000-0000-0000-000000000001',
  'f1300000-0000-0000-0000-000000000001',
  'f1200000-0000-0000-0000-000000000001',
  'Approved production waiver'
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'campaign_release_required'
      and campaign_id = 'f1400000-0000-0000-0000-000000000001'
  ),
  1::bigint,
  'fully ready proofing Campaign emits release required'
);
reset role;

set local session_replication_role = replica;
insert into public.campaign_production_releases(
  id, organization_id, campaign_id, operation_id,
  source_status, target_status, releasing_membership_id
) values (
  'f1a00000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  'f1a10000-0000-0000-0000-000000000001',
  'proofing', 'ready_for_print',
  'f1200000-0000-0000-0000-000000000001'
);
update public.campaigns set status = 'ready_for_print'
where id = 'f1400000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000005', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'production_package_required'
      and campaign_id = 'f1400000-0000-0000-0000-000000000001'
  ),
  1::bigint,
  'valid immutable release with no package emits package required'
);
reset role;

set local session_replication_role = replica;
insert into public.campaign_production_packages(
  id, organization_id, campaign_id, campaign_production_release_id,
  operation_id, package_version, manifest_version, manifest_json,
  manifest_sha256_checksum, package_fingerprint_sha256_checksum,
  asset_count, total_asset_bytes, creating_membership_id
) values (
  'f1a20000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  'f1a00000-0000-0000-0000-000000000001',
  'f1a30000-0000-0000-0000-000000000001',
  1, 'atlas.production-manifest.v1', '{}'::jsonb,
  pg_catalog.repeat('a', 64), pg_catalog.repeat('b', 64),
  1, 100, 'f1200000-0000-0000-0000-000000000005'
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000005', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'printer_submission_required'
      and campaign_id = 'f1400000-0000-0000-0000-000000000001'
  ),
  1::bigint,
  'valid immutable package with no submission emits printer handoff'
);
reset role;

set local session_replication_role = replica;
insert into public.campaign_printer_submissions(
  id, organization_id, campaign_id, campaign_production_release_id,
  campaign_production_package_id, operation_id, source_status,
  target_status, submitting_membership_id, submission_method,
  printer_name, request_fingerprint_sha256_checksum
) values (
  'f1a40000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  'f1a00000-0000-0000-0000-000000000001',
  'f1a20000-0000-0000-0000-000000000001',
  'f1a50000-0000-0000-0000-000000000001',
  'ready_for_print', 'sent_to_printer',
  'f1200000-0000-0000-0000-000000000005',
  'email', 'F1 Printer', pg_catalog.repeat('c', 64)
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000005', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000001'
      and condition_code in (
        'campaign_release_required',
        'production_package_required',
        'printer_submission_required'
      )
  ),
  0::bigint,
  'existing release/package/submission evidence suppresses completed handoffs'
);
reset role;
rollback to production_flow;

-- Historical Phase E evidence on a canceled Campaign is history, not conflict.
savepoint canceled_history;
set local session_replication_role = replica;
insert into public.campaign_production_releases(
  id, organization_id, campaign_id, operation_id,
  source_status, target_status, releasing_membership_id
) values (
  'f1b00000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000005',
  'f1b10000-0000-0000-0000-000000000001',
  'proofing', 'ready_for_print',
  'f1200000-0000-0000-0000-000000000001'
);
insert into public.campaign_production_packages(
  id, organization_id, campaign_id, campaign_production_release_id,
  operation_id, package_version, manifest_version, manifest_json,
  manifest_sha256_checksum, package_fingerprint_sha256_checksum,
  asset_count, total_asset_bytes, creating_membership_id
) values (
  'f1b20000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000005',
  'f1b00000-0000-0000-0000-000000000001',
  'f1b30000-0000-0000-0000-000000000001',
  1, 'atlas.production-manifest.v1', '{}'::jsonb,
  pg_catalog.repeat('d', 64), pg_catalog.repeat('e', 64),
  1, 100, 'f1200000-0000-0000-0000-000000000001'
);
insert into public.campaign_printer_submissions(
  id, organization_id, campaign_id, campaign_production_release_id,
  campaign_production_package_id, operation_id, source_status,
  target_status, submitting_membership_id, submission_method,
  printer_name, request_fingerprint_sha256_checksum
) values (
  'f1b40000-0000-0000-0000-000000000001',
  'f1100000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000005',
  'f1b00000-0000-0000-0000-000000000001',
  'f1b20000-0000-0000-0000-000000000001',
  'f1b50000-0000-0000-0000-000000000001',
  'ready_for_print', 'sent_to_printer',
  'f1200000-0000-0000-0000-000000000001',
  'email', 'Historical Printer', pg_catalog.repeat('f', 64)
);
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where campaign_id = 'f1400000-0000-0000-0000-000000000005'
  ),
  0::bigint,
  'valid historical release/package/submission evidence on canceled Campaign emits nothing'
);
reset role;
rollback to canceled_history;

-- Identity, deterministic priority ordering, and bounds.
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select attention_key
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'sales_inventory_due_today'
  ),
  (
    select attention_key
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'sales_inventory_due_today'
  ),
  'attention identity is stable across repeated reads'
);
select ok(
  not exists (
    select 1
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where attention_key !~ '^oa1_[0-9a-f]{64}$'
      or attention_key like '%' || condition_code || '%'
      or attention_key like '%' || subject_id::text || '%'
  ),
  'attention identities are opaque versioned SHA-256 keys without raw identity'
);
select isnt(
  (
    select attention_key
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'sales_inventory_due_today'
  ),
  (
    select attention_key
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'campaign_mailing_record_due_today'
  ),
  'identity differs across condition and subject'
);
reset role;
savepoint organization_identity;
update public.organizations set timezone = 'Invalid/Primary'
where id = 'f1100000-0000-0000-0000-000000000001';
update public.organizations set timezone = 'Invalid/Foreign'
where id = 'f1100000-0000-0000-0000-000000000002';
create function pg_temp.f1_timezone_attention_key(
  p_user_id uuid,
  p_organization_id uuid
)
returns text
language plpgsql
as $$
declare
  v_key text;
begin
  perform pg_catalog.set_config(
    'request.jwt.claim.sub', p_user_id::text, true
  );
  select attention.attention_key into v_key
  from public.get_operational_attention(p_organization_id) as attention
  where attention.condition_code = 'organization_timezone_invalid';
  return v_key;
end
$$;
reset role;
select isnt(
  pg_temp.f1_timezone_attention_key(
    'f1000000-0000-0000-0000-000000000001',
    'f1100000-0000-0000-0000-000000000001'
  ),
  pg_temp.f1_timezone_attention_key(
    'f1000000-0000-0000-0000-000000000013',
    'f1100000-0000-0000-0000-000000000002'
  ),
  'otherwise equivalent system conditions have different identities across Organizations'
);
rollback to organization_identity;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001', 1
    )
  ),
  1::bigint,
  'limit one returns one deterministically ordered row'
);
select lives_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001')$$,
  'default limit 100 is accepted'
);
select lives_ok(
  $$select * from public.get_operational_attention(
    'f1100000-0000-0000-0000-000000000001', 200)$$,
  'maximum limit 200 is accepted'
);
select is(
  (
    select pg_catalog.jsonb_agg(pg_catalog.to_jsonb(first_read))
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001', 3
    ) as first_read
  ),
  (
    select pg_catalog.jsonb_agg(pg_catalog.to_jsonb(second_read))
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001', 3
    ) as second_read
  ),
  'deterministic truncation returns identical ordered prefixes'
);
reset role;

savepoint identity_urgency;
update public.campaigns
set sales_deadline = (
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date - 1
where id = 'f1400000-0000-0000-0000-000000000002';
create temporary table f1_identity_snapshot(attention_key text) on commit drop;
insert into f1_identity_snapshot
select attention_key
from (
  select pg_catalog.set_config(
    'request.jwt.claim.sub',
    'f1000000-0000-0000-0000-000000000001', true
  )
) as actor
cross join lateral public.get_operational_attention(
  'f1100000-0000-0000-0000-000000000001'
) as attention
where attention.condition_code = 'sales_inventory_overdue';
grant select on f1_identity_snapshot to authenticated;
update public.campaigns
set sales_deadline = (
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date - 5
where id = 'f1400000-0000-0000-0000-000000000002';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select is(
  (
    select attention_key
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code = 'sales_inventory_overdue'
  ),
  (select attention_key from f1_identity_snapshot),
  'identity remains stable as days-overdue urgency changes'
);
reset role;
rollback to identity_urgency;

savepoint ordering;
set local session_replication_role = replica;
insert into public.placement_payment_requirements(
  id, organization_id, placement_id, advertiser_id, campaign_id,
  required_amount_cents, currency, requirement_basis,
  created_by_membership_id
) values (
  'f1800000-0000-0000-0000-000000000099',
  'f1100000-0000-0000-0000-000000000001',
  'f1700000-0000-0000-0000-000000000001',
  'f1300000-0000-0000-0000-000000000001',
  'f1400000-0000-0000-0000-000000000001',
  999, 'USD', 'full_sale_price',
  'f1200000-0000-0000-0000-000000000003'
);
set local session_replication_role = origin;
update public.campaigns
set sales_deadline = (
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date - 3
where id = 'f1400000-0000-0000-0000-000000000002';
update public.campaigns
set artwork_deadline = (
  pg_catalog.statement_timestamp() at time zone 'America/New_York'
)::date - 1
where id = 'f1400000-0000-0000-0000-000000000001';
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select class
    from (
      select case
        when severity = 'critical' then 1
        when condition_code like '%_overdue' then 2
        when condition_code like '%_due_today' then 3
        else 4
      end as class
      from public.get_operational_attention(
        'f1100000-0000-0000-0000-000000000001'
      )
    ) as ordered
  $$,
  $$
    select class
    from (
      select case
        when severity = 'critical' then 1
        when condition_code like '%_overdue' then 2
        when condition_code like '%_due_today' then 3
        else 4
      end as class
      from public.get_operational_attention(
        'f1100000-0000-0000-0000-000000000001'
      )
    ) as expected
    order by class
  $$,
  'priority order is conflict, overdue, due today, then handoff'
);
select results_eq(
  $$
    select condition_code || '|' || days_until_due
    from public.get_operational_attention(
      'f1100000-0000-0000-0000-000000000001'
    )
    where condition_code in (
      'sales_inventory_overdue', 'artwork_request_overdue'
    )
  $$,
  array[
    'sales_inventory_overdue|-3',
    'artwork_request_overdue|-1'
  ]::text[],
  'overdue blockers are ordered most overdue first'
);
select ok(
  (
    select procedure.prosrc ~
      'condition_code collate pg_catalog\."C"[[:space:]]*,[[:space:]]*keyed\.subject_type collate pg_catalog\."C"[[:space:]]*,[[:space:]]*keyed\.subject_id'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_operational_attention(uuid,integer)'::regprocedure
  ),
  'deterministic ties use C-collated condition/type then stable subject identity'
);
reset role;
rollback to ordering;

rollback;

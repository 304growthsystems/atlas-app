begin;
create extension if not exists pgtap;
select no_plan();

-- Exact catalog, execution, and inventory contract.
select has_function(
  'public', 'get_campaign_production_readiness', array['uuid', 'uuid'],
  'secure campaign production-readiness advisory RPC exists'
);
select is(
  pg_catalog.pg_get_function_arguments(
    'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'p_org_id uuid, p_campaign_id uuid',
  'RPC accepts only trusted organization and campaign identifiers'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'TABLE(campaign_id uuid, campaign_status campaign_status, configured_slot_count integer, actual_slot_count bigint, eligible_placement_count bigint, artwork_ready_placement_count bigint, financially_satisfied_placement_count bigint, composition_ready boolean, artwork_ready boolean, financial_ready boolean, overall_ready boolean, evidence_conflict_detected boolean, blocker_code text, released boolean, released_at timestamp with time zone)',
  'RPC result columns, order, and types are exact'
);
select is_definer(
  'public', 'get_campaign_production_readiness', array['uuid', 'uuid'],
  'RPC is SECURITY DEFINER'
);
select is(
  (
    select pg_catalog.pg_get_userbyid(procedure.proowner)
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'postgres',
  'RPC owner is postgres'
);
select is(
  (
    select procedure.proconfig
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  array['search_path=""']::text[],
  'RPC has an empty search path'
);
select is(
  (
    select procedure.provolatile
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  's'::"char",
  'RPC is stable and read-only'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname = 'get_campaign_production_readiness'
  ),
  1::bigint,
  'RPC has exactly one overload'
);
select ok(
  not exists (
    select 1
    from pg_catalog.pg_proc as procedure
    cross join lateral pg_catalog.aclexplode(
      coalesce(procedure.proacl, pg_catalog.acldefault('f', procedure.proowner))
    ) as privilege
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
      and privilege.grantee = 0
      and privilege.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute the RPC'
);
select function_privs_are(
  'public', 'get_campaign_production_readiness', array['uuid', 'uuid'],
  'anon', array[]::text[], 'anon cannot execute the RPC'
);
select function_privs_are(
  'public', 'get_campaign_production_readiness', array['uuid', 'uuid'],
  'authenticated', array['EXECUTE'], 'authenticated alone can execute the RPC'
);
select function_privs_are(
  'public', 'get_campaign_production_readiness', array['uuid', 'uuid'],
  'service_role', array[]::text[], 'service role cannot execute the RPC'
);
select ok(
  (
    select procedure.prosrc !~* '\m(insert|update|delete|merge|truncate)\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'RPC source contains no data mutation statement'
);
select ok(
  (
    select procedure.prosrc !~* '\mexecute\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'RPC contains no dynamic SQL'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc, 'public.calculate_campaign_production_readiness'
    ) > 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'RPC reuses the accepted authoritative readiness calculator'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc, 'public.campaign_production_releases'
    ) > 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'RPC reads immutable release history internally'
);
select ok(
  pg_catalog.pg_get_function_arguments(
    'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ) !~* '(role|membership|user|blocker|ready|placement|amount|artwork)',
  'RPC accepts no caller-supplied authority or readiness facts'
);
select ok(
  pg_catalog.pg_get_function_result(
    'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ) !~* '(organization_id|production_release_id|operation_id|membership_id|placement_id|advertiser_id|amount|waiver|receipt|reversal|filename|path|reason|audit)',
  'RPC schema contains no sensitive identities, amounts, or evidence details'
);
select table_privs_are(
  'public', 'campaign_production_releases', 'authenticated', array[]::text[],
  'authenticated retains no release-evidence table privilege'
);
select table_privs_are(
  'public', 'artwork_assets', 'authenticated', array[]::text[],
  'authenticated retains no whole-table artwork asset privilege'
);
select table_privs_are(
  'public', 'placement_payment_requirements', 'authenticated',
  array[]::text[], 'financial requirement privileges remain unchanged'
);
select table_privs_are(
  'public', 'payment_receipts', 'authenticated', array[]::text[],
  'payment receipt privileges remain unchanged'
);
select policies_are(
  'public', 'campaign_production_releases', array[]::text[],
  'release evidence retains zero RLS policies'
);
select policies_are(
  'public', 'placement_payment_requirements', array[]::text[],
  'financial evidence retains zero RLS policies'
);
select policies_are(
  'storage', 'objects', array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory remains exactly unchanged'
);
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_policies where schemaname = 'public'),
  11::bigint,
  'public RLS policy inventory reflects G1B plus the Membership read cutover'
);
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_policies where schemaname = 'storage'),
  1::bigint,
  'Storage retains exactly one policy'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_class as relation
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = relation.relnamespace
    where namespace.nspname = 'public'
      and relation.relname like '%production_readiness%'
      and relation.relkind in ('r', 'p', 'v', 'm')
  ),
  0::bigint,
  'the advisory read model persists no readiness table or view'
);

-- Trusted role and workspace fixtures.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
)
select
  ('d3c20000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'd3c2-user-' || n || '@example.com',
  'x', '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
from generate_series(1, 11) as n;

insert into public.organizations(id, name, default_currency, status) values
  ('d3c21000-0000-0000-0000-000000000001', 'D3C2 Primary', 'USD', 'active'),
  ('d3c21000-0000-0000-0000-000000000002', 'D3C2 Foreign', 'USD', 'active'),
  ('d3c21000-0000-0000-0000-000000000003', 'D3C2 Inactive', 'USD', 'archived');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('d3c22000-0000-0000-0000-000000000001', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('d3c22000-0000-0000-0000-000000000002', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('d3c22000-0000-0000-0000-000000000003', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000003', 'finance', 'active'),
  ('d3c22000-0000-0000-0000-000000000004', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000004', 'sales_manager', 'active'),
  ('d3c22000-0000-0000-0000-000000000005', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000005', 'designer', 'active'),
  ('d3c22000-0000-0000-0000-000000000006', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000006', 'salesperson', 'active'),
  ('d3c22000-0000-0000-0000-000000000007', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000007', 'advertiser', 'active'),
  ('d3c22000-0000-0000-0000-000000000008', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000008', 'owner', 'archived'),
  ('d3c22000-0000-0000-0000-000000000009', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000009', 'owner', 'active'),
  ('d3c22000-0000-0000-0000-000000000010', 'd3c21000-0000-0000-0000-000000000001', 'd3c20000-0000-0000-0000-000000000010', 'owner', 'active'),
  ('d3c22000-0000-0000-0000-000000000011', 'd3c21000-0000-0000-0000-000000000003', 'd3c20000-0000-0000-0000-000000000011', 'owner', 'active');

insert into public.profiles(
  id, normalized_email, active_organization_id, status
)
select
  ('d3c20000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'd3c2-user-' || n || '@example.com',
  case
    when n = 10 then 'd3c21000-0000-0000-0000-000000000002'::uuid
    when n = 11 then 'd3c21000-0000-0000-0000-000000000003'::uuid
    else 'd3c21000-0000-0000-0000-000000000001'::uuid
  end,
  case when n = 9 then 'archived'::public.record_status
    else 'active'::public.record_status end
from generate_series(1, 11) as n;

-- One otherwise fully ready campaign.
insert into public.advertisers(
  id, organization_id, name, normalized_name, category, status
) values (
  'd3c24000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'D3C2 Dental', 'd3c2 dental', 'Dental', 'active'
);

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, category_exclusivity_enabled, status
) values
  (
    'd3c25000-0000-0000-0000-000000000001',
    'd3c21000-0000-0000-0000-000000000001',
    'D3C2 Ready Campaign', 'North', 'Postcard', 'USD',
    '2028-06-30', '2028-06-01', '2028-06-10', '2028-06-15',
    '2028-06-20', 1000, 10000, 20000, 1, 1000, true, 'proofing'
  ),
  (
    'd3c25000-0000-0000-0000-000000000002',
    'd3c21000-0000-0000-0000-000000000001',
    'D3C2 Empty Campaign', 'South', 'Postcard', 'USD',
    '2028-06-30', '2028-06-01', '2028-06-10', '2028-06-15',
    '2028-06-20', 1000, 10000, 20000, 1, 1000, true, 'proofing'
  );

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values (
  'd3c26000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c25000-0000-0000-0000-000000000001',
  'Slot 1', 'Front', 'sold', 1000, 'USD'
);

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage, estimated_value_cents
) values (
  'd3c27000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c24000-0000-0000-0000-000000000001',
  'd3c25000-0000-0000-0000-000000000001',
  'd3c22000-0000-0000-0000-000000000001', 'won', 1000
);

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
) values (
  'd3c28000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c25000-0000-0000-0000-000000000001',
  'd3c26000-0000-0000-0000-000000000001',
  'd3c24000-0000-0000-0000-000000000001',
  'd3c27000-0000-0000-0000-000000000001',
  'd3c22000-0000-0000-0000-000000000001',
  'confirmed', 1000, 'USD', 'Dental', 'print_ready'
);

insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
) values (
  'd3c29000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c28000-0000-0000-0000-000000000001',
  'One final print asset', 1, pg_catalog.now() + interval '1 day',
  'd3c22000-0000-0000-0000-000000000001'
);

insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
) values (
  'd3c2a000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c29000-0000-0000-0000-000000000001',
  1, 'designer_created', 'd3c22000-0000-0000-0000-000000000001'
);

update public.artwork_packages
set current_version_id = 'd3c2a000-0000-0000-0000-000000000001'
where id = 'd3c29000-0000-0000-0000-000000000001';

insert into public.artwork_review_decisions(
  id, organization_id, placement_id, artwork_package_id,
  artwork_version_id, reviewing_membership_id, decision
) values (
  'd3c2b000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c28000-0000-0000-0000-000000000001',
  'd3c29000-0000-0000-0000-000000000001',
  'd3c2a000-0000-0000-0000-000000000001',
  'd3c22000-0000-0000-0000-000000000001', 'approve'
);

insert into public.artwork_assets(
  id, organization_id, artwork_version_id, asset_role, storage_bucket,
  storage_object_path, original_filename, mime_type, byte_size, metadata
) values (
  'd3c2c000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c2a000-0000-0000-0000-000000000001',
  'final_artwork', 'artwork-assets', 'd3c2/final.png', 'final.png',
  'image/png', 100, '{}'::jsonb
);

insert into storage.objects(bucket_id, name, metadata) values (
  'artwork-assets', 'd3c2/final.png',
  '{"size":"100","mimetype":"image/png"}'::jsonb
);

insert into public.artwork_print_ready_releases(
  id, organization_id, placement_id, artwork_package_id,
  artwork_version_id, approval_review_decision_id,
  releasing_membership_id
) values (
  'd3c2d000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c28000-0000-0000-0000-000000000001',
  'd3c29000-0000-0000-0000-000000000001',
  'd3c2a000-0000-0000-0000-000000000001',
  'd3c2b000-0000-0000-0000-000000000001',
  'd3c22000-0000-0000-0000-000000000001'
);

insert into public.placement_payment_requirements(
  id, organization_id, placement_id, advertiser_id, campaign_id,
  required_amount_cents, currency, requirement_basis,
  created_by_membership_id
) values (
  'd3c2e000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c28000-0000-0000-0000-000000000001',
  'd3c24000-0000-0000-0000-000000000001',
  'd3c25000-0000-0000-0000-000000000001',
  1000, 'USD', 'full_sale_price',
  'd3c22000-0000-0000-0000-000000000001'
);

insert into public.placement_payment_waivers(
  id, organization_id, payment_requirement_id, placement_id,
  advertiser_id, waiving_membership_id, reason, operation_id
) values (
  'd3c2f000-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c2e000-0000-0000-0000-000000000001',
  'd3c28000-0000-0000-0000-000000000001',
  'd3c24000-0000-0000-0000-000000000001',
  'd3c22000-0000-0000-0000-000000000001',
  'Approved production waiver',
  'd3c2f100-0000-0000-0000-000000000001'
);

create function pg_temp.d3c2_projection(
  p_user_id uuid,
  p_org_id uuid,
  p_campaign_id uuid
)
returns table(
  campaign_status public.campaign_status,
  financially_satisfied_placement_count bigint,
  composition_ready boolean,
  artwork_ready boolean,
  financial_ready boolean,
  overall_ready boolean,
  evidence_conflict_detected boolean,
  blocker_code text,
  released boolean,
  released_at timestamptz
)
language plpgsql
volatile
as $$
begin
  perform pg_catalog.set_config('request.jwt.claim.sub', p_user_id::text, true);
  return query
  select
    readiness.campaign_status,
    readiness.financially_satisfied_placement_count,
    readiness.composition_ready,
    readiness.artwork_ready,
    readiness.financial_ready,
    readiness.overall_ready,
    readiness.evidence_conflict_detected,
    readiness.blocker_code,
    readiness.released,
    readiness.released_at
  from public.get_campaign_production_readiness(
    p_org_id, p_campaign_id
  ) as readiness;
end
$$;

-- Authentication and role authorization matrix.
set local role authenticated;

select results_eq(
  $$
    select actor.role_name || '|' || projected.blocker || '|' ||
      projected.overall_ready
    from (values
      ('owner', 'd3c20000-0000-0000-0000-000000000001'::uuid),
      ('administrator', 'd3c20000-0000-0000-0000-000000000002'::uuid),
      ('finance', 'd3c20000-0000-0000-0000-000000000003'::uuid),
      ('sales_manager', 'd3c20000-0000-0000-0000-000000000004'::uuid),
      ('designer', 'd3c20000-0000-0000-0000-000000000005'::uuid)
    ) as actor(role_name, user_id)
    cross join lateral pg_temp.d3c2_projection(
      actor.user_id,
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as projection
    cross join lateral (values (
      coalesce(projection.blocker_code, 'ready'),
      projection.overall_ready::text
    )) as projected(blocker, overall_ready)
    order by actor.role_name
  $$,
  array[
    'administrator|ready|true',
    'designer|ready|true',
    'finance|ready|true',
    'owner|ready|true',
    'sales_manager|ready|true'
  ]::text[],
  'Owner, Administrator, Finance, Sales Manager, and Designer may read readiness'
);

select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000006', true
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000001',
    'd3c25000-0000-0000-0000-000000000001')$$,
  '42501', null, 'Salesperson is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000007', true
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000001',
    'd3c25000-0000-0000-0000-000000000001')$$,
  '42501', null, 'Advertiser is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000008', true
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000001',
    'd3c25000-0000-0000-0000-000000000001')$$,
  '42501', null, 'inactive membership is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000009', true
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000001',
    'd3c25000-0000-0000-0000-000000000001')$$,
  '42501', null, 'inactive profile is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000010', true
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000001',
    'd3c25000-0000-0000-0000-000000000001')$$,
  '42501', null, 'wrong selected organization is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000011', true
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000003',
    'd3c25000-0000-0000-0000-000000000001')$$,
  '42501', null, 'inactive organization is denied'
);
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000002',
    'd3c25000-0000-0000-0000-000000000001')$$,
  '42501', null, 'foreign organization is denied'
);

reset "request.jwt.claim.sub";
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000001',
    'd3c25000-0000-0000-0000-000000000001')$$,
  '28000', null, 'unauthenticated caller is denied'
);

reset role;

set local role authenticated;
select results_eq(
  $$
    select role_name || '|' || coalesce(
      projection.financially_satisfied_placement_count::text, 'NULL'
    )
    from (values
      ('owner', 'd3c20000-0000-0000-0000-000000000001'::uuid),
      ('administrator', 'd3c20000-0000-0000-0000-000000000002'::uuid),
      ('finance', 'd3c20000-0000-0000-0000-000000000003'::uuid),
      ('sales_manager', 'd3c20000-0000-0000-0000-000000000004'::uuid),
      ('designer', 'd3c20000-0000-0000-0000-000000000005'::uuid)
    ) as actor(role_name, user_id)
    cross join lateral pg_temp.d3c2_projection(
      actor.user_id,
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as projection
    order by role_name
  $$,
  array[
    'administrator|1', 'designer|NULL', 'finance|1', 'owner|1',
    'sales_manager|NULL'
  ]::text[],
  'only Owner, Administrator, and Finance receive the financial satisfaction count'
);
reset role;

-- Missing and foreign campaigns are indistinguishable safe one-row results.
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select
      campaign_id::text || '|' || coalesce(campaign_status::text, 'NULL') ||
      '|' || coalesce(configured_slot_count::text, 'NULL') || '|' ||
      composition_ready || '|' || overall_ready || '|' ||
      evidence_conflict_detected || '|' || blocker_code || '|' ||
      released || '|' || coalesce(released_at::text, 'NULL')
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000099'
    )
  $$,
  array[
    'd3c25000-0000-0000-0000-000000000099|NULL|NULL|false|false|false|campaign_not_available|false|NULL'
  ]::text[],
  'missing campaign returns one non-disclosing unavailable row'
);
reset role;

-- All authorized roles retain safe composition and artwork blockers.
set local role authenticated;
select results_eq(
  $$
    select role_name || '|' || projection.blocker_code || '|' ||
      projection.evidence_conflict_detected
    from (values
      ('owner', 'd3c20000-0000-0000-0000-000000000001'::uuid),
      ('administrator', 'd3c20000-0000-0000-0000-000000000002'::uuid),
      ('finance', 'd3c20000-0000-0000-0000-000000000003'::uuid),
      ('sales_manager', 'd3c20000-0000-0000-0000-000000000004'::uuid),
      ('designer', 'd3c20000-0000-0000-0000-000000000005'::uuid)
    ) as actor(role_name, user_id)
    cross join lateral pg_temp.d3c2_projection(
      actor.user_id,
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000002'
    ) as projection
    order by role_name
  $$,
  array[
    'administrator|no_slots|false',
    'designer|no_slots|false',
    'finance|no_slots|false',
    'owner|no_slots|false',
    'sales_manager|no_slots|false'
  ]::text[],
  'composition blocker remains visible to every authorized role'
);
reset role;

savepoint artwork_incomplete_case;
set local session_replication_role = replica;
delete from public.artwork_print_ready_releases
where id = 'd3c2d000-0000-0000-0000-000000000001';
update public.placements set artwork_status = 'approved'
where id = 'd3c28000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select results_eq(
  $$
    select distinct projection.blocker_code || '|' ||
      projection.evidence_conflict_detected
    from (values
      ('d3c20000-0000-0000-0000-000000000001'::uuid),
      ('d3c20000-0000-0000-0000-000000000002'::uuid),
      ('d3c20000-0000-0000-0000-000000000003'::uuid),
      ('d3c20000-0000-0000-0000-000000000004'::uuid),
      ('d3c20000-0000-0000-0000-000000000005'::uuid)
    ) as actor(user_id)
    cross join lateral pg_temp.d3c2_projection(
      actor.user_id,
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as projection
  $$,
  array['artwork_not_ready|false']::text[],
  'artwork incomplete remains safely distinct for every authorized role'
);
reset role;
rollback to artwork_incomplete_case;

savepoint artwork_conflict_case;
set local session_replication_role = replica;
delete from storage.objects
where bucket_id = 'artwork-assets' and name = 'd3c2/final.png';
set local session_replication_role = origin;
set local role authenticated;
select results_eq(
  $$
    select distinct projection.blocker_code || '|' ||
      projection.evidence_conflict_detected
    from (values
      ('d3c20000-0000-0000-0000-000000000001'::uuid),
      ('d3c20000-0000-0000-0000-000000000002'::uuid),
      ('d3c20000-0000-0000-0000-000000000003'::uuid),
      ('d3c20000-0000-0000-0000-000000000004'::uuid),
      ('d3c20000-0000-0000-0000-000000000005'::uuid)
    ) as actor(user_id)
    cross join lateral pg_temp.d3c2_projection(
      actor.user_id,
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as projection
  $$,
  array['artwork_conflict|true']::text[],
  'visible artwork conflict and its safe conflict bit remain distinct'
);
reset role;
rollback to artwork_conflict_case;

-- Role-sensitive financial projection: identical underlying fixtures produce
-- precise codes only for Owner, Administrator, and Finance.
savepoint missing_requirement_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3c2f000-0000-0000-0000-000000000001';
delete from public.placement_payment_requirements
where id = 'd3c2e000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select results_eq(
  $$
    select role_name || '|' || projection.blocker_code || '|' ||
      projection.evidence_conflict_detected || '|' ||
      coalesce(projection.financially_satisfied_placement_count::text, 'NULL')
    from (values
      ('owner', 'd3c20000-0000-0000-0000-000000000001'::uuid),
      ('administrator', 'd3c20000-0000-0000-0000-000000000002'::uuid),
      ('finance', 'd3c20000-0000-0000-0000-000000000003'::uuid),
      ('sales_manager', 'd3c20000-0000-0000-0000-000000000004'::uuid),
      ('designer', 'd3c20000-0000-0000-0000-000000000005'::uuid)
    ) as actor(role_name, user_id)
    cross join lateral pg_temp.d3c2_projection(
      actor.user_id,
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as projection
    order by role_name
  $$,
  array[
    'administrator|financial_requirement_missing|false|0',
    'designer|financial_not_ready|false|NULL',
    'finance|financial_requirement_missing|false|0',
    'owner|financial_requirement_missing|false|0',
    'sales_manager|financial_not_ready|false|NULL'
  ]::text[],
  'missing requirement is precise only for privileged financial readers'
);
reset role;
rollback to missing_requirement_case;

savepoint unsatisfied_requirement_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3c2f000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select results_eq(
  $$
    select role_name || '|' || projection.blocker_code || '|' ||
      projection.evidence_conflict_detected || '|' ||
      coalesce(projection.financially_satisfied_placement_count::text, 'NULL')
    from (values
      ('owner', 'd3c20000-0000-0000-0000-000000000001'::uuid),
      ('administrator', 'd3c20000-0000-0000-0000-000000000002'::uuid),
      ('finance', 'd3c20000-0000-0000-0000-000000000003'::uuid),
      ('sales_manager', 'd3c20000-0000-0000-0000-000000000004'::uuid),
      ('designer', 'd3c20000-0000-0000-0000-000000000005'::uuid)
    ) as actor(role_name, user_id)
    cross join lateral pg_temp.d3c2_projection(
      actor.user_id,
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as projection
    order by role_name
  $$,
  array[
    'administrator|financial_unsatisfied|false|0',
    'designer|financial_not_ready|false|NULL',
    'finance|financial_unsatisfied|false|0',
    'owner|financial_unsatisfied|false|0',
    'sales_manager|financial_not_ready|false|NULL'
  ]::text[],
  'unsatisfied requirement is precise only for privileged financial readers'
);
reset role;
rollback to unsatisfied_requirement_case;

savepoint financial_conflict_case;
set local session_replication_role = replica;
update public.placement_payment_requirements set required_amount_cents = 999
where id = 'd3c2e000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select results_eq(
  $$
    select role_name || '|' || projection.blocker_code || '|' ||
      projection.evidence_conflict_detected || '|' ||
      coalesce(projection.financially_satisfied_placement_count::text, 'NULL')
    from (values
      ('owner', 'd3c20000-0000-0000-0000-000000000001'::uuid),
      ('administrator', 'd3c20000-0000-0000-0000-000000000002'::uuid),
      ('finance', 'd3c20000-0000-0000-0000-000000000003'::uuid),
      ('sales_manager', 'd3c20000-0000-0000-0000-000000000004'::uuid),
      ('designer', 'd3c20000-0000-0000-0000-000000000005'::uuid)
    ) as actor(role_name, user_id)
    cross join lateral pg_temp.d3c2_projection(
      actor.user_id,
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as projection
    order by role_name
  $$,
  array[
    'administrator|financial_conflict|true|0',
    'designer|financial_not_ready|false|NULL',
    'finance|financial_conflict|true|0',
    'owner|financial_conflict|true|0',
    'sales_manager|financial_not_ready|false|NULL'
  ]::text[],
  'hidden financial conflict is coarsened without a conflict-bit side channel'
);
reset role;
rollback to financial_conflict_case;

-- Repeated calls are equivalent and do not mutate any campaign, release,
-- audit, artwork, or financial state.
create temporary table d3c2_read_snapshot(snapshot jsonb) on commit drop;
insert into d3c2_read_snapshot(snapshot)
select pg_catalog.jsonb_build_object(
  'campaign_status', (
    select status from public.campaigns
    where id = 'd3c25000-0000-0000-0000-000000000001'
  ),
  'releases', (select pg_catalog.count(*) from public.campaign_production_releases),
  'audit', (select pg_catalog.count(*) from public.audit_events),
  'packages', (select pg_catalog.count(*) from public.artwork_packages),
  'versions', (select pg_catalog.count(*) from public.artwork_versions),
  'assets', (select pg_catalog.count(*) from public.artwork_assets),
  'reviews', (select pg_catalog.count(*) from public.artwork_review_decisions),
  'artwork_releases', (select pg_catalog.count(*) from public.artwork_print_ready_releases),
  'requirements', (select pg_catalog.count(*) from public.placement_payment_requirements),
  'waivers', (select pg_catalog.count(*) from public.placement_payment_waivers),
  'receipts', (select pg_catalog.count(*) from public.payment_receipts),
  'allocations', (select pg_catalog.count(*) from public.payment_allocations),
  'reversals', (select pg_catalog.count(*) from public.payment_allocation_reversals)
);

set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select is(
  (
    select pg_catalog.to_jsonb(first_call)
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as first_call
  ),
  (
    select pg_catalog.to_jsonb(second_call)
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    ) as second_call
  ),
  'repeated calls over unchanged evidence return equivalent rows'
);
select is(
  (
    select pg_catalog.count(*)
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    )
  ),
  1::bigint,
  'RPC returns exactly one row'
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    null, 'd3c25000-0000-0000-0000-000000000001')$$,
  '22023', null, 'null trusted organization is rejected'
);
select throws_ok(
  $$select * from public.get_campaign_production_readiness(
    'd3c21000-0000-0000-0000-000000000001', null)$$,
  '22023', null, 'null campaign is rejected'
);
reset role;

select is(
  (
    select pg_catalog.jsonb_build_object(
      'campaign_status', (
        select status from public.campaigns
        where id = 'd3c25000-0000-0000-0000-000000000001'
      ),
      'releases', (select pg_catalog.count(*) from public.campaign_production_releases),
      'audit', (select pg_catalog.count(*) from public.audit_events),
      'packages', (select pg_catalog.count(*) from public.artwork_packages),
      'versions', (select pg_catalog.count(*) from public.artwork_versions),
      'assets', (select pg_catalog.count(*) from public.artwork_assets),
      'reviews', (select pg_catalog.count(*) from public.artwork_review_decisions),
      'artwork_releases', (select pg_catalog.count(*) from public.artwork_print_ready_releases),
      'requirements', (select pg_catalog.count(*) from public.placement_payment_requirements),
      'waivers', (select pg_catalog.count(*) from public.placement_payment_waivers),
      'receipts', (select pg_catalog.count(*) from public.payment_receipts),
      'allocations', (select pg_catalog.count(*) from public.payment_allocations),
      'reversals', (select pg_catalog.count(*) from public.payment_allocation_reversals)
    )
  ),
  (select snapshot from d3c2_read_snapshot),
  'advisory reads create no release, audit, status, artwork, or financial mutation'
);

select ok(
  (
    select procedure.prosrc !~* '(for[[:space:]]+(update|no key update|share|key share)|pg_advisory)'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.get_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'RPC takes no release locks or advisory locks'
);

-- Historical release evidence is independent of current lifecycle status.
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select released, released_at
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    )
  $$,
  $$values (false, null::timestamptz)$$,
  'never-released campaign has no historical release timestamp'
);
reset role;

insert into public.campaign_production_releases(
  id, organization_id, campaign_id, operation_id,
  source_status, target_status, released_at, releasing_membership_id
) values (
  'd3c2f200-0000-0000-0000-000000000001',
  'd3c21000-0000-0000-0000-000000000001',
  'd3c25000-0000-0000-0000-000000000001',
  'd3c2f300-0000-0000-0000-000000000001',
  'proofing', 'ready_for_print', '2026-08-06 14:30:00+00',
  'd3c22000-0000-0000-0000-000000000001'
);
update public.campaigns set status = 'ready_for_print'
where id = 'd3c25000-0000-0000-0000-000000000001';

set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$
    select campaign_status::text || '|' || blocker_code || '|' || released ||
      '|' || released_at::text
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001'
    )
  $$,
  array['ready_for_print|wrong_campaign_status|true|2026-08-06 14:30:00+00']::text[],
  'ready_for_print reports immutable historical release evidence'
);
reset role;

set local session_replication_role = replica;
update public.campaigns set status = 'sent_to_printer'
where id = 'd3c25000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$select campaign_status, released, released_at
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001')$$,
  $$values ('sent_to_printer'::public.campaign_status, true,
    '2026-08-06 14:30:00+00'::timestamptz)$$,
  'sent_to_printer retains release history'
);
reset role;

set local session_replication_role = replica;
update public.campaigns set status = 'mailed_or_published'
where id = 'd3c25000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$select campaign_status, released, released_at
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001')$$,
  $$values ('mailed_or_published'::public.campaign_status, true,
    '2026-08-06 14:30:00+00'::timestamptz)$$,
  'mailed_or_published retains release history'
);
reset role;

set local session_replication_role = replica;
update public.campaigns set status = 'completed'
where id = 'd3c25000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$select campaign_status, released, released_at
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001')$$,
  $$values ('completed'::public.campaign_status, true,
    '2026-08-06 14:30:00+00'::timestamptz)$$,
  'completed retains release history'
);
reset role;

set local session_replication_role = replica;
update public.campaigns set status = 'canceled'
where id = 'd3c25000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claim.sub', 'd3c20000-0000-0000-0000-000000000001', true
);
select results_eq(
  $$select campaign_status, released, released_at
    from public.get_campaign_production_readiness(
      'd3c21000-0000-0000-0000-000000000001',
      'd3c25000-0000-0000-0000-000000000001')$$,
  $$values ('canceled'::public.campaign_status, true,
    '2026-08-06 14:30:00+00'::timestamptz)$$,
  'canceled retains release history without implying current readiness'
);
reset role;

select is(
  (
    select released_at
    from public.campaign_production_releases
    where id = 'd3c2f200-0000-0000-0000-000000000001'
  ),
  '2026-08-06 14:30:00+00'::timestamptz,
  'release timestamp remains the immutable historical value'
);

select * from finish();
rollback;

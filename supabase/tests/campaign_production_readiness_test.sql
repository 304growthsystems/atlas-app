begin;
create extension if not exists pgtap;
select no_plan();

-- Exact internal function catalog contract.
select has_function(
  'public',
  'calculate_campaign_production_readiness',
  array['uuid', 'uuid'],
  'authoritative campaign production-readiness function exists'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'TABLE(campaign_id uuid, campaign_status campaign_status, configured_slot_count integer, actual_slot_count bigint, eligible_placement_count bigint, artwork_ready_placement_count bigint, financially_satisfied_placement_count bigint, composition_ready boolean, artwork_ready boolean, financial_ready boolean, overall_ready boolean, evidence_conflict_detected boolean, primary_blocker text)',
  'campaign readiness result columns, order, and types are exact'
);
select is_definer(
  'public', 'calculate_campaign_production_readiness',
  array['uuid', 'uuid'],
  'Storage inspection occurs in a SECURITY DEFINER function'
);
select is(
  (
    select pg_catalog.pg_get_userbyid(procedure.proowner)
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'postgres',
  'campaign readiness owner is postgres'
);
select is(
  (
    select procedure.proconfig
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  array['search_path=""']::text[],
  'campaign readiness has an empty search path'
);
select is(
  (
    select procedure.provolatile
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  's'::"char",
  'campaign readiness is declared stable and read-only'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname = 'calculate_campaign_production_readiness'
  ),
  1::bigint,
  'campaign readiness has exactly one overload'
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
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
      and privilege.grantee = 0
      and privilege.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute campaign readiness'
);
select function_privs_are(
  'public', 'calculate_campaign_production_readiness',
  array['uuid', 'uuid'], 'anon', array[]::text[],
  'anon cannot execute campaign readiness'
);
select function_privs_are(
  'public', 'calculate_campaign_production_readiness',
  array['uuid', 'uuid'], 'authenticated', array[]::text[],
  'authenticated cannot execute campaign readiness'
);
select function_privs_are(
  'public', 'calculate_campaign_production_readiness',
  array['uuid', 'uuid'], 'service_role', array[]::text[],
  'service role cannot execute campaign readiness'
);
select ok(
  (
    select procedure.prosrc !~* '\m(insert|update|delete|merge|truncate)\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'campaign readiness definition contains no mutation statement'
);
select ok(
  (
    select procedure.prosrc !~* '\mexecute\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'campaign readiness definition contains no dynamic SQL'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc,
      'public.calculate_placement_financial_clearance'
    ) > 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'campaign readiness reuses the accepted financial calculator'
);
select ok(
  (
    select pg_catalog.strpos(procedure.prosrc, 'storage.objects') > 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
  ),
  'exact Storage objects are inspected inside the internal function'
);
select policies_are(
  'storage', 'objects', array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory remains exactly the accepted intake policy'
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
  'readiness results are not persisted in a table or view'
);

-- Accepted foundations remain in place and are not replaced by this pass.
select has_table(
  'public', 'campaign_production_releases',
  'accepted production-release evidence table remains'
);
select trigger_is(
  'public', 'campaigns', 'campaigns_require_production_release',
  'public', 'require_campaign_production_release_evidence',
  'proofing release-evidence trigger remains'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc,
      'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED'
    ) > 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure
  ),
  'generic campaign transition still denies the production-release edge'
);
select function_privs_are(
  'public', 'calculate_placement_financial_clearance',
  array['uuid', 'uuid'], 'service_role', array['EXECUTE'],
  'accepted financial calculator privilege remains unchanged'
);
select has_function(
  'public', 'release_current_artwork_version_for_print',
  array['uuid', 'uuid', 'uuid'],
  'accepted artwork print-ready release function remains'
);

-- Trusted fixtures: one fully ready campaign with one confirmed Placement,
-- exact immutable artwork/Storage evidence, and a valid full waiver.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values (
  'd3b20000-0000-0000-0000-000000000001',
  'd3b2-owner@example.com', 'x', '{}'::jsonb, now(), now()
);

insert into public.organizations(id, name, default_currency, status) values
  ('d3b21000-0000-0000-0000-000000000001', 'D3B2 Primary', 'USD', 'active'),
  ('d3b21000-0000-0000-0000-000000000002', 'D3B2 Foreign', 'USD', 'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values (
  'd3b22000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b20000-0000-0000-0000-000000000001', 'owner', 'active'
);

insert into public.profiles(
  id, normalized_email, active_organization_id, status
) values (
  'd3b20000-0000-0000-0000-000000000001',
  'd3b2-owner@example.com',
  'd3b21000-0000-0000-0000-000000000001', 'active'
);

insert into public.advertisers(
  id, organization_id, name, normalized_name, category, status
) values
  ('d3b24000-0000-0000-0000-000000000001',
   'd3b21000-0000-0000-0000-000000000001',
   'Primary Dental', 'primary dental', 'Dental', 'active'),
  ('d3b24000-0000-0000-0000-000000000002',
   'd3b21000-0000-0000-0000-000000000001',
   'Second Dental', 'second dental', ' dental ', 'active');

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, category_exclusivity_enabled, status
) values (
  'd3b25000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'D3B2 Ready Campaign', 'North', 'Postcard', 'USD',
  '2028-06-30', '2028-06-01', '2028-06-10', '2028-06-15',
  '2028-06-20', 1000, 10000, 20000, 1, 1000, true, 'proofing'
);

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values (
  'd3b26000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'Slot 1', 'Front', 'sold', 1000, 'USD'
);

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage, estimated_value_cents
) values (
  'd3b27000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001', 'won', 1000
);

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
) values (
  'd3b28000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'd3b26000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  'd3b27000-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001',
  'confirmed', 1000, 'USD', 'Dental', 'print_ready'
);

insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
) values (
  'd3b29000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b28000-0000-0000-0000-000000000001',
  'One final print asset', 1, now() + interval '1 day',
  'd3b22000-0000-0000-0000-000000000001'
);

insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
) values (
  'd3b2a000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b29000-0000-0000-0000-000000000001',
  1, 'designer_created',
  'd3b22000-0000-0000-0000-000000000001'
);

update public.artwork_packages
set current_version_id = 'd3b2a000-0000-0000-0000-000000000001'
where id = 'd3b29000-0000-0000-0000-000000000001';

insert into public.artwork_review_decisions(
  id, organization_id, placement_id, artwork_package_id,
  artwork_version_id, reviewing_membership_id, decision
) values (
  'd3b2b000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b28000-0000-0000-0000-000000000001',
  'd3b29000-0000-0000-0000-000000000001',
  'd3b2a000-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001', 'approve'
);

insert into public.artwork_assets(
  id, organization_id, artwork_version_id, asset_role, storage_bucket,
  storage_object_path, original_filename, mime_type, byte_size, metadata
) values (
  'd3b2c000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b2a000-0000-0000-0000-000000000001',
  'final_artwork', 'artwork-assets', 'd3b2/final.png', 'final.png',
  'image/png', 100, '{}'::jsonb
);

insert into storage.objects(bucket_id, name, metadata) values (
  'artwork-assets', 'd3b2/final.png',
  '{"size":"100","mimetype":"image/png"}'::jsonb
);

insert into public.artwork_print_ready_releases(
  id, organization_id, placement_id, artwork_package_id,
  artwork_version_id, approval_review_decision_id,
  releasing_membership_id
) values (
  'd3b2d000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b28000-0000-0000-0000-000000000001',
  'd3b29000-0000-0000-0000-000000000001',
  'd3b2a000-0000-0000-0000-000000000001',
  'd3b2b000-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001'
);

insert into public.placement_payment_requirements(
  id, organization_id, placement_id, advertiser_id, campaign_id,
  required_amount_cents, currency, requirement_basis,
  created_by_membership_id
) values (
  'd3b2e000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b28000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  1000, 'USD', 'full_sale_price',
  'd3b22000-0000-0000-0000-000000000001'
);

insert into public.placement_payment_waivers(
  id, organization_id, payment_requirement_id, placement_id,
  advertiser_id, waiving_membership_id, reason, operation_id
) values (
  'd3b2f000-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b2e000-0000-0000-0000-000000000001',
  'd3b28000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001',
  'Approved production waiver',
  'd3b2f100-0000-0000-0000-000000000001'
);

select results_eq(
  $$
    select
      campaign_id::text || '|' || campaign_status::text || '|' ||
      configured_slot_count || '|' || actual_slot_count || '|' ||
      eligible_placement_count || '|' || artwork_ready_placement_count ||
      '|' || financially_satisfied_placement_count || '|' ||
      composition_ready || '|' || artwork_ready || '|' || financial_ready ||
      '|' || overall_ready || '|' || evidence_conflict_detected || '|' ||
      coalesce(primary_blocker, 'NULL')
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001'
    )
  $$,
  array[
    'd3b25000-0000-0000-0000-000000000001|proofing|1|1|1|1|1|true|true|true|true|false|NULL'
  ]::text[],
  'fully valid campaign is deterministically ready'
);

select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000099')$$,
  array['CAMPAIGN_NOT_FOUND']::text[],
  'missing campaign fails safely'
);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000002',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_NOT_FOUND']::text[],
  'foreign organization is indistinguishable from missing'
);

create function pg_temp.d3b2_campaign_status_blocker(
  p_status public.campaign_status
) returns text
language plpgsql
as $$
declare v_blocker text;
begin
  update public.campaigns set status = p_status
  where id = 'd3b25000-0000-0000-0000-000000000001';
  select readiness.primary_blocker into v_blocker
  from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001'
  ) as readiness;
  return v_blocker;
end
$$;

create function pg_temp.d3b2_slot_status_blocker(
  p_status public.slot_status
) returns text
language plpgsql
as $$
declare v_blocker text;
begin
  update public.campaign_slots set status = p_status
  where id = 'd3b26000-0000-0000-0000-000000000001';
  select readiness.primary_blocker into v_blocker
  from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001'
  ) as readiness;
  return v_blocker;
end
$$;

create function pg_temp.d3b2_artwork_status_blocker(
  p_status public.artwork_status
) returns text
language plpgsql
as $$
declare v_blocker text;
begin
  update public.placements set artwork_status = p_status
  where id = 'd3b28000-0000-0000-0000-000000000001';
  select readiness.primary_blocker into v_blocker
  from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001'
  ) as readiness;
  return v_blocker;
end
$$;

create function pg_temp.d3b2_add_cleared_payment(p_amount bigint)
returns void
language plpgsql
as $$
begin
  insert into public.payment_receipts(
    id, organization_id, advertiser_id, gross_amount_cents, currency,
    received_at, payment_method, recorded_by_membership_id
  ) values (
    'd3b2f200-0000-0000-0000-000000000001',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b24000-0000-0000-0000-000000000001',
    p_amount, 'USD', now() - interval '1 minute', 'ach',
    'd3b22000-0000-0000-0000-000000000001'
  );
  insert into public.payment_allocations(
    id, organization_id, receipt_id, payment_requirement_id,
    placement_id, advertiser_id, allocated_amount_cents,
    allocated_by_membership_id, operation_id
  ) values (
    'd3b2f300-0000-0000-0000-000000000001',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b2f200-0000-0000-0000-000000000001',
    'd3b2e000-0000-0000-0000-000000000001',
    'd3b28000-0000-0000-0000-000000000001',
    'd3b24000-0000-0000-0000-000000000001',
    p_amount, 'd3b22000-0000-0000-0000-000000000001',
    'd3b2f400-0000-0000-0000-000000000001'
  );
  insert into public.payment_receipt_clearances(
    id, organization_id, receipt_id, cleared_by_membership_id, cleared_at
  ) values (
    'd3b2f500-0000-0000-0000-000000000001',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b2f200-0000-0000-0000-000000000001',
    'd3b22000-0000-0000-0000-000000000001', now()
  );
end
$$;

create function pg_temp.d3b2_add_second_ready_placement()
returns void
language plpgsql
as $$
begin
  update public.advertisers set category = 'Retail'
  where id = 'd3b24000-0000-0000-0000-000000000002';
  update public.campaigns set configured_slot_count = 2
  where id = 'd3b25000-0000-0000-0000-000000000001';
  insert into public.campaign_slots(
    id, organization_id, campaign_id, identifier, side_or_section,
    status, standard_price_cents, currency
  ) values (
    'd3b26000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001',
    'Slot 2', 'Back', 'sold', 1200, 'USD'
  );
  insert into public.opportunities(
    id, organization_id, advertiser_id, campaign_id,
    assigned_membership_id, stage, estimated_value_cents
  ) values (
    'd3b27000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b24000-0000-0000-0000-000000000002',
    'd3b25000-0000-0000-0000-000000000001',
    'd3b22000-0000-0000-0000-000000000001', 'won', 1200
  );
  insert into public.placements(
    id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
    opportunity_id, assigned_membership_id, status, sale_price_cents,
    currency, category, artwork_status
  ) values (
    'd3b28000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001',
    'd3b26000-0000-0000-0000-000000000002',
    'd3b24000-0000-0000-0000-000000000002',
    'd3b27000-0000-0000-0000-000000000002',
    'd3b22000-0000-0000-0000-000000000001',
    'confirmed', 1200, 'USD', 'Retail', 'print_ready'
  );
  insert into public.artwork_packages(
    id, organization_id, placement_id, requirement_summary,
    required_asset_count, due_at, requested_by_membership_id
  ) values (
    'd3b29000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b28000-0000-0000-0000-000000000002',
    'Second final print asset', 1, now() + interval '1 day',
    'd3b22000-0000-0000-0000-000000000001'
  );
  insert into public.artwork_versions(
    id, organization_id, artwork_package_id, version_number,
    submission_source, submitted_by_membership_id
  ) values (
    'd3b2a000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b29000-0000-0000-0000-000000000002', 1,
    'designer_created', 'd3b22000-0000-0000-0000-000000000001'
  );
  update public.artwork_packages
  set current_version_id = 'd3b2a000-0000-0000-0000-000000000002'
  where id = 'd3b29000-0000-0000-0000-000000000002';
  insert into public.artwork_review_decisions(
    id, organization_id, placement_id, artwork_package_id,
    artwork_version_id, reviewing_membership_id, decision
  ) values (
    'd3b2b000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b28000-0000-0000-0000-000000000002',
    'd3b29000-0000-0000-0000-000000000002',
    'd3b2a000-0000-0000-0000-000000000002',
    'd3b22000-0000-0000-0000-000000000001', 'approve'
  );
  insert into public.artwork_assets(
    id, organization_id, artwork_version_id, asset_role, storage_bucket,
    storage_object_path, original_filename, mime_type, byte_size, metadata
  ) values (
    'd3b2c000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b2a000-0000-0000-0000-000000000002',
    'final_artwork', 'artwork-assets', 'd3b2/final-2.png', 'final-2.png',
    'image/png', 200, '{}'::jsonb
  );
  insert into storage.objects(bucket_id, name, metadata) values (
    'artwork-assets', 'd3b2/final-2.png',
    '{"size":"200","mimetype":"image/png"}'::jsonb
  );
  insert into public.artwork_print_ready_releases(
    id, organization_id, placement_id, artwork_package_id,
    artwork_version_id, approval_review_decision_id,
    releasing_membership_id
  ) values (
    'd3b2d000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b28000-0000-0000-0000-000000000002',
    'd3b29000-0000-0000-0000-000000000002',
    'd3b2a000-0000-0000-0000-000000000002',
    'd3b2b000-0000-0000-0000-000000000002',
    'd3b22000-0000-0000-0000-000000000001'
  );
  insert into public.placement_payment_requirements(
    id, organization_id, placement_id, advertiser_id, campaign_id,
    required_amount_cents, currency, requirement_basis,
    created_by_membership_id
  ) values (
    'd3b2e000-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b28000-0000-0000-0000-000000000002',
    'd3b24000-0000-0000-0000-000000000002',
    'd3b25000-0000-0000-0000-000000000001',
    1200, 'USD', 'full_sale_price',
    'd3b22000-0000-0000-0000-000000000001'
  );
  insert into public.payment_receipts(
    id, organization_id, advertiser_id, gross_amount_cents, currency,
    received_at, payment_method, recorded_by_membership_id
  ) values (
    'd3b2f200-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b24000-0000-0000-0000-000000000002',
    1200, 'USD', now() - interval '1 minute', 'ach',
    'd3b22000-0000-0000-0000-000000000001'
  );
  insert into public.payment_allocations(
    id, organization_id, receipt_id, payment_requirement_id,
    placement_id, advertiser_id, allocated_amount_cents,
    allocated_by_membership_id, operation_id
  ) values (
    'd3b2f300-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b2f200-0000-0000-0000-000000000002',
    'd3b2e000-0000-0000-0000-000000000002',
    'd3b28000-0000-0000-0000-000000000002',
    'd3b24000-0000-0000-0000-000000000002',
    1200, 'd3b22000-0000-0000-0000-000000000001',
    'd3b2f400-0000-0000-0000-000000000002'
  );
  insert into public.payment_receipt_clearances(
    id, organization_id, receipt_id, cleared_by_membership_id, cleared_at
  ) values (
    'd3b2f500-0000-0000-0000-000000000002',
    'd3b21000-0000-0000-0000-000000000001',
    'd3b2f200-0000-0000-0000-000000000002',
    'd3b22000-0000-0000-0000-000000000001', now()
  );
end
$$;

savepoint source_status_cases;
set local session_replication_role = replica;
select results_eq(
  $$
    select pg_temp.d3b2_campaign_status_blocker(status)
    from unnest(array[
      'draft'::public.campaign_status, 'selling', 'artwork_collection',
      'ready_for_print', 'sent_to_printer', 'mailed_or_published',
      'completed', 'canceled'
    ]) as status
  $$,
  $$
    select 'CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID'::text
    from generate_series(1, 8)
  $$,
  'every non-proofing source status fails before composition inspection'
);
rollback to source_status_cases;

savepoint campaign_data_case;
update public.campaigns set mailing_quantity = 0
where id = 'd3b25000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001'
    )$$,
  array['CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID']::text[],
  'zero mailing quantity is not production ready'
);
rollback to campaign_data_case;

savepoint no_slots_case;
set local session_replication_role = replica;
delete from public.campaign_slots
where campaign_id = 'd3b25000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_NO_SLOTS']::text[],
  'campaign with no slots is blocked'
);
rollback to no_slots_case;

savepoint mismatch_case;
insert into public.campaign_slots(
  organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values (
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'Extra', 'Back', 'available', 1000, 'USD'
);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH']::text[],
  'configured and actual slot mismatch has precedence over slot state'
);
rollback to mismatch_case;

savepoint resource_case;
insert into public.campaign_slots(
  organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
)
select
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'Resource ' || fixture, 'Back', 'available', 1000, 'USD'
from generate_series(1, 500) as fixture;
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_RESOURCE_LIMIT']::text[],
  'privileged corruption beyond 500 slots fails at the resource ceiling'
);
rollback to resource_case;

savepoint slot_state_cases;
select results_eq(
  $$
    select pg_temp.d3b2_slot_status_blocker(status)
    from unnest(array[
      'available'::public.slot_status, 'held', 'reserved', 'unavailable'
    ]) as status
  $$,
  $$
    select 'CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE'::text
    from generate_series(1, 4)
  $$,
  'available, held, reserved, and unavailable slots are unsupported'
);
rollback to slot_state_cases;

savepoint house_ad_case;
update public.campaign_slots set status = 'house_ad'
where id = 'd3b26000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED']::text[],
  'House Ads receive their dedicated blocker'
);
rollback to house_ad_case;

savepoint incomplete_slot_case;
update public.placements set status = 'canceled', canceled_at = now(),
  cancellation_reason = 'history only'
where id = 'd3b28000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_SLOT_INCOMPLETE']::text[],
  'sold slot with canceled history only is incomplete'
);
rollback to incomplete_slot_case;

savepoint reserved_placement_case;
update public.placements set status = 'reserved'
where id = 'd3b28000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_SLOT_INCOMPLETE']::text[],
  'reserved Placement is not finalized composition'
);
rollback to reserved_placement_case;

savepoint held_placement_case;
update public.placements set status = 'held'
where id = 'd3b28000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_SLOT_INCOMPLETE']::text[],
  'held Placement is not finalized composition'
);
rollback to held_placement_case;

savepoint placement_conflict_case;
set local session_replication_role = replica;
drop index public.one_active_placement_per_slot;
insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage, estimated_value_cents
) values (
  'd3b27000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001', 'won', 1000
);
insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
) values (
  'd3b28000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'd3b26000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  'd3b27000-0000-0000-0000-000000000002',
  'd3b22000-0000-0000-0000-000000000001',
  'confirmed', 1000, 'USD', 'Dental', 'not_requested'
);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_PLACEMENT_CONFLICT']::text[],
  'multiple active Placements on one slot are a Placement conflict'
);
rollback to placement_conflict_case;

savepoint opportunity_stage_case;
update public.opportunities set stage = 'reserved'
where id = 'd3b27000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT']::text[],
  'linked Opportunity must be won'
);
rollback to opportunity_stage_case;

savepoint relationship_currency_case;
update public.placements set currency = 'EUR'
where id = 'd3b28000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT']::text[],
  'Placement currency must match campaign and slot'
);
rollback to relationship_currency_case;

savepoint category_case;
update public.campaigns set configured_slot_count = 2
where id = 'd3b25000-0000-0000-0000-000000000001';
insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values (
  'd3b26000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'Slot 2', 'Back', 'sold', 1000, 'USD'
);
insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage, estimated_value_cents
) values (
  'd3b27000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000002',
  'd3b25000-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001', 'won', 1000
);
insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
) values (
  'd3b28000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'd3b26000-0000-0000-0000-000000000002',
  'd3b24000-0000-0000-0000-000000000002',
  'd3b27000-0000-0000-0000-000000000002',
  'd3b22000-0000-0000-0000-000000000001',
  'confirmed', 1000, 'USD', ' dental ', 'not_requested'
);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_CATEGORY_CONFLICT']::text[],
  'category exclusivity normalizes category and rejects distinct advertisers'
);
rollback to category_case;

savepoint same_advertiser_case;
update public.campaigns set configured_slot_count = 2
where id = 'd3b25000-0000-0000-0000-000000000001';
insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values (
  'd3b26000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'Slot 2', 'Back', 'sold', 1000, 'USD'
);
insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage, estimated_value_cents
) values (
  'd3b27000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001', 'won', 1000
);
insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
) values (
  'd3b28000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b25000-0000-0000-0000-000000000001',
  'd3b26000-0000-0000-0000-000000000002',
  'd3b24000-0000-0000-0000-000000000001',
  'd3b27000-0000-0000-0000-000000000002',
  'd3b22000-0000-0000-0000-000000000001',
  'confirmed', 1000, 'USD', 'Dental', 'not_requested'
);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE']::text[],
  'same advertiser may occupy multiple slots without category conflict'
);
rollback to same_advertiser_case;

-- Artwork incomplete states remain incomplete when no contradictory release
-- evidence exists.
savepoint artwork_status_cases;
set local session_replication_role = replica;
delete from public.artwork_print_ready_releases
where placement_id = 'd3b28000-0000-0000-0000-000000000001';
select results_eq(
  $$
    select pg_temp.d3b2_artwork_status_blocker(status)
    from unnest(array[
      'not_requested'::public.artwork_status, 'requested', 'received',
      'revision_required', 'approved'
    ]) as status
  $$,
  $$
    select 'CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE'::text
    from generate_series(1, 5)
  $$,
  'unfinished artwork statuses are incomplete rather than conflicting'
);
rollback to artwork_status_cases;

savepoint print_ready_without_package;
set local session_replication_role = replica;
delete from public.artwork_packages
where id = 'd3b29000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker, evidence_conflict_detected
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values ('CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT'::text, true)$$,
  'print-ready status without a package is an evidence conflict'
);
rollback to print_ready_without_package;

savepoint no_current_version;
update public.artwork_packages set current_version_id = null
where id = 'd3b29000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT']::text[],
  'print-ready package without current version is conflicting'
);
rollback to no_current_version;

savepoint later_version_case;
insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
) values (
  'd3b2a000-0000-0000-0000-000000000002',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b29000-0000-0000-0000-000000000001', 2,
  'designer_created', 'd3b22000-0000-0000-0000-000000000001'
);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT']::text[],
  'later immutable version after release is conflicting'
);
rollback to later_version_case;

savepoint no_approval_case;
set local session_replication_role = replica;
delete from public.artwork_review_decisions
where id = 'd3b2b000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT']::text[],
  'released version without approval is conflicting'
);
rollback to no_approval_case;

savepoint wrong_decision_case;
set local session_replication_role = replica;
update public.artwork_review_decisions set decision = 'request_revision',
  notes = 'Revision'
where id = 'd3b2b000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT']::text[],
  'release approval mismatch is conflicting'
);
rollback to wrong_decision_case;

savepoint no_release_case;
set local session_replication_role = replica;
delete from public.artwork_print_ready_releases
where id = 'd3b2d000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT']::text[],
  'print-ready status without release is conflicting'
);
update public.placements set artwork_status = 'approved'
where id = 'd3b28000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE']::text[],
  'approved artwork without release is incomplete'
);
rollback to no_release_case;

savepoint missing_asset_case;
set local session_replication_role = replica;
delete from public.artwork_print_ready_releases
where id = 'd3b2d000-0000-0000-0000-000000000001';
delete from public.artwork_assets
where id = 'd3b2c000-0000-0000-0000-000000000001';
update public.placements set artwork_status = 'approved'
where id = 'd3b28000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE']::text[],
  'missing required asset before release is incomplete'
);
rollback to missing_asset_case;

savepoint missing_storage_case;
set local session_replication_role = replica;
delete from storage.objects
where bucket_id = 'artwork-assets' and name = 'd3b2/final.png';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT']::text[],
  'released asset whose exact Storage object disappeared is conflicting'
);
rollback to missing_storage_case;

savepoint wrong_storage_size_case;
update storage.objects set metadata =
  '{"size":"101","mimetype":"image/png"}'::jsonb
where bucket_id = 'artwork-assets' and name = 'd3b2/final.png';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT']::text[],
  'Storage size mismatch is conflicting'
);
rollback to wrong_storage_size_case;

savepoint wrong_storage_mime_case;
update storage.objects set metadata =
  '{"size":"100","mimetype":"image/jpeg"}'::jsonb
where bucket_id = 'artwork-assets' and name = 'd3b2/final.png';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT']::text[],
  'Storage MIME mismatch is conflicting'
);
rollback to wrong_storage_mime_case;

-- Financial classifications preserve calculator satisfaction semantics while
-- adding structural checks.
savepoint missing_requirement_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3b2f000-0000-0000-0000-000000000001';
delete from public.placement_payment_requirements
where id = 'd3b2e000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker, evidence_conflict_detected
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values ('CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING'::text, false)$$,
  'otherwise valid Placement without requirement is missing, not conflicting'
);
rollback to missing_requirement_case;

savepoint uncleared_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3b2f000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
insert into public.payment_receipts(
  id, organization_id, advertiser_id, gross_amount_cents, currency,
  received_at, payment_method, recorded_by_membership_id
) values (
  'd3b2f200-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  1000, 'USD', now() - interval '1 minute', 'ach',
  'd3b22000-0000-0000-0000-000000000001'
);
insert into public.payment_allocations(
  id, organization_id, receipt_id, payment_requirement_id,
  placement_id, advertiser_id, allocated_amount_cents,
  allocated_by_membership_id, operation_id
) values (
  'd3b2f300-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b2f200-0000-0000-0000-000000000001',
  'd3b2e000-0000-0000-0000-000000000001',
  'd3b28000-0000-0000-0000-000000000001',
  'd3b24000-0000-0000-0000-000000000001',
  1000, 'd3b22000-0000-0000-0000-000000000001',
  'd3b2f400-0000-0000-0000-000000000001'
);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED']::text[],
  'uncleared allocation does not satisfy the requirement'
);
insert into public.payment_receipt_clearances(
  id, organization_id, receipt_id, cleared_by_membership_id, cleared_at
) values (
  'd3b2f500-0000-0000-0000-000000000001',
  'd3b21000-0000-0000-0000-000000000001',
  'd3b2f200-0000-0000-0000-000000000001',
  'd3b22000-0000-0000-0000-000000000001', now()
);
select results_eq(
  $$select financial_ready, overall_ready, primary_blocker
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values (true, true, null::text)$$,
  'exact cleared satisfaction is production ready'
);
rollback to uncleared_case;

savepoint requirement_amount_case;
set local session_replication_role = replica;
update public.placement_payment_requirements set required_amount_cents = 999
where id = 'd3b2e000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker, evidence_conflict_detected
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values ('CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'::text, true)$$,
  'requirement amount mismatch is a financial conflict'
);
rollback to requirement_amount_case;

savepoint requirement_currency_case;
set local session_replication_role = replica;
update public.placement_payment_requirements set currency = 'EUR'
where id = 'd3b2e000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT']::text[],
  'requirement currency mismatch is a financial conflict'
);
rollback to requirement_currency_case;

savepoint malformed_waiver_case;
set local session_replication_role = replica;
alter table public.placement_payment_waivers
  drop constraint placement_payment_waivers_reason_check;
update public.placement_payment_waivers set reason = ' malformed '
where id = 'd3b2f000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT']::text[],
  'malformed waiver is a financial conflict'
);
rollback to malformed_waiver_case;

savepoint precedence_case;
set local session_replication_role = replica;
delete from public.artwork_print_ready_releases
where id = 'd3b2d000-0000-0000-0000-000000000001';
update public.placement_payment_requirements set currency = 'EUR'
where id = 'd3b2e000-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker, evidence_conflict_detected
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values ('CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT'::text, true)$$,
  'artwork conflict deterministically precedes financial conflict'
);
rollback to precedence_case;

savepoint combined_campaign_case;
select pg_temp.d3b2_add_second_ready_placement();
select results_eq(
  $$
    select
      actual_slot_count, eligible_placement_count,
      artwork_ready_placement_count,
      financially_satisfied_placement_count,
      composition_ready, artwork_ready, financial_ready, overall_ready,
      evidence_conflict_detected, primary_blocker
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001'
    )
  $$,
  $$values (
    2::bigint, 2::bigint, 2::bigint, 2::bigint,
    true, true, true, true, false, null::text
  )$$,
  'two Placements are ready with a waiver on one and cleared money on another'
);

savepoint combined_artwork_incomplete;
set local session_replication_role = replica;
delete from public.artwork_print_ready_releases
where id = 'd3b2d000-0000-0000-0000-000000000002';
update public.placements set artwork_status = 'approved'
where id = 'd3b28000-0000-0000-0000-000000000002';
select results_eq(
  $$select artwork_ready_placement_count, primary_blocker
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values (1::bigint, 'CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE'::text)$$,
  'one of multiple Placements can have incomplete artwork'
);
rollback to combined_artwork_incomplete;

savepoint combined_artwork_conflict;
set local session_replication_role = replica;
delete from storage.objects
where bucket_id = 'artwork-assets' and name = 'd3b2/final-2.png';
select results_eq(
  $$select artwork_ready_placement_count, evidence_conflict_detected,
      primary_blocker
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values (
    1::bigint, true,
    'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT'::text
  )$$,
  'one of multiple Placements can have an artwork evidence conflict'
);
rollback to combined_artwork_conflict;

savepoint combined_missing_requirement;
set local session_replication_role = replica;
delete from public.payment_receipt_clearances
where id = 'd3b2f500-0000-0000-0000-000000000002';
delete from public.payment_allocations
where id = 'd3b2f300-0000-0000-0000-000000000002';
delete from public.payment_receipts
where id = 'd3b2f200-0000-0000-0000-000000000002';
delete from public.placement_payment_requirements
where id = 'd3b2e000-0000-0000-0000-000000000002';
select results_eq(
  $$select financially_satisfied_placement_count, primary_blocker
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values (
    1::bigint, 'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING'::text
  )$$,
  'one of multiple Placements can lack a payment requirement'
);
rollback to combined_missing_requirement;

savepoint combined_unsatisfied;
set local session_replication_role = replica;
delete from public.payment_receipt_clearances
where id = 'd3b2f500-0000-0000-0000-000000000002';
select results_eq(
  $$select financially_satisfied_placement_count, primary_blocker
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values (1::bigint, 'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED'::text)$$,
  'one of multiple Placements can be financially unsatisfied'
);
rollback to combined_unsatisfied;

savepoint combined_financial_conflict;
set local session_replication_role = replica;
update public.placement_payment_requirements set currency = 'EUR'
where id = 'd3b2e000-0000-0000-0000-000000000002';
select results_eq(
  $$select financially_satisfied_placement_count,
      evidence_conflict_detected, primary_blocker
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values (
    1::bigint, true,
    'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'::text
  )$$,
  'one of multiple Placements can have a financial evidence conflict'
);
rollback to combined_financial_conflict;
rollback to combined_campaign_case;

savepoint partial_payment_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3b2f000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
select pg_temp.d3b2_add_cleared_payment(500);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED']::text[],
  'partial cleared payment remains unsatisfied'
);
rollback to partial_payment_case;

savepoint overpayment_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3b2f000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
select pg_temp.d3b2_add_cleared_payment(1200);
select results_eq(
  $$select financial_ready, overall_ready, primary_blocker
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values (true, true, null::text)$$,
  'structurally valid overpayment satisfies the requirement'
);
rollback to overpayment_case;

savepoint reversal_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3b2f000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
select pg_temp.d3b2_add_cleared_payment(1000);
insert into public.payment_allocation_reversals(
  organization_id, payment_allocation_id, reversal_type,
  reversal_amount_cents, reason, recorded_by_membership_id,
  effective_at, operation_id
) values (
  'd3b21000-0000-0000-0000-000000000001',
  'd3b2f300-0000-0000-0000-000000000001', 'refund', 1,
  'One cent refund', 'd3b22000-0000-0000-0000-000000000001',
  now(), 'd3b2f600-0000-0000-0000-000000000001'
);
select results_eq(
  $$select primary_blocker from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  array['CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED']::text[],
  'reversal below exact satisfaction makes finance unsatisfied'
);
rollback to reversal_case;

savepoint over_allocation_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3b2f000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
select pg_temp.d3b2_add_cleared_payment(1000);
set local session_replication_role = replica;
update public.payment_receipts set gross_amount_cents = 999
where id = 'd3b2f200-0000-0000-0000-000000000001';
select results_eq(
  $$select primary_blocker, evidence_conflict_detected
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values ('CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'::text, true)$$,
  'receipt over-allocation is a financial conflict'
);
rollback to over_allocation_case;

savepoint over_reversal_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers
where id = 'd3b2f000-0000-0000-0000-000000000001';
set local session_replication_role = origin;
select pg_temp.d3b2_add_cleared_payment(1000);
set local session_replication_role = replica;
insert into public.payment_allocation_reversals(
  organization_id, payment_allocation_id, reversal_type,
  reversal_amount_cents, reason, recorded_by_membership_id,
  effective_at, operation_id
) values (
  'd3b21000-0000-0000-0000-000000000001',
  'd3b2f300-0000-0000-0000-000000000001', 'refund', 1001,
  'Malformed over reversal',
  'd3b22000-0000-0000-0000-000000000001', now(),
  'd3b2f600-0000-0000-0000-000000000001'
);
select results_eq(
  $$select primary_blocker, evidence_conflict_detected
    from public.calculate_campaign_production_readiness(
      'd3b21000-0000-0000-0000-000000000001',
      'd3b25000-0000-0000-0000-000000000001')$$,
  $$values ('CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'::text, true)$$,
  'over-reversal is a financial conflict'
);
rollback to over_reversal_case;

-- The advisory function is repeatable for unchanged evidence and writes none
-- of the release, campaign, audit, Placement, slot, artwork, or finance tables.
create temporary table readiness_before as
select
  (select pg_catalog.count(*) from public.campaign_production_releases)
    as release_count,
  (select status from public.campaigns
    where id = 'd3b25000-0000-0000-0000-000000000001') as campaign_status,
  (select pg_catalog.count(*) from public.audit_events) as audit_count,
  (select pg_catalog.count(*) from public.placements) as placement_count,
  (select pg_catalog.count(*) from public.campaign_slots) as slot_count,
  (select pg_catalog.count(*) from public.artwork_print_ready_releases)
    as artwork_release_count,
  (select pg_catalog.count(*) from public.placement_payment_requirements)
    as requirement_count;

select results_eq(
  $$select * from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  $$select * from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  'repeated calls return equivalent results for unchanged evidence'
);
select results_eq(
  $$
    select * from readiness_before
  $$,
  $$
    select
      (select pg_catalog.count(*) from public.campaign_production_releases),
      (select status from public.campaigns
        where id = 'd3b25000-0000-0000-0000-000000000001'),
      (select pg_catalog.count(*) from public.audit_events),
      (select pg_catalog.count(*) from public.placements),
      (select pg_catalog.count(*) from public.campaign_slots),
      (select pg_catalog.count(*) from public.artwork_print_ready_releases),
      (select pg_catalog.count(*) from public.placement_payment_requirements)
  $$,
  'readiness calculation does not mutate accepted evidence'
);

set local role authenticated;
select throws_ok(
  $$select * from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  '42501', null,
  'authenticated cannot call the internal readiness dependency'
);
reset role;
set local role service_role;
select throws_ok(
  $$select * from public.calculate_campaign_production_readiness(
    'd3b21000-0000-0000-0000-000000000001',
    'd3b25000-0000-0000-0000-000000000001')$$,
  '42501', null,
  'service role cannot call the internal readiness dependency'
);
reset role;

select * from finish();
rollback;

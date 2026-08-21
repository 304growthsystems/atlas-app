begin;
create extension if not exists pgtap;
select no_plan();

-- Exact additive catalog and security contract.
select has_function(
  'public', 'is_campaign_in_protected_production_state',
  array['uuid', 'uuid'],
  'protected production-state helper exists'
);
select has_function(
  'public', 'is_campaign_release_ready_for_print',
  array['uuid', 'uuid'],
  'ready-for-print release helper exists'
);
select has_function(
  'public', 'guard_campaign_slot_production_composition', array[]::text[],
  'campaign-slot production trigger function exists'
);
select has_function(
  'public', 'guard_placement_production_composition', array[]::text[],
  'Placement production trigger function exists'
);
select has_function(
  'public', 'guard_campaign_production_artwork_evidence', array[]::text[],
  'artwork production trigger function exists'
);
select has_function(
  'public', 'guard_campaign_production_financial_evidence', array[]::text[],
  'financial production trigger function exists'
);

select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname in (
        'is_campaign_in_protected_production_state',
        'is_campaign_release_ready_for_print',
        'guard_campaign_slot_production_composition',
        'guard_placement_production_composition',
        'guard_campaign_production_artwork_evidence',
        'guard_campaign_production_financial_evidence'
      )
  ),
  6::bigint,
  'each additive helper or trigger function has exactly one overload'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname in (
        'is_campaign_in_protected_production_state',
        'is_campaign_release_ready_for_print',
        'guard_campaign_slot_production_composition',
        'guard_placement_production_composition',
        'guard_campaign_production_artwork_evidence',
        'guard_campaign_production_financial_evidence',
        'cancel_campaign'
      )
      and pg_catalog.pg_get_userbyid(procedure.proowner) = 'postgres'
  ),
  7::bigint,
  'all additive functions and replacement cancellation RPC are owned by postgres'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname in (
        'is_campaign_in_protected_production_state',
        'is_campaign_release_ready_for_print',
        'guard_campaign_slot_production_composition',
        'guard_placement_production_composition',
        'guard_campaign_production_artwork_evidence',
        'guard_campaign_production_financial_evidence',
        'cancel_campaign'
      )
      and procedure.prosecdef
  ),
  7::bigint,
  'all additive functions and cancellation RPC are SECURITY DEFINER'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname in (
        'is_campaign_in_protected_production_state',
        'is_campaign_release_ready_for_print',
        'guard_campaign_slot_production_composition',
        'guard_placement_production_composition',
        'guard_campaign_production_artwork_evidence',
        'guard_campaign_production_financial_evidence',
        'cancel_campaign'
      )
      and procedure.proconfig = array['search_path=""']::text[]
  ),
  7::bigint,
  'all additive functions and cancellation RPC have empty search paths'
);
select ok(
  not exists (
    select 1
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    cross join lateral pg_catalog.aclexplode(
      coalesce(
        procedure.proacl,
        pg_catalog.acldefault('f', procedure.proowner)
      )
    ) as privilege
    where namespace.nspname = 'public'
      and procedure.proname in (
        'is_campaign_in_protected_production_state',
        'is_campaign_release_ready_for_print',
        'guard_campaign_slot_production_composition',
        'guard_placement_production_composition',
        'guard_campaign_production_artwork_evidence',
        'guard_campaign_production_financial_evidence'
      )
      and privilege.privilege_type = 'EXECUTE'
      and privilege.grantee in (
        0,
        'anon'::regrole,
        'authenticated'::regrole,
        'service_role'::regrole
      )
  ),
  'PUBLIC, anon, authenticated, and service role cannot execute internal helpers'
);
select ok(
  not exists (
    select 1
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname in (
        'is_campaign_in_protected_production_state',
        'is_campaign_release_ready_for_print',
        'guard_campaign_slot_production_composition',
        'guard_placement_production_composition',
        'guard_campaign_production_artwork_evidence',
        'guard_campaign_production_financial_evidence',
        'cancel_campaign'
      )
      and procedure.prosrc ~* '\mexecute\M'
  ),
  'additive functions and cancellation contain no dynamic SQL'
);
select ok(
  not exists (
    select 1
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname in (
        'is_campaign_in_protected_production_state',
        'is_campaign_release_ready_for_print',
        'guard_campaign_slot_production_composition',
        'guard_placement_production_composition',
        'guard_campaign_production_artwork_evidence',
        'guard_campaign_production_financial_evidence',
        'cancel_campaign'
      )
      and pg_catalog.pg_get_function_arguments(procedure.oid)
        ~* '(bypass|disable|override|reopen)'
  ),
  'no additive function exposes a browser bypass or reopen argument'
);

select trigger_is(
  'public', 'campaign_slots', 'campaign_slots_production_composition_guard',
  'public', 'guard_campaign_slot_production_composition',
  'campaign slots use the production-composition guard'
);
select trigger_is(
  'public', 'placements', 'placements_production_composition_guard',
  'public', 'guard_placement_production_composition',
  'Placements use the production-composition guard'
);
select trigger_is(
  'public', 'artwork_packages', 'artwork_packages_production_lifecycle_guard',
  'public', 'guard_campaign_production_artwork_evidence',
  'artwork packages use the production-artwork guard'
);
select trigger_is(
  'public', 'artwork_versions', 'artwork_versions_production_lifecycle_guard',
  'public', 'guard_campaign_production_artwork_evidence',
  'artwork versions use the production-artwork guard'
);
select trigger_is(
  'public', 'artwork_assets', 'artwork_assets_production_lifecycle_guard',
  'public', 'guard_campaign_production_artwork_evidence',
  'artwork assets use the production-artwork guard'
);
select trigger_is(
  'public', 'artwork_review_decisions',
  'artwork_review_decisions_production_lifecycle_guard',
  'public', 'guard_campaign_production_artwork_evidence',
  'artwork decisions use the production-artwork guard'
);
select trigger_is(
  'public', 'artwork_print_ready_releases',
  'artwork_print_ready_releases_production_lifecycle_guard',
  'public', 'guard_campaign_production_artwork_evidence',
  'artwork print releases use the production-artwork guard'
);
select trigger_is(
  'public', 'placement_payment_requirements',
  'placement_payment_requirements_production_lifecycle_guard',
  'public', 'guard_campaign_production_financial_evidence',
  'payment requirements use the production-financial guard'
);
select trigger_is(
  'public', 'placement_payment_waivers',
  'placement_payment_waivers_production_lifecycle_guard',
  'public', 'guard_campaign_production_financial_evidence',
  'payment waivers use the production-financial guard'
);
select trigger_is(
  'public', 'payment_allocation_reversals',
  'payment_allocation_reversals_production_lifecycle_guard',
  'public', 'guard_campaign_production_financial_evidence',
  'allocation reversals use the production-financial guard'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_trigger as trigger
    join pg_catalog.pg_class as relation on relation.oid = trigger.tgrelid
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = relation.relnamespace
    where namespace.nspname = 'public'
      and trigger.tgname in (
        'campaign_slots_production_composition_guard',
        'placements_production_composition_guard',
        'artwork_packages_production_lifecycle_guard',
        'artwork_versions_production_lifecycle_guard',
        'artwork_assets_production_lifecycle_guard',
        'artwork_review_decisions_production_lifecycle_guard',
        'artwork_print_ready_releases_production_lifecycle_guard'
      )
      and trigger.tgtype = 31
  ),
  7::bigint,
  'composition and artwork triggers are BEFORE ROW INSERT/UPDATE/DELETE guards'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_trigger as trigger
    where trigger.tgname in (
      'placement_payment_requirements_production_lifecycle_guard',
      'placement_payment_waivers_production_lifecycle_guard',
      'payment_allocation_reversals_production_lifecycle_guard'
    )
      and trigger.tgtype = 7
  ),
  3::bigint,
  'financial lifecycle triggers are BEFORE ROW INSERT guards only'
);

select trigger_is(
  'public', 'campaigns', 'campaigns_require_production_release',
  'public', 'require_campaign_production_release_evidence',
  'campaign transition evidence guard remains installed'
);
select is(
  pg_catalog.md5(pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
    ),
    pg_catalog.chr(13) || pg_catalog.chr(10),
    pg_catalog.chr(10)
  )),
  'e33949b04eddae5e43f6707d97f4e208',
  'atomic release RPC changes only by the accepted entitlement guard'
);
select is(
  pg_catalog.md5(pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'public.calculate_campaign_production_readiness(uuid,uuid)'::regprocedure
    ),
    pg_catalog.chr(13) || pg_catalog.chr(10),
    pg_catalog.chr(10)
  )),
  '9a77426aeea038d60fc8b8be6b9b13bc',
  'authoritative readiness definition remains unchanged'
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
  'generic transition continues to deny the production-release edge'
);
select policies_are(
  'storage', 'objects', array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory remains unchanged'
);
select table_privs_are(
  'public', 'campaign_production_releases', 'authenticated',
  array[]::text[],
  'authenticated retains no direct production-release table access'
);
select table_privs_are(
  'public', 'placement_payment_requirements', 'authenticated',
  array[]::text[],
  'authenticated retains no direct payment-requirement table access'
);
select table_privs_are(
  'public', 'placement_payment_waivers', 'authenticated',
  array[]::text[],
  'authenticated retains no direct waiver table access'
);
select table_privs_are(
  'public', 'payment_allocation_reversals', 'authenticated',
  array[]::text[],
  'authenticated retains no direct reversal table access'
);

select ok(
  (
    select
      pg_catalog.strpos(procedure.prosrc, 'from public.campaigns')
        < pg_catalog.strpos(procedure.prosrc, 'from public.campaign_slots')
      and pg_catalog.strpos(procedure.prosrc, 'from public.campaign_slots')
        < pg_catalog.strpos(procedure.prosrc, 'from public.placements')
      and pg_catalog.strpos(procedure.prosrc, 'from public.placements')
        < pg_catalog.strpos(procedure.prosrc, 'from public.opportunities')
      and pg_catalog.strpos(
        procedure.prosrc,
        $needle$set status = 'canceled'$needle$
      )
        < pg_catalog.strpos(
          procedure.prosrc,
          $needle$set status = 'canceled',$needle$
        )
    from pg_catalog.pg_proc as procedure
    where procedure.oid = 'public.cancel_campaign(uuid,uuid,text)'::regprocedure
  ),
  'cancellation lock/update order is campaign, slots, Placements, Opportunities, then campaign-first cancellation'
);

-- Trusted fixture graph.
insert into public.organizations(id, name, default_currency, status)
values (
  'd3b41000-0000-0000-0000-000000000001',
  'D3B4 Lifecycle', 'USD', 'active'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
)
select
  ('d3b40000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'd3b4-user-' || n || '@example.com',
  'x', '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
from pg_catalog.generate_series(1, 5) as n;

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('d3b42000-0000-0000-0000-000000000001', 'd3b41000-0000-0000-0000-000000000001', 'd3b40000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('d3b42000-0000-0000-0000-000000000002', 'd3b41000-0000-0000-0000-000000000001', 'd3b40000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('d3b42000-0000-0000-0000-000000000003', 'd3b41000-0000-0000-0000-000000000001', 'd3b40000-0000-0000-0000-000000000003', 'designer', 'active'),
  ('d3b42000-0000-0000-0000-000000000004', 'd3b41000-0000-0000-0000-000000000001', 'd3b40000-0000-0000-0000-000000000004', 'finance', 'active'),
  ('d3b42000-0000-0000-0000-000000000005', 'd3b41000-0000-0000-0000-000000000001', 'd3b40000-0000-0000-0000-000000000005', 'sales_manager', 'active');

insert into public.profiles(
  id, normalized_email, active_organization_id, status
)
select
  ('d3b40000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'd3b4-user-' || n || '@example.com',
  'd3b41000-0000-0000-0000-000000000001'::uuid,
  'active'::public.record_status
from pg_catalog.generate_series(1, 5) as n;

create temporary table d3b4_cases(
  label text primary key,
  campaign_id uuid not null unique,
  operation_id uuid not null default pg_catalog.gen_random_uuid(),
  should_release boolean not null default true
) on commit drop;

create temporary table d3b4_parts(
  label text not null,
  ordinal integer not null,
  slot_id uuid not null,
  placement_id uuid not null,
  advertiser_id uuid not null,
  opportunity_id uuid not null,
  package_id uuid not null,
  version_id uuid not null,
  review_id uuid not null,
  asset_id uuid not null,
  requirement_id uuid not null,
  confirmation_operation_id uuid not null,
  waiver_operation_id uuid,
  receipt_id uuid,
  allocation_id uuid,
  primary key(label, ordinal)
) on commit drop;

create function pg_temp.d3b4_make_ready_campaign(
  p_label text,
  p_slot_count integer default 1,
  p_finance_mode text default 'waiver',
  p_should_release boolean default true
)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_org_id constant uuid := 'd3b41000-0000-0000-0000-000000000001';
  v_membership_id constant uuid := 'd3b42000-0000-0000-0000-000000000001';
  v_campaign_id uuid := pg_catalog.gen_random_uuid();
  v_slot_id uuid;
  v_advertiser_id uuid;
  v_opportunity_id uuid;
  v_placement_id uuid;
  v_package_id uuid;
  v_version_id uuid;
  v_review_id uuid;
  v_asset_id uuid;
  v_requirement_id uuid;
  v_confirmation_operation_id uuid;
  v_waiver_operation_id uuid;
  v_receipt_id uuid;
  v_allocation_id uuid;
  v_amount bigint;
  v_path text;
  v_index integer;
begin
  insert into public.campaigns(
    id, organization_id, name, territory, product_type, currency,
    publication_date, sales_deadline, artwork_deadline, proof_deadline,
    print_deadline, mailing_quantity, estimated_printing_cost_cents,
    estimated_postage_cost_cents, configured_slot_count,
    standard_slot_price_cents, category_exclusivity_enabled, status
  ) values (
    v_campaign_id, v_org_id, 'D3B4 ' || p_label,
    'North', 'Postcard', 'USD',
    '2028-06-30', '2028-06-01', '2028-06-10', '2028-06-15',
    '2028-06-20', 1000, 10000, 20000, p_slot_count,
    1000, false, 'proofing'
  );

  insert into d3b4_cases(label, campaign_id, should_release)
  values (p_label, v_campaign_id, p_should_release);

  for v_index in 1..p_slot_count loop
    v_slot_id := pg_catalog.gen_random_uuid();
    v_advertiser_id := pg_catalog.gen_random_uuid();
    v_opportunity_id := pg_catalog.gen_random_uuid();
    v_placement_id := pg_catalog.gen_random_uuid();
    v_package_id := pg_catalog.gen_random_uuid();
    v_version_id := pg_catalog.gen_random_uuid();
    v_review_id := pg_catalog.gen_random_uuid();
    v_asset_id := pg_catalog.gen_random_uuid();
    v_requirement_id := pg_catalog.gen_random_uuid();
    v_confirmation_operation_id := pg_catalog.gen_random_uuid();
    v_waiver_operation_id := null;
    v_receipt_id := null;
    v_allocation_id := null;
    v_amount := 1000 + v_index;
    v_path := 'd3b4/' || v_asset_id::text || '.png';

    insert into public.advertisers(
      id, organization_id, name, normalized_name, category, status
    ) values (
      v_advertiser_id, v_org_id, 'D3B4 ' || v_advertiser_id::text,
      v_advertiser_id::text, 'Category ' || v_index, 'active'
    );
    insert into public.campaign_slots(
      id, organization_id, campaign_id, identifier, side_or_section,
      status, standard_price_cents, currency
    ) values (
      v_slot_id, v_org_id, v_campaign_id, 'Slot ' || v_index,
      'Section ' || v_index, 'sold', v_amount, 'USD'
    );
    insert into public.opportunities(
      id, organization_id, advertiser_id, campaign_id,
      assigned_membership_id, stage, estimated_value_cents
    ) values (
      v_opportunity_id, v_org_id, v_advertiser_id, v_campaign_id,
      v_membership_id, 'won', v_amount
    );
    insert into public.placements(
      id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
      opportunity_id, assigned_membership_id, status, sale_price_cents,
      currency, category, artwork_status
    ) values (
      v_placement_id, v_org_id, v_campaign_id, v_slot_id, v_advertiser_id,
      v_opportunity_id, v_membership_id, 'confirmed', v_amount,
      'USD', 'Category ' || v_index, 'print_ready'
    );
    insert into public.placement_confirmations(
      organization_id, placement_id, campaign_id, campaign_slot_id,
      operation_id, source_placement_status, target_placement_status,
      source_slot_status, target_slot_status, confirming_membership_id
    ) values (
      v_org_id, v_placement_id, v_campaign_id, v_slot_id,
      v_confirmation_operation_id, 'reserved', 'confirmed',
      'reserved', 'sold', v_membership_id
    );
    insert into public.artwork_packages(
      id, organization_id, placement_id, requirement_summary,
      required_asset_count, due_at, requested_by_membership_id
    ) values (
      v_package_id, v_org_id, v_placement_id, 'Final production artwork',
      1, pg_catalog.now() + interval '1 day', v_membership_id
    );
    insert into public.artwork_versions(
      id, organization_id, artwork_package_id, version_number,
      submission_source, submitted_by_membership_id
    ) values (
      v_version_id, v_org_id, v_package_id, 1,
      'designer_created', v_membership_id
    );
    update public.artwork_packages
    set current_version_id = v_version_id
    where id = v_package_id;
    insert into public.artwork_review_decisions(
      id, organization_id, placement_id, artwork_package_id,
      artwork_version_id, reviewing_membership_id, decision
    ) values (
      v_review_id, v_org_id, v_placement_id, v_package_id,
      v_version_id, v_membership_id, 'approve'
    );
    insert into public.artwork_assets(
      id, organization_id, artwork_version_id, asset_role, storage_bucket,
      storage_object_path, original_filename, mime_type, byte_size, metadata
    ) values (
      v_asset_id, v_org_id, v_version_id, 'final_artwork',
      'artwork-assets', v_path, 'final.png', 'image/png',
      100 + v_index, '{}'::jsonb
    );
    insert into storage.objects(bucket_id, name, metadata) values (
      'artwork-assets', v_path,
      pg_catalog.jsonb_build_object(
        'size', (100 + v_index)::text,
        'mimetype', 'image/png'
      )
    );
    insert into public.artwork_print_ready_releases(
      organization_id, placement_id, artwork_package_id,
      artwork_version_id, approval_review_decision_id,
      releasing_membership_id
    ) values (
      v_org_id, v_placement_id, v_package_id, v_version_id,
      v_review_id, v_membership_id
    );
    insert into public.placement_payment_requirements(
      id, organization_id, placement_id, advertiser_id, campaign_id,
      required_amount_cents, currency, requirement_basis,
      created_by_membership_id
    ) values (
      v_requirement_id, v_org_id, v_placement_id, v_advertiser_id,
      v_campaign_id, v_amount, 'USD', 'full_sale_price', v_membership_id
    );

    if p_finance_mode = 'waiver' then
      v_waiver_operation_id := pg_catalog.gen_random_uuid();
      insert into public.placement_payment_waivers(
        organization_id, payment_requirement_id, placement_id,
        advertiser_id, waiving_membership_id, reason, operation_id
      ) values (
        v_org_id, v_requirement_id, v_placement_id, v_advertiser_id,
        v_membership_id, 'Approved production waiver',
        v_waiver_operation_id
      );
    elsif p_finance_mode = 'cleared' then
      v_receipt_id := pg_catalog.gen_random_uuid();
      v_allocation_id := pg_catalog.gen_random_uuid();
      insert into public.payment_receipts(
        id, organization_id, advertiser_id, gross_amount_cents, currency,
        received_at, payment_method, recorded_by_membership_id, operation_id
      ) values (
        v_receipt_id, v_org_id, v_advertiser_id, v_amount, 'USD',
        pg_catalog.now() - interval '3 minutes', 'ach',
        v_membership_id, pg_catalog.gen_random_uuid()
      );
      insert into public.payment_receipt_clearances(
        organization_id, receipt_id, cleared_by_membership_id, cleared_at
      ) values (
        v_org_id, v_receipt_id, v_membership_id,
        pg_catalog.now() - interval '2 minutes'
      );
      insert into public.payment_allocations(
        id, organization_id, receipt_id, payment_requirement_id,
        placement_id, advertiser_id, allocated_amount_cents,
        allocated_by_membership_id, operation_id
      ) values (
        v_allocation_id, v_org_id, v_receipt_id, v_requirement_id,
        v_placement_id, v_advertiser_id, v_amount,
        v_membership_id, pg_catalog.gen_random_uuid()
      );
    else
      raise exception 'unsupported D3B4 finance fixture mode';
    end if;

    insert into d3b4_parts(
      label, ordinal, slot_id, placement_id, advertiser_id, opportunity_id,
      package_id, version_id, review_id, asset_id, requirement_id,
      confirmation_operation_id, waiver_operation_id, receipt_id,
      allocation_id
    ) values (
      p_label, v_index, v_slot_id, v_placement_id, v_advertiser_id,
      v_opportunity_id, v_package_id, v_version_id, v_review_id,
      v_asset_id, v_requirement_id, v_confirmation_operation_id,
      v_waiver_operation_id,
      v_receipt_id, v_allocation_id
    );
  end loop;

  return v_campaign_id;
end
$$;

select pg_temp.d3b4_make_ready_campaign(label, slots, finance, release)
from (values
  ('protected_ready', 2, 'waiver', true),
  ('protected_sent', 2, 'waiver', true),
  ('protected_mailed', 2, 'waiver', true),
  ('protected_completed', 2, 'waiver', true),
  ('cancel_owner_ready', 1, 'waiver', true),
  ('cancel_admin_sent', 1, 'waiver', true),
  ('cancel_owner_mailed', 1, 'waiver', true),
  ('cancel_atomic', 1, 'waiver', true),
  ('financial_requirement', 1, 'waiver', true),
  ('waiver_ready', 1, 'cleared', true),
  ('waiver_sent', 1, 'cleared', true),
  ('waiver_mailed', 1, 'cleared', true),
  ('waiver_completed', 1, 'cleared', true),
  ('reversal_ready', 1, 'cleared', true),
  ('reversal_sent', 1, 'cleared', true),
  ('reversal_mailed', 1, 'cleared', true),
  ('reversal_completed', 1, 'cleared', true),
  ('reversal_canceled', 1, 'cleared', true),
  ('reversal_replay', 1, 'cleared', true),
  ('evidence_allowed', 1, 'cleared', true),
  ('proofing', 1, 'waiver', false),
  ('forward', 1, 'waiver', true)
) as fixture(label, slots, finance, release);

-- A pre-release reversal remains replayable after a compensating allocation
-- keeps the campaign financially ready.
insert into public.payment_allocation_reversals(
  id, organization_id, payment_allocation_id, reversal_type,
  reversal_amount_cents, reason, recorded_by_membership_id,
  effective_at, operation_id
)
select
  'd3b44000-0000-0000-0000-000000000001',
  'd3b41000-0000-0000-0000-000000000001',
  part.allocation_id, 'refund', 1, 'Pre-release correction',
  'd3b42000-0000-0000-0000-000000000001',
  pg_catalog.now() - interval '1 minute',
  'd3b44000-0000-0000-0000-000000000002'
from d3b4_parts as part
where part.label = 'reversal_replay' and part.ordinal = 1;

insert into public.payment_receipts(
  id, organization_id, advertiser_id, gross_amount_cents, currency,
  received_at, payment_method, recorded_by_membership_id, operation_id
)
select
  'd3b44000-0000-0000-0000-000000000003',
  'd3b41000-0000-0000-0000-000000000001',
  part.advertiser_id, 1, 'USD', pg_catalog.now() - interval '2 minutes',
  'ach', 'd3b42000-0000-0000-0000-000000000001',
  'd3b44000-0000-0000-0000-000000000004'
from d3b4_parts as part
where part.label = 'reversal_replay' and part.ordinal = 1;
insert into public.payment_receipt_clearances(
  id, organization_id, receipt_id, cleared_by_membership_id, cleared_at
) values (
  'd3b44000-0000-0000-0000-000000000005',
  'd3b41000-0000-0000-0000-000000000001',
  'd3b44000-0000-0000-0000-000000000003',
  'd3b42000-0000-0000-0000-000000000001',
  pg_catalog.now() - interval '90 seconds'
);
insert into public.payment_allocations(
  id, organization_id, receipt_id, payment_requirement_id,
  placement_id, advertiser_id, allocated_amount_cents,
  allocated_by_membership_id, operation_id
)
select
  'd3b44000-0000-0000-0000-000000000006',
  'd3b41000-0000-0000-0000-000000000001',
  'd3b44000-0000-0000-0000-000000000003',
  part.requirement_id, part.placement_id, part.advertiser_id, 1,
  'd3b42000-0000-0000-0000-000000000001',
  'd3b44000-0000-0000-0000-000000000007'
from d3b4_parts as part
where part.label = 'reversal_replay' and part.ordinal = 1;

create temporary table d3b4_replay_effective on commit drop as
select reversal.effective_at
from public.payment_allocation_reversals as reversal
where reversal.operation_id = 'd3b44000-0000-0000-0000-000000000002';

create temporary table d3b4_new_receipt(
  receipt_id uuid primary key
) on commit drop;

grant select on d3b4_cases, d3b4_parts, d3b4_replay_effective
  to authenticated;
grant select, insert on d3b4_new_receipt to authenticated;

set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
set local role authenticated;
select lives_ok(
  pg_catalog.format(
    'select public.release_campaign_to_ready_for_print(%L::uuid,%L::uuid,%L::uuid)',
    'd3b41000-0000-0000-0000-000000000001',
    fixture.campaign_id,
    fixture.operation_id
  ),
  'ready fixture releases atomically: ' || fixture.label
)
from d3b4_cases as fixture
where fixture.should_release;
reset role;

set local session_replication_role = replica;
update public.campaigns as campaign set status = target.status
from (values
  ('protected_sent', 'sent_to_printer'::public.campaign_status),
  ('protected_mailed', 'mailed_or_published'::public.campaign_status),
  ('protected_completed', 'completed'::public.campaign_status),
  ('cancel_admin_sent', 'sent_to_printer'::public.campaign_status),
  ('cancel_owner_mailed', 'mailed_or_published'::public.campaign_status),
  ('waiver_sent', 'sent_to_printer'::public.campaign_status),
  ('waiver_mailed', 'mailed_or_published'::public.campaign_status),
  ('waiver_completed', 'completed'::public.campaign_status),
  ('reversal_sent', 'sent_to_printer'::public.campaign_status),
  ('reversal_mailed', 'mailed_or_published'::public.campaign_status),
  ('reversal_completed', 'completed'::public.campaign_status)
) as target(label, status)
join d3b4_cases as fixture on fixture.label = target.label
where campaign.id = fixture.campaign_id;
set local session_replication_role = origin;

select ok(
  public.is_campaign_in_protected_production_state(
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id
  ),
  'helper protects released forward state: ' || fixture.label
)
from d3b4_cases as fixture
where fixture.label in (
  'protected_ready', 'protected_sent',
  'protected_mailed', 'protected_completed'
);
select ok(
  not public.is_campaign_in_protected_production_state(
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id
  ),
  'proofing campaign without release evidence is not protected'
)
from d3b4_cases as fixture where fixture.label = 'proofing';

-- Composition is immutable in every protected forward state.
select throws_ok(
  pg_catalog.format(
    'insert into public.campaign_slots(organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values (%L::uuid,%L::uuid,%L,%L,''available'',1000,''USD'')',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Late ' || fixture.label, 'Late'
  ),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'slot insert blocked in ' || fixture.label
)
from d3b4_cases as fixture
where fixture.label like 'protected_%';
select throws_ok(
  pg_catalog.format('delete from public.campaign_slots where id=%L::uuid', part.slot_id),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'slot delete blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format($sql$update public.campaign_slots set status='available' where id=%L::uuid$sql$, part.slot_id),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'slot status change blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category,artwork_status) select pg_catalog.gen_random_uuid(),organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category,artwork_status from public.placements where id=%L::uuid',
    part.placement_id
  ),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement insert blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format('delete from public.placements where id=%L::uuid', part.placement_id),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement delete blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format($sql$update public.placements set status='completed' where id=%L::uuid$sql$, part.placement_id),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement status change blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'update public.placements set campaign_slot_id=%L::uuid where id=%L::uuid',
    other.slot_id, part.placement_id
  ),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement slot reassignment blocked in ' || part.label
)
from d3b4_parts as part
join d3b4_parts as other on other.label = part.label and other.ordinal = 2
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'update public.placements set advertiser_id=%L::uuid where id=%L::uuid',
    other.advertiser_id, part.placement_id
  ),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement advertiser reassignment blocked in ' || part.label
)
from d3b4_parts as part
join d3b4_parts as other on other.label = part.label and other.ordinal = 2
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'update public.placements set opportunity_id=%L::uuid where id=%L::uuid',
    other.opportunity_id, part.placement_id
  ),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement Opportunity reassignment blocked in ' || part.label
)
from d3b4_parts as part
join d3b4_parts as other on other.label = part.label and other.ordinal = 2
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'update public.placements set assigned_membership_id=%L::uuid where id=%L::uuid',
    'd3b42000-0000-0000-0000-000000000002', part.placement_id
  ),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement membership reassignment blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format('update public.placements set sale_price_cents=sale_price_cents+1 where id=%L::uuid', part.placement_id),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement sale-price change blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format($sql$update public.placements set currency='EUR' where id=%L::uuid$sql$, part.placement_id),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'Placement currency change blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format($sql$update public.placements set artwork_status='approved' where id=%L::uuid$sql$, part.placement_id),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'Placement artwork rollback blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;

-- Released artwork evidence cannot be revised, replaced, extended, or relinked.
select throws_ok(
  pg_catalog.format(
    'insert into public.artwork_versions(organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values (%L::uuid,%L::uuid,2,''designer_created'',%L::uuid)',
    'd3b41000-0000-0000-0000-000000000001', part.package_id,
    'd3b42000-0000-0000-0000-000000000001'
  ),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'later artwork version blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format('update public.artwork_packages set current_version_id=null where id=%L::uuid', part.package_id),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'current-version pointer change blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size,metadata) values (%L::uuid,%L::uuid,''late_asset'',''artwork-assets'',%L,''late.png'',''image/png'',1,''{}''::jsonb)',
    'd3b41000-0000-0000-0000-000000000001', part.version_id,
    'd3b4/late-' || part.asset_id::text || '.png'
  ),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'new artwork asset blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format('delete from public.artwork_assets where id=%L::uuid', part.asset_id),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'artwork asset deletion blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'update public.artwork_assets set artwork_version_id=%L::uuid where id=%L::uuid',
    other.version_id, part.asset_id
  ),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'artwork asset relink blocked in ' || part.label
)
from d3b4_parts as part
join d3b4_parts as other on other.label = part.label and other.ordinal = 2
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'insert into public.artwork_review_decisions(organization_id,placement_id,artwork_package_id,artwork_version_id,reviewing_membership_id,decision) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L::uuid,''approve'')',
    'd3b41000-0000-0000-0000-000000000001', part.placement_id,
    part.package_id, part.version_id,
    'd3b42000-0000-0000-0000-000000000001'
  ),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'new review decision blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'insert into public.artwork_print_ready_releases(organization_id,placement_id,artwork_package_id,artwork_version_id,approval_review_decision_id,releasing_membership_id) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L::uuid)',
    'd3b41000-0000-0000-0000-000000000001', part.placement_id,
    part.package_id, part.version_id, part.review_id,
    'd3b42000-0000-0000-0000-000000000001'
  ),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'new print-ready release blocked in ' || part.label
)
from d3b4_parts as part
where part.label like 'protected_%' and part.ordinal = 1;

set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
set local role authenticated;
select is(
  (
    select replayed
    from public.release_current_artwork_version_for_print(
      'd3b41000-0000-0000-0000-000000000001',
      part.placement_id,
      part.version_id
    )
  ),
  true,
  'exact artwork print-release replay remains nonmutating after campaign release'
)
from d3b4_parts as part
where part.label = 'protected_ready' and part.ordinal = 1;
select is(
  (
    select replayed
    from public.confirm_reserved_placement(
      'd3b41000-0000-0000-0000-000000000001',
      part.placement_id,
      part.confirmation_operation_id
    )
  ),
  true,
  'exact Placement confirmation replay remains nonmutating after campaign release'
)
from d3b4_parts as part
where part.label = 'protected_ready' and part.ordinal = 1;
reset role;
select is(
  (
    select pg_catalog.count(*)
    from public.resolve_artwork_asset_access(
      'd3b40000-0000-0000-0000-000000000001',
      'd3b41000-0000-0000-0000-000000000001',
      part.placement_id,
      part.asset_id,
      'download'
    )
  ),
  1::bigint,
  'secure exact artwork-asset access remains functional'
)
from d3b4_parts as part
where part.label = 'protected_ready' and part.ordinal = 1;

-- Financial evidence guards preserve replays and allow additive settlement.
select throws_ok(
  pg_catalog.format(
    'insert into public.placement_payment_requirements(organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id) select organization_id,id,advertiser_id,campaign_id,sale_price_cents,currency,''full_sale_price'',%L::uuid from public.placements where id=%L::uuid',
    'd3b42000-0000-0000-0000-000000000001', part.placement_id
  ),
  '55000', 'CAMPAIGN_PRODUCTION_PAYMENT_REQUIREMENT_IMMUTABLE',
  'new payment requirement blocked after release'
)
from d3b4_parts as part
where part.label = 'financial_requirement' and part.ordinal = 1;

set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
set local role authenticated;
select is(
  (
    select replayed
    from public.ensure_placement_payment_requirement(
      'd3b41000-0000-0000-0000-000000000001', part.placement_id
    )
  ),
  true,
  'ensure existing payment requirement remains an exact replay'
)
from d3b4_parts as part
where part.label = 'financial_requirement' and part.ordinal = 1;
select is(
  (
    select replayed
    from public.waive_placement_payment_requirement(
      'd3b41000-0000-0000-0000-000000000001',
      part.waiver_operation_id,
      part.placement_id,
      'Approved production waiver'
    )
  ),
  true,
  'exact pre-release waiver operation replays after campaign release'
)
from d3b4_parts as part
where part.label = 'financial_requirement' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'select public.waive_placement_payment_requirement(%L::uuid,pg_catalog.gen_random_uuid(),%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', part.placement_id,
    'Late production waiver'
  ),
  '55000', 'CAMPAIGN_PRODUCTION_WAIVER_IMMUTABLE',
  'new full waiver blocked in ' || part.label
)
from d3b4_parts as part
where part.label in ('waiver_ready','waiver_sent','waiver_mailed','waiver_completed')
  and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'select public.record_payment_allocation_reversal(%L::uuid,pg_catalog.gen_random_uuid(),%L::uuid,''refund'',1,pg_catalog.now() - interval ''30 seconds'',%L)',
    'd3b41000-0000-0000-0000-000000000001', part.allocation_id,
    'Ready-for-print reversal'
  ),
  '55000', 'CAMPAIGN_PRODUCTION_REVERSAL_BLOCKED',
  'new reversal blocked exactly at ready_for_print'
)
from d3b4_parts as part
where part.label = 'reversal_ready' and part.ordinal = 1;
select lives_ok(
  pg_catalog.format(
    'select public.record_payment_allocation_reversal(%L::uuid,pg_catalog.gen_random_uuid(),%L::uuid,''refund'',1,pg_catalog.now() - interval ''30 seconds'',%L)',
    'd3b41000-0000-0000-0000-000000000001', part.allocation_id,
    'Post-print production reversal'
  ),
  'new reversal is outside this guard in ' || part.label
)
from d3b4_parts as part
where part.label in ('reversal_sent','reversal_mailed','reversal_completed')
  and part.ordinal = 1;
select is(
  (
    select replayed
    from public.record_payment_allocation_reversal(
      'd3b41000-0000-0000-0000-000000000001',
      'd3b44000-0000-0000-0000-000000000002',
      part.allocation_id,
      'refund', 1,
      (select effective_at from d3b4_replay_effective),
      'Pre-release correction'
    )
  ),
  true,
  'pre-release allocation reversal exactly replays while ready_for_print'
)
from d3b4_parts as part
where part.label = 'reversal_replay' and part.ordinal = 1;

select lives_ok(
  $$insert into d3b4_new_receipt(receipt_id)
    select receipt_id from public.record_payment_receipt(
      'd3b41000-0000-0000-0000-000000000001',
      'd3b44000-0000-0000-0000-000000000011',
      (select advertiser_id from d3b4_parts where label='evidence_allowed' and ordinal=1),
      1, 'USD', pg_catalog.now() - interval '2 minutes', 'ach',
      'Post-release settlement'
    )$$,
  'new receipt remains allowed after production release'
);
select lives_ok(
  $$select public.clear_payment_receipt(
    'd3b41000-0000-0000-0000-000000000001',
    (select receipt_id from d3b4_new_receipt),
    pg_catalog.now() - interval '1 minute', 'Post-release clearance'
  )$$,
  'receipt clearance remains allowed after production release'
);
select lives_ok(
  $$select public.allocate_payment_receipt_to_placement(
    'd3b41000-0000-0000-0000-000000000001',
    'd3b44000-0000-0000-0000-000000000012',
    (select receipt_id from d3b4_new_receipt),
    (select placement_id from d3b4_parts where label='evidence_allowed' and ordinal=1),
    1
  )$$,
  'valid allocation remains allowed after production release'
);
reset role;
select is(
  (
    select pg_catalog.count(*)
    from public.calculate_placement_financial_clearance(
      'd3b41000-0000-0000-0000-000000000001', part.placement_id
    ) as clearance
    where clearance.payment_requirement_id = part.requirement_id
  ),
  1::bigint,
  'existing payment requirement remains readable through accepted internal calculation'
)
from d3b4_parts as part
where part.label = 'financial_requirement' and part.ordinal = 1;

-- Controlled cancellation remains authorized only for Owner/Administrator.
set local role authenticated;
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000005';
select throws_ok(
  pg_catalog.format(
    'select public.cancel_campaign(%L::uuid,%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Denied production cancellation'
  ),
  '42501', 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED',
  'Sales Manager cannot cancel a released production campaign'
)
from d3b4_cases as fixture where fixture.label = 'cancel_owner_ready';
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000003';
select throws_ok(
  pg_catalog.format(
    'select public.cancel_campaign(%L::uuid,%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Denied production cancellation'
  ),
  '42501', 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED',
  'Designer cannot cancel a released production campaign'
)
from d3b4_cases as fixture where fixture.label = 'cancel_owner_ready';
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000004';
select throws_ok(
  pg_catalog.format(
    'select public.cancel_campaign(%L::uuid,%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Denied production cancellation'
  ),
  '42501', 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED',
  'Finance cannot cancel a released production campaign'
)
from d3b4_cases as fixture where fixture.label = 'cancel_owner_ready';

set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
select lives_ok(
  pg_catalog.format(
    'select public.cancel_campaign(%L::uuid,%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Owner production cancellation'
  ),
  'Owner cancels from ready_for_print'
)
from d3b4_cases as fixture where fixture.label = 'cancel_owner_ready';
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000002';
select lives_ok(
  pg_catalog.format(
    'select public.cancel_campaign(%L::uuid,%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Administrator production cancellation'
  ),
  'Administrator cancels from sent_to_printer'
)
from d3b4_cases as fixture where fixture.label = 'cancel_admin_sent';
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
select lives_ok(
  pg_catalog.format(
    'select public.cancel_campaign(%L::uuid,%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Owner mailed cancellation'
  ),
  'Owner cancels from mailed_or_published'
)
from d3b4_cases as fixture where fixture.label = 'cancel_owner_mailed';
reset role;

select ok(
  campaign.status = 'canceled'
    and placement.status = 'canceled'
    and slot.status = 'available'
    and opportunity.stage = 'lost',
  'controlled cancellation cleans campaign, Placement, slot, and Opportunity: '
    || fixture.label
)
from d3b4_cases as fixture
join d3b4_parts as part on part.label = fixture.label and part.ordinal = 1
join public.campaigns as campaign on campaign.id = fixture.campaign_id
join public.placements as placement on placement.id = part.placement_id
join public.campaign_slots as slot on slot.id = part.slot_id
join public.opportunities as opportunity on opportunity.id = part.opportunity_id
where fixture.label in (
  'cancel_owner_ready', 'cancel_admin_sent', 'cancel_owner_mailed'
);
select is(
  (
    select pg_catalog.count(*)
    from public.audit_events as audit
    where audit.entity_id = fixture.campaign_id
      and audit.event_type = 'campaign.status_changed'
      and audit.details->>'new_status' = 'canceled'
  ),
  1::bigint,
  'controlled cancellation writes exactly one campaign cancellation audit: '
    || fixture.label
)
from d3b4_cases as fixture
where fixture.label in (
  'cancel_owner_ready', 'cancel_admin_sent', 'cancel_owner_mailed'
);
select is(
  (
    select pg_catalog.count(*)
    from public.campaign_production_releases as release
    where release.campaign_id = fixture.campaign_id
  ),
  1::bigint,
  'immutable release evidence survives cancellation: ' || fixture.label
)
from d3b4_cases as fixture
where fixture.label in (
  'cancel_owner_ready', 'cancel_admin_sent', 'cancel_owner_mailed'
);
select ok(
  not public.is_campaign_in_protected_production_state(
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id
  ),
  'canceled released campaign is no longer actively protected: ' || fixture.label
)
from d3b4_cases as fixture
where fixture.label in (
  'cancel_owner_ready', 'cancel_admin_sent', 'cancel_owner_mailed'
);

set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
set local role authenticated;
select is(
  (
    select replayed
    from public.release_campaign_to_ready_for_print(
      'd3b41000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      fixture.operation_id
    )
  ),
  true,
  'exact production-release replay remains available after cancellation'
)
from d3b4_cases as fixture where fixture.label = 'cancel_owner_ready';
select throws_ok(
  pg_catalog.format(
    'select public.transition_campaign_status(%L::uuid,%L::uuid,''ready_for_print'')',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id
  ),
  '55000', 'CAMPAIGN_ALREADY_TERMINAL',
  'canceled campaign cannot reopen into production'
)
from d3b4_cases as fixture where fixture.label = 'cancel_owner_ready';
reset role;

-- A dependent failure rolls back the campaign-first state change and cleanup.
create function pg_temp.d3b4_cancel_failure()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception using errcode = '55000', message = 'D3B4_CANCEL_FAILURE';
end
$$;
create trigger d3b4_cancel_failure
before update on public.campaign_slots
for each row execute function pg_temp.d3b4_cancel_failure();
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
set local role authenticated;
select throws_ok(
  pg_catalog.format(
    'select public.cancel_campaign(%L::uuid,%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Atomic rollback probe'
  ),
  '55000', 'D3B4_CANCEL_FAILURE',
  'dependent cancellation failure is surfaced safely'
)
from d3b4_cases as fixture where fixture.label = 'cancel_atomic';
reset role;
drop trigger d3b4_cancel_failure on public.campaign_slots;
select ok(
  campaign.status = 'ready_for_print'
    and placement.status = 'confirmed'
    and slot.status = 'sold'
    and opportunity.stage = 'won'
    and not exists (
      select 1 from public.audit_events as audit
      where audit.entity_id = fixture.campaign_id
        and audit.event_type = 'campaign.status_changed'
        and audit.details->>'new_status' = 'canceled'
    ),
  'failed dependent cleanup leaves no partial cancellation state'
)
from d3b4_cases as fixture
join d3b4_parts as part on part.label = fixture.label and part.ordinal = 1
join public.campaigns as campaign on campaign.id = fixture.campaign_id
join public.placements as placement on placement.id = part.placement_id
join public.campaign_slots as slot on slot.id = part.slot_id
join public.opportunities as opportunity on opportunity.id = part.opportunity_id
where fixture.label = 'cancel_atomic';

-- The reversal guard is intentionally absent after cancellation.
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
set local role authenticated;
select lives_ok(
  pg_catalog.format(
    'select public.cancel_campaign(%L::uuid,%L::uuid,%L)',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Canceled reversal scope'
  ),
  'reversal-scope fixture cancels through controlled workflow'
)
from d3b4_cases as fixture where fixture.label = 'reversal_canceled';
select lives_ok(
  pg_catalog.format(
    'select public.record_payment_allocation_reversal(%L::uuid,pg_catalog.gen_random_uuid(),%L::uuid,''refund'',1,pg_catalog.now() - interval ''30 seconds'',%L)',
    'd3b41000-0000-0000-0000-000000000001', part.allocation_id,
    'Canceled-campaign reversal'
  ),
  'new reversal is outside this guard after cancellation'
)
from d3b4_parts as part
where part.label = 'reversal_canceled' and part.ordinal = 1;
reset role;

-- Production guards do not attach solely to proofing or historical canceled evidence.
select lives_ok(
  pg_catalog.format($sql$update public.campaign_slots set status='available' where id=%L::uuid$sql$, part.slot_id),
  'proofing slot mutation is not rejected by production lifecycle guard'
)
from d3b4_parts as part where part.label = 'proofing' and part.ordinal = 1;
select lives_ok(
  pg_catalog.format('update public.placements set sale_price_cents=sale_price_cents+1 where id=%L::uuid', part.placement_id),
  'proofing Placement mutation is not rejected by production lifecycle guard'
)
from d3b4_parts as part where part.label = 'proofing' and part.ordinal = 1;
select lives_ok(
  pg_catalog.format('update public.placements set sale_price_cents=sale_price_cents+1 where id=%L::uuid', part.placement_id),
  'canceled Placement composition is not protected solely by release history'
)
from d3b4_parts as part where part.label = 'cancel_owner_ready' and part.ordinal = 1;
select lives_ok(
  pg_catalog.format(
    'insert into public.campaign_slots(organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values (%L::uuid,%L::uuid,%L,%L,''available'',1000,''USD'')',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id,
    'Canceled late slot', 'Late'
  ),
  'canceled campaign accepts composition mutation without production token'
)
from d3b4_cases as fixture where fixture.label = 'cancel_owner_ready';

select lives_ok(
  pg_catalog.format(
    'insert into public.artwork_versions(id,organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values (%L::uuid,%L::uuid,%L::uuid,2,''designer_created'',%L::uuid)',
    'd3b45000-0000-0000-0000-000000000001',
    'd3b41000-0000-0000-0000-000000000001', part.package_id,
    'd3b42000-0000-0000-0000-000000000001'
  ),
  'canceled campaign permits a later version without production lifecycle token'
)
from d3b4_parts as part where part.label = 'cancel_owner_ready' and part.ordinal = 1;
select lives_ok(
  pg_catalog.format(
    'update public.artwork_packages set current_version_id=%L::uuid where id=%L::uuid',
    'd3b45000-0000-0000-0000-000000000001', part.package_id
  ),
  'canceled campaign permits current-version pointer change without production token'
)
from d3b4_parts as part where part.label = 'cancel_owner_ready' and part.ordinal = 1;
select lives_ok(
  $$insert into public.artwork_assets(
    organization_id, artwork_version_id, asset_role, storage_bucket,
    storage_object_path, original_filename, mime_type, byte_size, metadata
  ) values (
    'd3b41000-0000-0000-0000-000000000001',
    'd3b45000-0000-0000-0000-000000000001',
    'late_asset', 'artwork-assets', 'd3b4/canceled-late.png',
    'late.png', 'image/png', 1, '{}'::jsonb
  )$$,
  'canceled campaign permits new artwork asset without production token'
);

-- Accepted forward transitions remain available and keep guards active.
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000003';
set local role authenticated;
select throws_ok(
  pg_catalog.format(
    'select public.transition_campaign_status(%L::uuid,%L::uuid,''sent_to_printer'')',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id
  ),
  '55000', 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED',
  'Designer must use the dedicated printer-submission RPC'
)
from d3b4_cases as fixture where fixture.label = 'forward';
reset role;
set local session_replication_role = replica;
update public.campaigns as campaign set status = 'sent_to_printer'
from d3b4_cases as fixture
where fixture.label = 'forward' and campaign.id = fixture.campaign_id;
set local session_replication_role = origin;
set local request.jwt.claim.sub = 'd3b40000-0000-0000-0000-000000000001';
set local role authenticated;
select throws_ok(
  pg_catalog.format(
    'select public.transition_campaign_status(%L::uuid,%L::uuid,''mailed_or_published'')',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id
  ),
  '55000', 'CAMPAIGN_FULFILLMENT_RPC_REQUIRED',
  'generic sent_to_printer to mailed_or_published transition is reserved'
)
from d3b4_cases as fixture where fixture.label = 'forward';
reset role;
set local session_replication_role = replica;
update public.campaigns as campaign set status='mailed_or_published'
from d3b4_cases as fixture where fixture.label='forward'
  and campaign.id=fixture.campaign_id;
set local session_replication_role = origin;
set local role authenticated;
select throws_ok(
  pg_catalog.format(
    'select public.transition_campaign_status(%L::uuid,%L::uuid,''completed'')',
    'd3b41000-0000-0000-0000-000000000001', fixture.campaign_id
  ),
  '55000', 'CAMPAIGN_CLOSEOUT_RPC_REQUIRED',
  'generic mailed_or_published to completed transition is reserved'
)
from d3b4_cases as fixture where fixture.label = 'forward';
reset role;
select throws_ok(
  pg_catalog.format('update public.placements set sale_price_cents=sale_price_cents+1 where id=%L::uuid', part.placement_id),
  '55000', 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE',
  'forward progression never reopens composition'
)
from d3b4_parts as part where part.label = 'forward' and part.ordinal = 1;
select throws_ok(
  pg_catalog.format(
    'insert into public.artwork_versions(organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id) values (%L::uuid,%L::uuid,2,''designer_created'',%L::uuid)',
    'd3b41000-0000-0000-0000-000000000001', part.package_id,
    'd3b42000-0000-0000-0000-000000000001'
  ),
  '55000', 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE',
  'forward progression never reopens artwork'
)
from d3b4_parts as part where part.label = 'forward' and part.ordinal = 1;

select * from finish();
rollback;

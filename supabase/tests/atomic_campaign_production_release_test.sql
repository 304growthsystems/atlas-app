begin;
create extension if not exists pgtap;
select no_plan();

-- Exact controlled-RPC catalog and security contract.
select has_function(
  'public',
  'release_campaign_to_ready_for_print',
  array['uuid', 'uuid', 'uuid'],
  'controlled campaign production-release RPC exists'
);
select is(
  pg_catalog.pg_get_function_arguments(
    'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  'p_org_id uuid, p_campaign_id uuid, p_operation_id uuid',
  'RPC argument names, order, and types are exact'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  'TABLE(campaign_id uuid, previous_status campaign_status, current_status campaign_status, production_release_id uuid, released_at timestamp with time zone, replayed boolean)',
  'RPC result columns, order, and types are exact'
);
select is_definer(
  'public', 'release_campaign_to_ready_for_print',
  array['uuid', 'uuid', 'uuid'],
  'RPC is SECURITY DEFINER'
);
select is(
  (
    select pg_catalog.pg_get_userbyid(procedure.proowner)
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  'postgres',
  'RPC owner is postgres'
);
select is(
  (
    select procedure.proconfig
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  array['search_path=""']::text[],
  'RPC has an empty search path'
);
select is(
  (
    select pg_catalog.count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname = 'release_campaign_to_ready_for_print'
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
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
      and privilege.grantee = 0
      and privilege.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute the RPC'
);
select function_privs_are(
  'public', 'release_campaign_to_ready_for_print',
  array['uuid', 'uuid', 'uuid'], 'anon', array[]::text[],
  'anon cannot execute the RPC'
);
select function_privs_are(
  'public', 'release_campaign_to_ready_for_print',
  array['uuid', 'uuid', 'uuid'], 'authenticated', array['EXECUTE'],
  'authenticated alone can execute the RPC'
);
select function_privs_are(
  'public', 'release_campaign_to_ready_for_print',
  array['uuid', 'uuid', 'uuid'], 'service_role', array[]::text[],
  'service role cannot execute the RPC'
);
select ok(
  (
    select procedure.prosrc !~* '\mexecute\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  'RPC contains no dynamic SQL'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc,
      'public.transition_campaign_status'
    ) = 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  'RPC never invokes the generic campaign transition'
);
select ok(
  (
    select pg_catalog.strpos(
      procedure.prosrc,
      'public.calculate_campaign_production_readiness'
    ) > 0
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  'RPC reuses the authoritative readiness calculator'
);
select ok(
  (
    select
      pg_catalog.strpos(procedure.prosrc, 'public.campaign_slots')
        < pg_catalog.strpos(procedure.prosrc, 'public.placements')
      and pg_catalog.strpos(procedure.prosrc, 'public.placements')
        < pg_catalog.strpos(procedure.prosrc, 'public.opportunities')
      and pg_catalog.strpos(procedure.prosrc, 'public.opportunities')
        < pg_catalog.strpos(procedure.prosrc, 'public.artwork_packages')
      and pg_catalog.strpos(procedure.prosrc, 'public.artwork_packages')
        < pg_catalog.strpos(
          procedure.prosrc,
          'public.placement_payment_requirements'
        )
      and pg_catalog.strpos(
        procedure.prosrc,
        'public.placement_payment_requirements'
      ) < pg_catalog.strpos(procedure.prosrc, 'public.payment_receipts')
      and pg_catalog.strpos(procedure.prosrc, 'public.payment_receipts')
        < pg_catalog.strpos(procedure.prosrc, 'storage.objects')
      and pg_catalog.strpos(procedure.prosrc, 'storage.objects')
        < pg_catalog.strpos(
          procedure.prosrc,
          'public.calculate_campaign_production_readiness'
        )
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  'readiness evidence lock families appear in deterministic required order'
);
select ok(
  (
    select
      pg_catalog.strpos(
        procedure.prosrc,
        'where release.organization_id = p_org_id'
      ) < pg_catalog.strpos(procedure.prosrc, 'from public.campaign_slots')
      and pg_catalog.strpos(
        procedure.prosrc,
        'insert into public.campaign_production_releases'
      ) < pg_catalog.strpos(procedure.prosrc, 'update public.campaigns')
    from pg_catalog.pg_proc as procedure
    where procedure.oid =
      'public.release_campaign_to_ready_for_print(uuid,uuid,uuid)'::regprocedure
  ),
  'replay resolves before evidence locks and evidence inserts before transition'
);
select table_privs_are(
  'public', 'campaign_production_releases',
  'authenticated', array[]::text[],
  'authenticated retains zero release-table privileges'
);
select table_privs_are(
  'public', 'campaign_production_releases',
  'service_role', array[]::text[],
  'service role retains zero release-table privileges'
);
select function_privs_are(
  'public', 'calculate_campaign_production_readiness',
  array['uuid', 'uuid'], 'authenticated', array[]::text[],
  'authoritative readiness remains internal'
);
select trigger_is(
  'public', 'campaigns', 'campaigns_require_production_release',
  'public', 'require_campaign_production_release_evidence',
  'campaign transition evidence guard remains installed'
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
  'generic transition still denies the protected release edge'
);
select policies_are(
  'storage', 'objects', array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory remains unchanged'
);

-- Trusted organizations, users, memberships, and role matrix.
insert into public.organizations(id, name, default_currency, status) values
  ('d3b31000-0000-0000-0000-000000000001', 'D3B3 Primary', 'USD', 'active'),
  ('d3b31000-0000-0000-0000-000000000002', 'D3B3 Foreign', 'EUR', 'active'),
  ('d3b31000-0000-0000-0000-000000000003', 'D3B3 Inactive', 'USD', 'active');

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
)
select
  ('d3b30000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'd3b3-user-' || n || '@example.com',
  'x', '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
from generate_series(1, 13) as n;

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('d3b32000-0000-0000-0000-000000000001', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('d3b32000-0000-0000-0000-000000000002', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('d3b32000-0000-0000-0000-000000000003', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000003', 'designer', 'active'),
  ('d3b32000-0000-0000-0000-000000000004', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000004', 'finance', 'active'),
  ('d3b32000-0000-0000-0000-000000000005', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000005', 'sales_manager', 'active'),
  ('d3b32000-0000-0000-0000-000000000006', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000006', 'salesperson', 'active'),
  ('d3b32000-0000-0000-0000-000000000007', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000007', 'salesperson', 'active'),
  ('d3b32000-0000-0000-0000-000000000008', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000008', 'advertiser', 'active'),
  ('d3b32000-0000-0000-0000-000000000009', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000009', 'owner', 'archived'),
  ('d3b32000-0000-0000-0000-000000000010', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000010', 'owner', 'active'),
  ('d3b32000-0000-0000-0000-000000000011', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000011', 'owner', 'active'),
  ('d3b32000-0000-0000-0000-000000000012', 'd3b31000-0000-0000-0000-000000000001', 'd3b30000-0000-0000-0000-000000000012', 'owner', 'active'),
  ('d3b32000-0000-0000-0000-000000000013', 'd3b31000-0000-0000-0000-000000000003', 'd3b30000-0000-0000-0000-000000000013', 'owner', 'active'),
  ('d3b32000-0000-0000-0000-000000000101', 'd3b31000-0000-0000-0000-000000000002', 'd3b30000-0000-0000-0000-000000000001', 'owner', 'active');

insert into public.profiles(
  id, normalized_email, active_organization_id, status
)
select
  ('d3b30000-0000-0000-0000-' || pg_catalog.lpad(n::text, 12, '0'))::uuid,
  'd3b3-user-' || n || '@example.com',
  case when n = 11
    then 'd3b31000-0000-0000-0000-000000000002'::uuid
    when n = 13
    then 'd3b31000-0000-0000-0000-000000000003'::uuid
    else 'd3b31000-0000-0000-0000-000000000001'::uuid
  end,
  case when n = 10 then 'archived'::public.record_status
    else 'active'::public.record_status
  end
from generate_series(1, 11) as n
union all
select
  'd3b30000-0000-0000-0000-000000000013'::uuid,
  'd3b3-user-13@example.com',
  'd3b31000-0000-0000-0000-000000000003'::uuid,
  'active'::public.record_status;

create function pg_temp.d3b3_make_ready_campaign(
  p_org_id uuid,
  p_evidence_membership_id uuid,
  p_slot_count integer default 1,
  p_currency text default 'USD',
  p_finance_mode text default 'waiver'
)
returns uuid
language plpgsql
as $$
declare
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
    v_campaign_id, p_org_id, 'D3B3 ' || v_campaign_id::text,
    'North', 'Postcard', p_currency,
    '2028-06-30', '2028-06-01', '2028-06-10', '2028-06-15',
    '2028-06-20', 1000, 10000, 20000, p_slot_count,
    1000, true, 'proofing'
  );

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
    v_amount := 1000 + v_index;
    v_path := 'd3b3/' || v_asset_id::text || '.png';

    insert into public.advertisers(
      id, organization_id, name, normalized_name, category, status
    ) values (
      v_advertiser_id, p_org_id, 'Advertiser ' || v_advertiser_id::text,
      v_advertiser_id::text, 'Category ' || v_index, 'active'
    );
    insert into public.campaign_slots(
      id, organization_id, campaign_id, identifier, side_or_section,
      status, standard_price_cents, currency
    ) values (
      v_slot_id, p_org_id, v_campaign_id, 'Slot ' || v_index,
      'Section ' || v_index, 'sold', v_amount, p_currency
    );
    insert into public.opportunities(
      id, organization_id, advertiser_id, campaign_id,
      assigned_membership_id, stage, estimated_value_cents
    ) values (
      v_opportunity_id, p_org_id, v_advertiser_id, v_campaign_id,
      p_evidence_membership_id, 'won', v_amount
    );
    insert into public.placements(
      id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
      opportunity_id, assigned_membership_id, status, sale_price_cents,
      currency, category, artwork_status
    ) values (
      v_placement_id, p_org_id, v_campaign_id, v_slot_id, v_advertiser_id,
      v_opportunity_id, p_evidence_membership_id, 'confirmed', v_amount,
      p_currency, 'Category ' || v_index, 'print_ready'
    );
    insert into public.artwork_packages(
      id, organization_id, placement_id, requirement_summary,
      required_asset_count, due_at, requested_by_membership_id
    ) values (
      v_package_id, p_org_id, v_placement_id, 'Final production artwork',
      1, pg_catalog.now() + interval '1 day', p_evidence_membership_id
    );
    insert into public.artwork_versions(
      id, organization_id, artwork_package_id, version_number,
      submission_source, submitted_by_membership_id
    ) values (
      v_version_id, p_org_id, v_package_id, 1,
      'designer_created', p_evidence_membership_id
    );
    update public.artwork_packages
    set current_version_id = v_version_id
    where id = v_package_id;
    insert into public.artwork_review_decisions(
      id, organization_id, placement_id, artwork_package_id,
      artwork_version_id, reviewing_membership_id, decision
    ) values (
      v_review_id, p_org_id, v_placement_id, v_package_id,
      v_version_id, p_evidence_membership_id, 'approve'
    );
    insert into public.artwork_assets(
      id, organization_id, artwork_version_id, asset_role, storage_bucket,
      storage_object_path, original_filename, mime_type, byte_size, metadata
    ) values (
      v_asset_id, p_org_id, v_version_id, 'final_artwork',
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
      p_org_id, v_placement_id, v_package_id, v_version_id,
      v_review_id, p_evidence_membership_id
    );
    insert into public.placement_payment_requirements(
      id, organization_id, placement_id, advertiser_id, campaign_id,
      required_amount_cents, currency, requirement_basis,
      created_by_membership_id
    ) values (
      v_requirement_id, p_org_id, v_placement_id, v_advertiser_id,
      v_campaign_id, v_amount, p_currency, 'full_sale_price',
      p_evidence_membership_id
    );

    if p_finance_mode = 'waiver'
      or p_finance_mode = 'mixed' and v_index % 2 = 1
    then
      insert into public.placement_payment_waivers(
        organization_id, payment_requirement_id, placement_id,
        advertiser_id, waiving_membership_id, reason, operation_id
      ) values (
        p_org_id, v_requirement_id, v_placement_id, v_advertiser_id,
        p_evidence_membership_id, 'Approved production waiver',
        pg_catalog.gen_random_uuid()
      );
    elsif p_finance_mode in ('cleared', 'mixed') then
      v_receipt_id := pg_catalog.gen_random_uuid();
      v_allocation_id := pg_catalog.gen_random_uuid();
      insert into public.payment_receipts(
        id, organization_id, advertiser_id, gross_amount_cents, currency,
        received_at, payment_method, recorded_by_membership_id,
        operation_id
      ) values (
        v_receipt_id, p_org_id, v_advertiser_id, v_amount, p_currency,
        pg_catalog.now() - interval '1 minute', 'ach',
        p_evidence_membership_id, pg_catalog.gen_random_uuid()
      );
      insert into public.payment_allocations(
        id, organization_id, receipt_id, payment_requirement_id,
        placement_id, advertiser_id, allocated_amount_cents,
        allocated_by_membership_id, operation_id
      ) values (
        v_allocation_id, p_org_id, v_receipt_id, v_requirement_id,
        v_placement_id, v_advertiser_id, v_amount,
        p_evidence_membership_id, pg_catalog.gen_random_uuid()
      );
      insert into public.payment_receipt_clearances(
        organization_id, receipt_id, cleared_by_membership_id, cleared_at
      ) values (
        p_org_id, v_receipt_id, p_evidence_membership_id,
        pg_catalog.now()
      );
    elsif p_finance_mode <> 'none' then
      raise exception 'unsupported fixture finance mode';
    end if;
  end loop;

  return v_campaign_id;
end
$$;

create temporary table d3b3_cases(
  label text primary key,
  campaign_id uuid not null,
  operation_id uuid not null default pg_catalog.gen_random_uuid()
) on commit drop;

insert into d3b3_cases(label, campaign_id) values
  ('owner', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('administrator', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('designer', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('multiple_mixed', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001', 2, 'USD', 'mixed')),
  ('cleared_eur', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001', 1, 'EUR', 'cleared')),
  ('retry', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001', 1, 'GBP', 'none')),
  ('blocker', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('finance_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('sales_manager_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('assigned_salesperson_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000006')),
  ('unassigned_salesperson_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('advertiser_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('inactive_membership_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('inactive_profile_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('wrong_selected_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('missing_profile_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('unauthenticated_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000001', 'd3b32000-0000-0000-0000-000000000001')),
  ('foreign', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000002', 'd3b32000-0000-0000-0000-000000000101')),
  ('inactive_org_denied', pg_temp.d3b3_make_ready_campaign('d3b31000-0000-0000-0000-000000000003', 'd3b32000-0000-0000-0000-000000000013'));

update public.organizations
set status = 'archived'
where id = 'd3b31000-0000-0000-0000-000000000003';

grant select on d3b3_cases to authenticated;

-- Owner, Administrator, and Designer first success. These execute under the
-- authenticated database role and derive the actor only from the JWT subject.
set local role authenticated;
select results_eq(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000001',
        true
      )
    )
    select
      release.campaign_id::text || '|' || release.previous_status || '|' ||
      release.current_status || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      fixture.operation_id
    ) as release
    where fixture.label = 'owner'
  $$,
  $$
    select campaign_id::text || '|proofing|ready_for_print|false'
    from d3b3_cases where label = 'owner'
  $$,
  'Owner can perform the first release'
);
select results_eq(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000002',
        true
      )
    )
    select release.previous_status::text || '|' ||
      release.current_status || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      fixture.operation_id
    ) as release
    where fixture.label = 'administrator'
  $$,
  array['proofing|ready_for_print|false']::text[],
  'Administrator can perform the first release'
);
select results_eq(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000003',
        true
      )
    )
    select release.previous_status::text || '|' ||
      release.current_status || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      fixture.operation_id
    ) as release
    where fixture.label = 'designer'
  $$,
  array['proofing|ready_for_print|false']::text[],
  'Designer can perform the first release'
);
reset role;

select results_eq(
  $$
    select fixture.label || '|' || release.releasing_membership_id::text ||
      '|' || release.source_status || '|' || release.target_status
    from d3b3_cases as fixture
    join public.campaign_production_releases as release
      on release.campaign_id = fixture.campaign_id
    where fixture.label in ('owner', 'administrator', 'designer')
    order by fixture.label
  $$,
  array[
    'administrator|d3b32000-0000-0000-0000-000000000002|proofing|ready_for_print',
    'designer|d3b32000-0000-0000-0000-000000000003|proofing|ready_for_print',
    'owner|d3b32000-0000-0000-0000-000000000001|proofing|ready_for_print'
  ]::text[],
  'release evidence records exact statuses and trusted releasing membership'
);
select is(
  (
    select pg_catalog.count(*)
    from public.campaigns as campaign
    join d3b3_cases as fixture on fixture.campaign_id = campaign.id
    where fixture.label in ('owner', 'administrator', 'designer')
      and campaign.status = 'ready_for_print'
  ),
  3::bigint,
  'all three authorized first releases transition exactly to ready_for_print'
);
select is(
  (
    select pg_catalog.count(*)
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    where fixture.label in ('owner', 'administrator', 'designer')
      and audit.event_type = 'campaign.production_released'
      and audit.entity_type = 'campaign'
  ),
  3::bigint,
  'each authorized first release writes one dedicated audit event'
);
select is(
  (
    select pg_catalog.count(*)
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    where fixture.label in ('owner', 'administrator', 'designer')
      and audit.event_type = 'campaign.status_changed'
  ),
  0::bigint,
  'dedicated release emits no generic status-change audit duplicate'
);
set local role authenticated;
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000001', true))
    select public.transition_campaign_status(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      'ready_for_print'
    ) from claim cross join d3b3_cases as fixture where fixture.label='owner'
  $$,
  '55000', 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED',
  'generic release edge keeps its protected token after dedicated release wins'
);
reset role;
select results_eq(
  $$
    select pg_catalog.array_to_string(
      pg_catalog.array_agg(key order by key),
      ','
    )
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    cross join lateral pg_catalog.jsonb_object_keys(audit.details) as key
    where fixture.label = 'owner'
      and audit.event_type = 'campaign.production_released'
  $$,
  array[
    'artwork_ready_placement_count,campaign_slot_count,current_status,eligible_placement_count,financially_satisfied_placement_count,previous_status,production_release_id'
  ]::text[],
  'audit metadata contains exactly the seven safe keys'
);
select results_eq(
  $$
    select
      (audit.details->>'previous_status') || '|' ||
      (audit.details->>'current_status') || '|' ||
      (audit.details->>'campaign_slot_count') || '|' ||
      (audit.details->>'eligible_placement_count') || '|' ||
      (audit.details->>'artwork_ready_placement_count') || '|' ||
      (audit.details->>'financially_satisfied_placement_count') || '|' ||
      (audit.details->>'production_release_id' = release.id::text)::text
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    join public.campaign_production_releases as release
      on release.campaign_id = fixture.campaign_id
    where fixture.label = 'owner'
      and audit.event_type = 'campaign.production_released'
  $$,
  array['proofing|ready_for_print|1|1|1|1|true']::text[],
  'one-slot audit metadata has exact counts and release identity'
);

-- Multiple slots, mixed financial satisfaction, cleared payment, and another
-- supported currency all remain governed by the same calculator.
set local role authenticated;
select results_eq(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000001',
        true
      )
    )
    select release.previous_status::text || '|' ||
      release.current_status || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      fixture.operation_id
    ) as release
    where fixture.label in ('multiple_mixed', 'cleared_eur')
    order by fixture.label
  $$,
  array[
    'proofing|ready_for_print|false',
    'proofing|ready_for_print|false'
  ]::text[],
  'cleared EUR and two-slot mixed waiver/payment campaigns release'
);
reset role;
select results_eq(
  $$
    select
      (audit.details->>'campaign_slot_count') || '|' ||
      (audit.details->>'eligible_placement_count') || '|' ||
      (audit.details->>'artwork_ready_placement_count') || '|' ||
      (audit.details->>'financially_satisfied_placement_count')
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    where fixture.label = 'multiple_mixed'
      and audit.event_type = 'campaign.production_released'
  $$,
  array['2|2|2|2']::text[],
  'multiple-slot safe audit counts are exact'
);

-- Exact replay preserves the immutable historical result at later statuses.
select results_eq(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000001',
        true
      )
    )
    select
      release.previous_status::text || '|' || release.current_status || '|' ||
      (release.production_release_id = evidence.id) || '|' ||
      (release.released_at = evidence.released_at) || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    join public.campaign_production_releases as evidence
      on evidence.campaign_id = fixture.campaign_id
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      fixture.operation_id
    ) as release
    where fixture.label = 'owner'
  $$,
  array['proofing|ready_for_print|true|true|true']::text[],
  'exact replay returns the original historical release result'
);

set local session_replication_role = replica;
update public.campaigns as campaign
set status = 'sent_to_printer'
from d3b3_cases as fixture
where fixture.label = 'owner'
  and campaign.id = fixture.campaign_id;
set local session_replication_role = origin;
set local role authenticated;
select results_eq(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000001', true
      )
    )
    select release.previous_status::text || '|' ||
      release.current_status || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id, fixture.operation_id
    ) as release
    where fixture.label = 'owner'
  $$,
  array['proofing|ready_for_print|true']::text[],
  'replay after sent_to_printer remains historical'
);
reset role;
set local session_replication_role = replica;
update public.campaigns as campaign
set status = 'mailed_or_published'
from d3b3_cases as fixture
where fixture.label = 'owner' and campaign.id = fixture.campaign_id;
update public.campaigns as campaign
set status = 'completed'
from d3b3_cases as fixture
where fixture.label = 'owner' and campaign.id = fixture.campaign_id;
set local session_replication_role = origin;
set local role authenticated;
select results_eq(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000001', true
      )
    )
    select release.previous_status::text || '|' ||
      release.current_status || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id, fixture.operation_id
    ) as release
    where fixture.label = 'owner'
  $$,
  array['proofing|ready_for_print|true']::text[],
  'replay after completion remains historical'
);
reset role;

set local role authenticated;
select lives_ok(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000001', true
      )
    )
    select cancel.*
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.cancel_campaign(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      'Controlled post-release cancellation test'
    ) as cancel
    where fixture.label = 'designer'
  $$,
  'existing controlled cancellation can progress a released campaign'
);
select results_eq(
  $$
    with claim as (
      select set_config(
        'request.jwt.claim.sub',
        'd3b30000-0000-0000-0000-000000000003', true
      )
    )
    select release.previous_status::text || '|' ||
      release.current_status || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id, fixture.operation_id
    ) as release
    where fixture.label = 'designer'
  $$,
  array['proofing|ready_for_print|true']::text[],
  'replay after controlled cancellation remains historical'
);
reset role;

select is(
  (
    select pg_catalog.count(*)
    from public.campaign_production_releases as release
    join d3b3_cases as fixture on fixture.campaign_id = release.campaign_id
    where fixture.label in ('owner', 'designer')
  ),
  2::bigint,
  'replay and later progression retain one release row per campaign'
);
select is(
  (
    select pg_catalog.count(*)
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    where fixture.label in ('owner', 'designer')
      and audit.event_type = 'campaign.production_released'
  ),
  2::bigint,
  'replay and later progression retain one production-release audit per campaign'
);

-- Denied role and invalid-context matrix.
set local role authenticated;
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000004', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'finance_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_NOT_AUTHORIZED',
  'Finance cannot release a campaign'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000005', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'sales_manager_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_NOT_AUTHORIZED',
  'Sales Manager cannot release a campaign'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000006', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'assigned_salesperson_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_NOT_AUTHORIZED',
  'assigned Salesperson cannot release a campaign'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000007', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'unassigned_salesperson_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_NOT_AUTHORIZED',
  'unassigned Salesperson cannot release a campaign'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000008', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'advertiser_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_NOT_AUTHORIZED',
  'Advertiser cannot release a campaign'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000009', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'inactive_membership_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'inactive membership is rejected'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000010', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'inactive_profile_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'inactive profile is rejected'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000011', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'wrong_selected_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'wrong selected organization is rejected'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000012', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'missing_profile_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'missing profile is rejected'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000002', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000002', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'foreign'
  $$,
  '42501', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'foreign organization is rejected without disclosing campaign state'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000013', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000003', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'inactive_org_denied'
  $$,
  '42501', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'inactive organization is rejected'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', '', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'unauthenticated_denied'
  $$,
  '28000', 'AUTH_REQUIRED',
  'unauthenticated caller is rejected'
);
reset role;

select is_empty(
  $$
    select fixture.label
    from d3b3_cases as fixture
    join public.campaigns as campaign on campaign.id = fixture.campaign_id
    where fixture.label in (
      'finance_denied', 'sales_manager_denied',
      'assigned_salesperson_denied', 'unassigned_salesperson_denied',
      'advertiser_denied', 'inactive_membership_denied',
      'inactive_profile_denied', 'wrong_selected_denied',
      'missing_profile_denied', 'unauthenticated_denied',
      'foreign', 'inactive_org_denied'
    )
      and (
        campaign.status <> 'proofing'
        or exists (
          select 1 from public.campaign_production_releases as release
          where release.campaign_id = fixture.campaign_id
        )
        or exists (
          select 1 from public.audit_events as audit
          where audit.entity_id = fixture.campaign_id
            and audit.event_type = 'campaign.production_released'
        )
      )
  $$,
  'every role/context denial leaves proofing status, no release, and no audit'
);

-- A trusted tenant lookup keeps a foreign campaign indistinguishable from a
-- missing one.
savepoint foreign_campaign_lookup;
update public.profiles
set active_organization_id = 'd3b31000-0000-0000-0000-000000000002'
where id = 'd3b30000-0000-0000-0000-000000000001';
set local role authenticated;
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000001', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000002', fixture.campaign_id,
      pg_catalog.gen_random_uuid()
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'blocker'
  $$,
  '22023', 'CAMPAIGN_NOT_FOUND',
  'organization/campaign mismatch is indistinguishable from missing'
);
reset role;
rollback to foreign_campaign_lookup;

-- Operation conflict, already released, and failed-attempt retry semantics.
insert into d3b3_cases(label, campaign_id) values (
  'operation_conflict_target',
  pg_temp.d3b3_make_ready_campaign(
    'd3b31000-0000-0000-0000-000000000001',
    'd3b32000-0000-0000-0000-000000000001'
  )
);
set local role authenticated;
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000001', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', target.campaign_id,
      source.operation_id
    )
    from claim
    cross join d3b3_cases as source
    cross join d3b3_cases as target
    where source.label = 'owner'
      and target.label = 'operation_conflict_target'
  $$,
  '55000', 'CAMPAIGN_RELEASE_OPERATION_CONFLICT',
  'same operation ID for a different campaign conflicts'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000001', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      pg_catalog.gen_random_uuid()
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'owner'
  $$,
  '55000', 'CAMPAIGN_ALREADY_RELEASED',
  'same campaign with another operation ID is already released'
);
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000001', true))
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'retry'
  $$,
  '55000', 'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED',
  'failed unsatisfied attempt returns its safe readiness blocker'
);
reset role;
select results_eq(
  $$
    select campaign.status::text || '|' ||
      pg_catalog.count(release.id) || '|' ||
      pg_catalog.count(audit.id)
    from d3b3_cases as fixture
    join public.campaigns as campaign on campaign.id = fixture.campaign_id
    left join public.campaign_production_releases as release
      on release.campaign_id = fixture.campaign_id
    left join public.audit_events as audit
      on audit.entity_id = fixture.campaign_id
      and audit.event_type = 'campaign.production_released'
    where fixture.label = 'retry'
    group by campaign.status
  $$,
  array['proofing|0|0']::text[],
  'failed attempt is fully atomic'
);
insert into public.placement_payment_waivers(
  organization_id, payment_requirement_id, placement_id, advertiser_id,
  waiving_membership_id, reason, operation_id
)
select
  requirement.organization_id, requirement.id, requirement.placement_id,
  requirement.advertiser_id,
  'd3b32000-0000-0000-0000-000000000001',
  'Blocker corrected for retry', pg_catalog.gen_random_uuid()
from d3b3_cases as fixture
join public.placements as placement
  on placement.campaign_id = fixture.campaign_id
join public.placement_payment_requirements as requirement
  on requirement.placement_id = placement.id
where fixture.label = 'retry';
set local role authenticated;
select results_eq(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000001', true))
    select release.previous_status::text || '|' ||
      release.current_status || '|' || release.replayed
    from claim
    cross join d3b3_cases as fixture
    cross join lateral public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      fixture.operation_id
    ) as release
    where fixture.label = 'retry'
  $$,
  array['proofing|ready_for_print|false']::text[],
  'same failed operation ID succeeds after its blocker is corrected'
);
reset role;
select is(
  (
    select pg_catalog.count(*)
    from public.campaign_production_releases as release
    join d3b3_cases as fixture on fixture.campaign_id = release.campaign_id
    where fixture.label = 'retry'
  ), 1::bigint,
  'corrected retry creates exactly one release row'
);
select is(
  (
    select pg_catalog.count(*)
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    where fixture.label = 'retry'
      and audit.event_type = 'campaign.production_released'
  ), 1::bigint,
  'corrected retry creates exactly one audit event'
);

-- Blocker probes use one owner-call helper. Each failed call runs in its own
-- subtransaction, so pgTAP can verify the exact safe token and atomic residue.
create function pg_temp.d3b3_owner_release(p_label text)
returns void
language plpgsql
as $$
declare
  v_campaign_id uuid;
  v_operation_id uuid;
begin
  select fixture.campaign_id, fixture.operation_id
  into v_campaign_id, v_operation_id
  from d3b3_cases as fixture
  where fixture.label = p_label;

  perform pg_catalog.set_config(
    'request.jwt.claim.sub',
    'd3b30000-0000-0000-0000-000000000001',
    true
  );
  perform 1
  from public.release_campaign_to_ready_for_print(
    'd3b31000-0000-0000-0000-000000000001',
    v_campaign_id,
    v_operation_id
  );
end
$$;

create function pg_temp.d3b3_has_no_release_residue(p_label text)
returns boolean
language sql
as $$
  select not exists (
    select 1
    from d3b3_cases as fixture
    join public.campaign_production_releases as release
      on release.campaign_id = fixture.campaign_id
    where fixture.label = p_label
  ) and not exists (
    select 1
    from d3b3_cases as fixture
    join public.audit_events as audit
      on audit.entity_id = fixture.campaign_id
      and audit.event_type = 'campaign.production_released'
    where fixture.label = p_label
  );
$$;

insert into d3b3_cases(label, campaign_id) values (
  'blocker_two',
  pg_temp.d3b3_make_ready_campaign(
    'd3b31000-0000-0000-0000-000000000001',
    'd3b32000-0000-0000-0000-000000000001',
    2, 'USD', 'mixed'
  )
);

savepoint invalid_campaign_data_case;
update public.campaigns as campaign
set mailing_quantity = 0
from d3b3_cases as fixture
where fixture.label = 'blocker' and campaign.id = fixture.campaign_id;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID',
  'invalid campaign data maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'invalid campaign data leaves no release or audit'
);
rollback to invalid_campaign_data_case;

savepoint no_slots_case;
set local session_replication_role = replica;
delete from public.campaign_slots as slot
using d3b3_cases as fixture
where fixture.label = 'blocker' and slot.campaign_id = fixture.campaign_id;
set local session_replication_role = origin;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_NO_SLOTS',
  'no slots maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'no-slots failure leaves no release or audit'
);
rollback to no_slots_case;

savepoint slot_count_mismatch_case;
insert into public.campaign_slots(
  organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
)
select
  'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
  'Extra mismatch slot', 'Back', 'available', 1001, 'USD'
from d3b3_cases as fixture where fixture.label = 'blocker';
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH',
  'slot-count mismatch maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'slot-count mismatch leaves no release or audit'
);
rollback to slot_count_mismatch_case;

savepoint resource_limit_case;
insert into public.campaign_slots(
  organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
)
select
  'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
  'Resource ' || series.n, 'Back', 'available', 1001, 'USD'
from d3b3_cases as fixture
cross join generate_series(1, 500) as series(n)
where fixture.label = 'blocker';
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_RESOURCE_LIMIT',
  'representable resource ceiling maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'resource-limit failure leaves no release or audit'
);
rollback to resource_limit_case;

savepoint house_ad_case;
update public.campaign_slots as slot
set status = 'house_ad'
from d3b3_cases as fixture
where fixture.label = 'blocker' and slot.campaign_id = fixture.campaign_id;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED',
  'House Ad maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'House Ad failure leaves no release or audit'
);
rollback to house_ad_case;

savepoint unsupported_slot_case;
update public.campaign_slots as slot
set status = 'available'
from d3b3_cases as fixture
where fixture.label = 'blocker' and slot.campaign_id = fixture.campaign_id;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE',
  'unsupported slot state maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'unsupported slot failure leaves no release or audit'
);
rollback to unsupported_slot_case;

savepoint incomplete_slot_case;
update public.placements as placement
set status = 'canceled', canceled_at = pg_catalog.now(),
  cancellation_reason = 'Incomplete blocker probe'
from d3b3_cases as fixture
where fixture.label = 'blocker'
  and placement.campaign_id = fixture.campaign_id;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_SLOT_INCOMPLETE',
  'incomplete sold slot maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'incomplete-slot failure leaves no release or audit'
);
rollback to incomplete_slot_case;

savepoint placement_conflict_case;
set local session_replication_role = replica;
drop index public.one_active_placement_per_slot;
insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
)
select
  pg_catalog.gen_random_uuid(), placement.organization_id,
  placement.campaign_id, placement.campaign_slot_id,
  placement.advertiser_id, placement.opportunity_id,
  placement.assigned_membership_id, 'confirmed',
  placement.sale_price_cents, placement.currency, placement.category,
  'not_requested'
from public.placements as placement
join d3b3_cases as fixture on fixture.campaign_id = placement.campaign_id
where fixture.label = 'blocker';
set local session_replication_role = origin;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_PLACEMENT_CONFLICT',
  'multiple active Placements map to the exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'Placement-conflict failure leaves no release or audit'
);
rollback to placement_conflict_case;

savepoint relationship_conflict_case;
update public.opportunities as opportunity
set stage = 'reserved'
from d3b3_cases as fixture
where fixture.label = 'blocker'
  and opportunity.campaign_id = fixture.campaign_id;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT',
  'relationship conflict maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'relationship-conflict failure leaves no release or audit'
);
rollback to relationship_conflict_case;

savepoint category_conflict_case;
update public.advertisers as advertiser
set category = 'Collision'
from public.placements as placement
join d3b3_cases as fixture on fixture.campaign_id = placement.campaign_id
where fixture.label = 'blocker_two'
  and advertiser.id = placement.advertiser_id;
update public.placements as placement
set category = 'Collision'
from d3b3_cases as fixture
where fixture.label = 'blocker_two'
  and placement.campaign_id = fixture.campaign_id;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker_two')$$,
  '55000', 'CAMPAIGN_RELEASE_CATEGORY_CONFLICT',
  'category exclusivity conflict maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker_two'),
  'category-conflict failure leaves no release or audit'
);
rollback to category_conflict_case;

savepoint artwork_incomplete_case;
set local session_replication_role = replica;
delete from public.artwork_print_ready_releases as print_release
using public.placements as placement, d3b3_cases as fixture
where fixture.label = 'blocker'
  and placement.campaign_id = fixture.campaign_id
  and print_release.placement_id = placement.id;
update public.placements as placement
set artwork_status = 'approved'
from d3b3_cases as fixture
where fixture.label = 'blocker'
  and placement.campaign_id = fixture.campaign_id;
set local session_replication_role = origin;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE',
  'incomplete artwork maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'artwork-incomplete failure leaves no release or audit'
);
rollback to artwork_incomplete_case;

savepoint artwork_conflict_case;
set local session_replication_role = replica;
delete from storage.objects as object
using public.artwork_assets as asset,
  public.artwork_versions as version,
  public.artwork_packages as package,
  public.placements as placement,
  d3b3_cases as fixture
where fixture.label = 'blocker'
  and placement.campaign_id = fixture.campaign_id
  and package.placement_id = placement.id
  and version.artwork_package_id = package.id
  and asset.artwork_version_id = version.id
  and object.bucket_id = asset.storage_bucket
  and object.name = asset.storage_object_path;
set local session_replication_role = origin;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT',
  'artwork/Storage conflict maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'artwork-conflict failure leaves no release or audit'
);
rollback to artwork_conflict_case;

savepoint payment_requirement_missing_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers as waiver
using public.placements as placement, d3b3_cases as fixture
where fixture.label = 'blocker'
  and placement.campaign_id = fixture.campaign_id
  and waiver.placement_id = placement.id;
delete from public.placement_payment_requirements as requirement
using public.placements as placement, d3b3_cases as fixture
where fixture.label = 'blocker'
  and placement.campaign_id = fixture.campaign_id
  and requirement.placement_id = placement.id;
set local session_replication_role = origin;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING',
  'missing payment requirement maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'missing-payment-requirement failure leaves no release or audit'
);
rollback to payment_requirement_missing_case;

savepoint payment_not_satisfied_case;
set local session_replication_role = replica;
delete from public.placement_payment_waivers as waiver
using public.placements as placement, d3b3_cases as fixture
where fixture.label = 'blocker'
  and placement.campaign_id = fixture.campaign_id
  and waiver.placement_id = placement.id;
set local session_replication_role = origin;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED',
  'unsatisfied payment maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'payment-not-satisfied failure leaves no release or audit'
);
rollback to payment_not_satisfied_case;

savepoint financial_conflict_case;
set local session_replication_role = replica;
update public.placement_payment_requirements as requirement
set required_amount_cents = requirement.required_amount_cents + 1
from public.placements as placement, d3b3_cases as fixture
where fixture.label = 'blocker'
  and placement.campaign_id = fixture.campaign_id
  and requirement.placement_id = placement.id;
set local session_replication_role = origin;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT',
  'financial evidence conflict maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'financial-conflict failure leaves no release or audit'
);
rollback to financial_conflict_case;

savepoint source_status_case;
update public.campaigns as campaign
set status = 'draft'
from d3b3_cases as fixture
where fixture.label = 'blocker' and campaign.id = fixture.campaign_id;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID',
  'wrong campaign source status maps to its exact safe blocker'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'wrong-source failure leaves no release or audit'
);
rollback to source_status_case;

savepoint ready_without_evidence_case;
set local session_replication_role = replica;
update public.campaigns as campaign
set status = 'ready_for_print'
from d3b3_cases as fixture
where fixture.label = 'blocker' and campaign.id = fixture.campaign_id;
set local session_replication_role = origin;
select throws_ok(
  $$select pg_temp.d3b3_owner_release('blocker')$$,
  '55000', 'CAMPAIGN_RELEASE_INVARIANT_FAILURE',
  'ready_for_print without release evidence fails closed'
);
select ok(
  pg_temp.d3b3_has_no_release_residue('blocker'),
  'ready-without-evidence invariant failure leaves no release or audit'
);
rollback to ready_without_evidence_case;

-- Input, bypass, guard, and evidence/audit separation probes.
select pg_catalog.set_config(
  'request.jwt.claim.sub',
  'd3b30000-0000-0000-0000-000000000001',
  true
);
select throws_ok(
  $$
    select public.release_campaign_to_ready_for_print(
      null,
      (select campaign_id from d3b3_cases where label = 'blocker'),
      pg_catalog.gen_random_uuid()
    )
  $$,
  '22023', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'null organization ID is rejected safely'
);
select throws_ok(
  $$
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      null,
      pg_catalog.gen_random_uuid()
    )
  $$,
  '22023', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'null campaign ID is rejected safely'
);
select throws_ok(
  $$
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      (select campaign_id from d3b3_cases where label = 'blocker'),
      null
    )
  $$,
  '22023', 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
  'null operation ID is rejected safely'
);
select throws_ok(
  $$
    select public.release_campaign_to_ready_for_print(
      'd3b31000-0000-0000-0000-000000000001',
      pg_catalog.gen_random_uuid(),
      pg_catalog.gen_random_uuid()
    )
  $$,
  '22023', 'CAMPAIGN_NOT_FOUND',
  'missing campaign returns only the safe not-found token'
);

set local role authenticated;
select throws_ok(
  $$
    with claim as (select set_config('request.jwt.claim.sub', 'd3b30000-0000-0000-0000-000000000001', true))
    select public.transition_campaign_status(
      'd3b31000-0000-0000-0000-000000000001',
      fixture.campaign_id,
      'ready_for_print'
    ) from claim cross join d3b3_cases as fixture
    where fixture.label = 'blocker'
  $$,
  '55000', 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED',
  'generic transition still rejects the protected production edge'
);
reset role;
select throws_ok(
  $$
    update public.campaigns as campaign
    set status = 'ready_for_print'
    from d3b3_cases as fixture
    where fixture.label = 'blocker'
      and campaign.id = fixture.campaign_id
  $$,
  '55000', 'CAMPAIGN_PRODUCTION_RELEASE_REQUIRED',
  'direct privileged update without evidence is rejected by the guard'
);

savepoint evidence_without_audit_case;
insert into public.campaign_production_releases(
  organization_id, campaign_id, operation_id, source_status,
  target_status, releasing_membership_id
)
select
  'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
  pg_catalog.gen_random_uuid(), 'proofing', 'ready_for_print',
  'd3b32000-0000-0000-0000-000000000001'
from d3b3_cases as fixture where fixture.label = 'blocker';
select is(
  (
    select pg_catalog.count(*)
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    where fixture.label = 'blocker'
      and audit.event_type = 'campaign.production_released'
  ),
  0::bigint,
  'fixture release evidence alone creates no audit event'
);
select lives_ok(
  $$
    update public.campaigns as campaign
    set status = 'ready_for_print'
    from d3b3_cases as fixture
    where fixture.label = 'blocker'
      and campaign.id = fixture.campaign_id
  $$,
  'transition guard permits evidence-first update in the same transaction'
);
rollback to evidence_without_audit_case;

set local role authenticated;
select throws_ok(
  $$
    insert into public.campaign_production_releases(
      organization_id, campaign_id, operation_id, source_status,
      target_status, releasing_membership_id
    )
    select
      'd3b31000-0000-0000-0000-000000000001', fixture.campaign_id,
      pg_catalog.gen_random_uuid(), 'proofing', 'ready_for_print',
      'd3b32000-0000-0000-0000-000000000001'
    from d3b3_cases as fixture where fixture.label = 'blocker'
  $$,
  '42501', null,
  'authenticated has no direct release-evidence mutation path'
);
select throws_ok(
  $$
    update public.campaigns as campaign
    set status = 'ready_for_print'
    from d3b3_cases as fixture
    where fixture.label = 'blocker'
      and campaign.id = fixture.campaign_id
  $$,
  '42501', null,
  'authenticated has no direct campaign mutation path'
);
reset role;

-- The same operation IDs used for all isolated blocker failures remain
-- reusable once the baseline evidence is restored.
select results_eq(
  $$
    select pg_temp.d3b3_owner_release(label)::text
    from (values ('blocker'), ('blocker_two')) as labels(label)
    order by label
  $$,
  array['', '']::text[],
  'failed blocker operations can be retried after correction'
);
select is(
  (
    select pg_catalog.count(*)
    from public.campaign_production_releases as release
    join d3b3_cases as fixture on fixture.campaign_id = release.campaign_id
    where fixture.label in ('blocker', 'blocker_two')
  ),
  2::bigint,
  'corrected blocker retries create one release each'
);
select is(
  (
    select pg_catalog.count(*)
    from public.audit_events as audit
    join d3b3_cases as fixture on fixture.campaign_id = audit.entity_id
    where fixture.label in ('blocker', 'blocker_two')
      and audit.event_type = 'campaign.production_released'
  ),
  2::bigint,
  'corrected blocker retries create one production-release audit each'
);

select ok(
  not exists (
    select 1
    from public.audit_events as audit
    where audit.event_type = 'campaign.production_released'
      and (
        audit.details ? 'operation_id'
        or audit.details ? 'releasing_membership_id'
        or audit.details ? 'advertiser_id'
        or audit.details ? 'waiver_count'
        or audit.details ? 'storage_path'
        or audit.details ? 'primary_blocker'
      )
  ),
  'production-release audits contain none of the forbidden metadata fields'
);
select ok(
  not exists (
    select 1
    from public.audit_events as audit
    join public.campaign_production_releases as release
      on release.campaign_id = audit.entity_id
    where audit.event_type = 'campaign.production_released'
      and audit.actor_user_id is distinct from (
        select membership.user_id
        from public.organization_memberships as membership
        where membership.id = release.releasing_membership_id
      )
  ),
  'audit actor is the trusted user behind the releasing membership'
);

select * from finish();
rollback;

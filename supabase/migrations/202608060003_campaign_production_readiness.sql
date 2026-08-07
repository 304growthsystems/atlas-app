-- Advisory, internal production-readiness calculation for the future locked
-- campaign production-release workflow. This function takes no release locks
-- and its answer is authoritative only for the statement snapshot in which it
-- is evaluated. The future release RPC must lock the complete evidence graph
-- and call this same predicate before it writes release evidence or changes a
-- campaign status.

create function public.calculate_campaign_production_readiness(
  p_org_id uuid,
  p_campaign_id uuid
)
returns table(
  campaign_id uuid,
  campaign_status public.campaign_status,
  configured_slot_count integer,
  actual_slot_count bigint,
  eligible_placement_count bigint,
  artwork_ready_placement_count bigint,
  financially_satisfied_placement_count bigint,
  composition_ready boolean,
  artwork_ready boolean,
  financial_ready boolean,
  overall_ready boolean,
  evidence_conflict_detected boolean,
  primary_blocker text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_campaign public.campaigns;
  v_actual_slot_count bigint;
  v_active_placement_count bigint;
begin
  -- Tenant-scoped lookup deliberately makes a foreign campaign indistinguishable
  -- from a missing campaign. Caller-supplied identity is safe to echo.
  if p_org_id is null or p_campaign_id is null then
    return query select
      p_campaign_id, null::public.campaign_status, null::integer,
      null::bigint, null::bigint, null::bigint, null::bigint,
      false, false, false, false, false, 'CAMPAIGN_NOT_FOUND'::text;
    return;
  end if;

  select campaign.*
  into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id;

  if not found then
    return query select
      p_campaign_id, null::public.campaign_status, null::integer,
      null::bigint, null::bigint, null::bigint, null::bigint,
      false, false, false, false, false, 'CAMPAIGN_NOT_FOUND'::text;
    return;
  end if;

  -- A non-source campaign does not fabricate composition or evidence results.
  if v_campaign.status <> 'proofing' then
    return query select
      v_campaign.id, v_campaign.status, v_campaign.configured_slot_count,
      null::bigint, null::bigint, null::bigint, null::bigint,
      false, false, false, false, false,
      'CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID'::text;
    return;
  end if;

  -- Count by claimed campaign identity before tenant filtering so privileged
  -- cross-tenant corruption cannot disappear from the bounded working set.
  select pg_catalog.count(*)
  into v_actual_slot_count
  from public.campaign_slots as slot
  where slot.campaign_id = p_campaign_id;

  select pg_catalog.count(*)
  into v_active_placement_count
  from public.placements as placement
  where placement.status in ('held', 'reserved', 'confirmed')
    and (
      placement.campaign_id = p_campaign_id
      or exists (
        select 1
        from public.campaign_slots as slot
        where slot.campaign_id = p_campaign_id
          and slot.id = placement.campaign_slot_id
      )
    );

  if v_campaign.configured_slot_count > 500
    or v_actual_slot_count > 500
    or v_active_placement_count > 500
  then
    return query select
      v_campaign.id, v_campaign.status, v_campaign.configured_slot_count,
      v_actual_slot_count, null::bigint, null::bigint, null::bigint,
      false, false, false, false, false,
      'CAMPAIGN_RELEASE_RESOURCE_LIMIT'::text;
    return;
  end if;

  return query
  with
  campaign_facts as (
    select
      (
        v_campaign.configured_slot_count is null
        or v_campaign.configured_slot_count not between 1 and 500
        or v_campaign.mailing_quantity is null
        or v_campaign.mailing_quantity not between 1 and 10000000
        or v_campaign.name is null
        or pg_catalog.char_length(pg_catalog.btrim(v_campaign.name))
          not between 1 and 160
        or v_campaign.territory is null
        or pg_catalog.char_length(pg_catalog.btrim(v_campaign.territory))
          not between 1 and 160
        or v_campaign.product_type is null
        or pg_catalog.char_length(pg_catalog.btrim(v_campaign.product_type))
          not between 1 and 100
        or v_campaign.currency is null
        or v_campaign.currency !~ '^[A-Z]{3}$'
        or v_campaign.publication_date is null
        or v_campaign.sales_deadline is null
        or v_campaign.artwork_deadline is null
        or v_campaign.proof_deadline is null
        or v_campaign.print_deadline is null
        or not pg_catalog.isfinite(v_campaign.publication_date)
        or not pg_catalog.isfinite(v_campaign.sales_deadline)
        or not pg_catalog.isfinite(v_campaign.artwork_deadline)
        or not pg_catalog.isfinite(v_campaign.proof_deadline)
        or not pg_catalog.isfinite(v_campaign.print_deadline)
        or not (
          v_campaign.sales_deadline <= v_campaign.artwork_deadline
          and v_campaign.artwork_deadline <= v_campaign.proof_deadline
          and v_campaign.proof_deadline <= v_campaign.print_deadline
          and v_campaign.print_deadline <= v_campaign.publication_date
        )
        or v_campaign.estimated_printing_cost_cents
          not between 0 and 100000000000
        or v_campaign.estimated_printing_cost_cents is null
        or v_campaign.estimated_postage_cost_cents
          not between 0 and 100000000000
        or v_campaign.estimated_postage_cost_cents is null
        or v_campaign.standard_slot_price_cents
          not between 0 and 100000000000
        or v_campaign.standard_slot_price_cents is null
        or v_campaign.category_exclusivity_enabled is null
      ) as data_invalid
  ),
  claimed_slots as (
    select slot.*
    from public.campaign_slots as slot
    where slot.campaign_id = p_campaign_id
  ),
  slot_rollup as (
    select
      slot.id,
      slot.organization_id,
      slot.campaign_id,
      slot.identifier,
      slot.side_or_section,
      slot.status,
      slot.standard_price_cents,
      slot.currency,
      pg_catalog.count(placement.id) filter (
        where placement.status in ('held', 'reserved', 'confirmed')
      ) as active_count,
      pg_catalog.count(placement.id) filter (
        where placement.status = 'confirmed'
      ) as confirmed_count,
      (pg_catalog.min(placement.id::text) filter (
        where placement.status = 'confirmed'
      ))::uuid as sole_confirmed_placement_id
    from claimed_slots as slot
    left join public.placements as placement
      on placement.campaign_slot_id = slot.id
    group by
      slot.id, slot.organization_id, slot.campaign_id, slot.identifier,
      slot.side_or_section, slot.status, slot.standard_price_cents,
      slot.currency
  ),
  sole_confirmed as (
    select
      rollup.id as exact_slot_id,
      rollup.organization_id as slot_organization_id,
      rollup.campaign_id as slot_campaign_id,
      rollup.identifier,
      rollup.status as slot_status,
      rollup.currency as slot_currency,
      rollup.standard_price_cents,
      placement.*
    from slot_rollup as rollup
    join public.placements as placement
      on placement.id = rollup.sole_confirmed_placement_id
    where rollup.status = 'sold'
      and rollup.active_count = 1
      and rollup.confirmed_count = 1
  ),
  relationship_evaluation as (
    select
      candidate.*,
      ((
        candidate.slot_organization_id = p_org_id
        and candidate.slot_campaign_id = p_campaign_id
        and candidate.organization_id = p_org_id
        and candidate.campaign_id = p_campaign_id
        and candidate.campaign_slot_id = candidate.exact_slot_id
        and candidate.status = 'confirmed'
        and candidate.canceled_at is null
        and candidate.cancellation_reason is null
        and candidate.sale_price_cents between 0 and 100000000000
        and candidate.currency = v_campaign.currency
        and candidate.slot_currency = v_campaign.currency
        and candidate.standard_price_cents between 0 and 100000000000
        and advertiser.id is not null
        and advertiser.organization_id = p_org_id
        and opportunity.id is not null
        and opportunity.organization_id = p_org_id
        and opportunity.advertiser_id = candidate.advertiser_id
        and opportunity.campaign_id = p_campaign_id
        and opportunity.stage = 'won'
        and placement_assignee.id is not null
        and placement_assignee.organization_id = p_org_id
        and opportunity_assignee.id is not null
        and opportunity_assignee.organization_id = p_org_id
        and pg_catalog.lower(pg_catalog.btrim(candidate.category))
          is not distinct from
          pg_catalog.lower(pg_catalog.btrim(advertiser.category))
      ) is true) as relationship_valid,
      advertiser.category as advertiser_category
    from sole_confirmed as candidate
    left join public.advertisers as advertiser
      on advertiser.id = candidate.advertiser_id
    left join public.opportunities as opportunity
      on opportunity.id = candidate.opportunity_id
    left join public.organization_memberships as placement_assignee
      on placement_assignee.id = candidate.assigned_membership_id
    left join public.organization_memberships as opportunity_assignee
      on opportunity_assignee.id = opportunity.assigned_membership_id
  ),
  eligible_placements as (
    select relationship.*
    from relationship_evaluation as relationship
    where relationship.relationship_valid
  ),
  artwork_base as (
    select
      placement.*,
      package_rollup.package_count,
      package.id as artwork_package_id,
      package.organization_id as package_organization_id,
      package.placement_id as package_placement_id,
      package.required_asset_count,
      package.current_version_id,
      version_rollup.version_count,
      version_rollup.distinct_version_number_count,
      version_rollup.lowest_version_number,
      version_rollup.highest_version_number,
      current_version.organization_id as version_organization_id,
      current_version.artwork_package_id as version_package_id,
      current_version.version_number as current_version_number,
      review_rollup.review_count,
      review.id as review_id,
      review.organization_id as review_organization_id,
      review.placement_id as review_placement_id,
      review.artwork_package_id as review_package_id,
      review.artwork_version_id as review_version_id,
      review.decision as review_decision,
      release_rollup.release_count,
      release.id as release_id,
      release.organization_id as release_organization_id,
      release.placement_id as release_placement_id,
      release.artwork_package_id as release_package_id,
      release.artwork_version_id as release_version_id,
      release.approval_review_decision_id as release_review_id
    from eligible_placements as placement
    cross join lateral (
      select
        pg_catalog.count(*) as package_count,
        pg_catalog.min(package.id::text)::uuid as package_id
      from public.artwork_packages as package
      where package.placement_id = placement.id
    ) as package_rollup
    left join public.artwork_packages as package
      on package_rollup.package_count = 1
      and package.id = package_rollup.package_id
    cross join lateral (
      select
        pg_catalog.count(*) as version_count,
        pg_catalog.count(distinct version.version_number)
          as distinct_version_number_count,
        pg_catalog.min(version.version_number) as lowest_version_number,
        pg_catalog.max(version.version_number) as highest_version_number
      from public.artwork_versions as version
      where version.artwork_package_id = package.id
    ) as version_rollup
    left join public.artwork_versions as current_version
      on current_version.id = package.current_version_id
    cross join lateral (
      select
        pg_catalog.count(*) as review_count,
        pg_catalog.min(decision.id::text)::uuid as review_id
      from public.artwork_review_decisions as decision
      where decision.artwork_version_id = package.current_version_id
    ) as review_rollup
    left join public.artwork_review_decisions as review
      on review_rollup.review_count = 1
      and review.id = review_rollup.review_id
    cross join lateral (
      select
        pg_catalog.count(*) as release_count,
        pg_catalog.min(print_release.id::text)::uuid as release_id
      from public.artwork_print_ready_releases as print_release
      where print_release.placement_id = placement.id
        or (
          package.id is not null
          and print_release.artwork_package_id = package.id
        )
    ) as release_rollup
    left join public.artwork_print_ready_releases as release
      on release_rollup.release_count = 1
      and release.id = release_rollup.release_id
  ),
  artwork_evaluation as (
    select
      artwork.id as placement_id,
      (
        artwork.package_count > 1
        or artwork.package_count = 1 and (
          artwork.package_organization_id is distinct from p_org_id
          or artwork.package_placement_id is distinct from artwork.id
          or artwork.required_asset_count is null
          or artwork.required_asset_count not between 1 and 50
        )
        or artwork.version_count > 0 and (
          artwork.lowest_version_number is distinct from 1
          or artwork.distinct_version_number_count <> artwork.version_count
          or artwork.highest_version_number::bigint
            <> artwork.version_count
        )
        or artwork.current_version_id is not null and (
          artwork.version_organization_id is distinct from p_org_id
          or artwork.version_package_id is distinct from artwork.artwork_package_id
          or artwork.current_version_number is null
          or artwork.current_version_number < 1
          or artwork.current_version_number
            is distinct from artwork.highest_version_number
        )
        or exists (
          select 1
          from public.artwork_versions as version
          where version.artwork_package_id = artwork.artwork_package_id
            and (
              version.organization_id is distinct from p_org_id
              or version.version_number < 1
            )
        )
        or artwork.review_count > 1
        or artwork.review_count = 1 and (
          artwork.review_organization_id is distinct from p_org_id
          or artwork.review_placement_id is distinct from artwork.id
          or artwork.review_package_id
            is distinct from artwork.artwork_package_id
          or artwork.review_version_id
            is distinct from artwork.current_version_id
        )
        or artwork.release_count > 1
        or artwork.release_count = 1 and (
          artwork.release_organization_id is distinct from p_org_id
          or artwork.release_placement_id is distinct from artwork.id
          or artwork.release_package_id
            is distinct from artwork.artwork_package_id
          or artwork.release_version_id
            is distinct from artwork.current_version_id
          or artwork.release_review_id is distinct from artwork.review_id
          or artwork.review_decision is distinct from 'approve'
        )
        or artwork.artwork_status = 'print_ready' and (
          artwork.package_count <> 1
          or artwork.current_version_id is null
          or artwork.version_count < 1
          or artwork.review_count <> 1
          or artwork.review_decision is distinct from 'approve'
          or artwork.release_count <> 1
        )
        or artwork.artwork_status <> 'print_ready'
          and artwork.release_count > 0
        or asset_facts.malformed_asset_count > 0
        or asset_facts.cross_linked_asset_count > 0
        or asset_facts.storage_conflict_count > 0
        or artwork.release_count = 1
          and asset_facts.asset_count < artwork.required_asset_count
      ) as has_conflict,
      (
        artwork.artwork_status = 'print_ready'
        and artwork.package_count = 1
        and artwork.package_organization_id = p_org_id
        and artwork.package_placement_id = artwork.id
        and artwork.current_version_id is not null
        and artwork.version_count >= 1
        and artwork.version_organization_id = p_org_id
        and artwork.version_package_id = artwork.artwork_package_id
        and artwork.current_version_number = artwork.highest_version_number
        and artwork.review_count = 1
        and artwork.review_decision = 'approve'
        and artwork.release_count = 1
        and artwork.release_organization_id = p_org_id
        and artwork.release_placement_id = artwork.id
        and artwork.release_package_id = artwork.artwork_package_id
        and artwork.release_version_id = artwork.current_version_id
        and artwork.release_review_id = artwork.review_id
        and asset_facts.asset_count >= artwork.required_asset_count
        and asset_facts.malformed_asset_count = 0
        and asset_facts.cross_linked_asset_count = 0
        and asset_facts.storage_conflict_count = 0
      ) as is_ready
    from artwork_base as artwork
    cross join lateral (
      select
        pg_catalog.count(*) as asset_count,
        pg_catalog.count(*) filter (
          where asset.organization_id is distinct from p_org_id
            or asset.artwork_version_id
              is distinct from artwork.current_version_id
        ) as cross_linked_asset_count,
        pg_catalog.count(*) filter (
          where asset.asset_role is null
            or asset.asset_role !~ '^[a-z][a-z0-9_]{0,79}$'
            or asset.storage_bucket is null
            or pg_catalog.char_length(pg_catalog.btrim(asset.storage_bucket))
              not between 1 and 63
            or asset.storage_bucket !~ '^[a-z0-9][a-z0-9_-]{0,62}$'
            or asset.storage_object_path is null
            or pg_catalog.char_length(
              pg_catalog.btrim(asset.storage_object_path)
            ) not between 1 and 1024
            or asset.storage_object_path ~ '^/'
            or asset.storage_object_path ~ '//'
            or asset.storage_object_path ~ '(^|/)\.\.(/|$)'
            or asset.original_filename is null
            or pg_catalog.char_length(pg_catalog.btrim(asset.original_filename))
              not between 1 and 255
            or asset.original_filename ~ '[\\/[:cntrl:]]'
            or asset.mime_type is null
            or asset.mime_type not in (
              'image/png', 'image/jpeg', 'image/webp',
              'image/svg+xml', 'application/pdf'
            )
            or asset.byte_size is null
            or asset.byte_size not between 1 and 104857600
            or asset.sha256_checksum is not null
              and asset.sha256_checksum !~ '^[0-9a-f]{64}$'
            or asset.metadata is null
            or pg_catalog.jsonb_typeof(asset.metadata) <> 'object'
            or asset.metadata - array[
              'width_px', 'height_px', 'page_count', 'color_space'
            ] <> '{}'::jsonb
        ) as malformed_asset_count,
        pg_catalog.count(*) filter (
          where object.id is null
            or object.metadata is null
            or pg_catalog.jsonb_typeof(object.metadata) <> 'object'
            or not (object.metadata ?& array['size', 'mimetype'])
            or pg_catalog.jsonb_typeof(object.metadata->'size')
              not in ('number', 'string')
            or pg_catalog.jsonb_typeof(object.metadata->'mimetype') <> 'string'
            or (object.metadata->>'size') !~ '^[0-9]+$'
            or pg_catalog.char_length(object.metadata->>'size') > 19
            or case
              when (object.metadata->>'size') ~ '^[0-9]+$'
                and pg_catalog.char_length(object.metadata->>'size') <= 19
              then (object.metadata->>'size')::numeric
                > 9223372036854775807::numeric
                or (object.metadata->>'size')::numeric
                  <> asset.byte_size::numeric
              else true
            end
            or pg_catalog.lower(pg_catalog.btrim(
              object.metadata->>'mimetype'
            )) <> asset.mime_type
        ) as storage_conflict_count
      from public.artwork_assets as asset
      left join storage.objects as object
        on object.bucket_id = asset.storage_bucket
        and object.name = asset.storage_object_path
      where asset.artwork_version_id = artwork.current_version_id
    ) as asset_facts
  ),
  financial_base as (
    select
      placement.*,
      requirement_rollup.requirement_count,
      requirement_rollup.requirement_id as exact_requirement_id,
      requirement.id as requirement_row_id,
      requirement.organization_id as requirement_organization_id,
      requirement.placement_id as requirement_placement_id,
      requirement.advertiser_id as requirement_advertiser_id,
      requirement.campaign_id as requirement_campaign_id,
      requirement.required_amount_cents as requirement_amount,
      requirement.currency as requirement_currency,
      requirement.requirement_basis,
      clearance.payment_requirement_id as calculated_requirement_id,
      clearance.required_amount_cents as calculated_required_amount,
      clearance.currency as calculated_currency,
      clearance.requirement_satisfied as calculated_satisfied,
      clearance.evidence_conflict_detected as calculated_conflict
    from eligible_placements as placement
    cross join lateral (
      select
        pg_catalog.count(*) as requirement_count,
        pg_catalog.min(requirement.id::text)::uuid as requirement_id
      from public.placement_payment_requirements as requirement
      where requirement.placement_id = placement.id
    ) as requirement_rollup
    left join public.placement_payment_requirements as requirement
      on requirement_rollup.requirement_count = 1
      and requirement.id = requirement_rollup.requirement_id
    cross join lateral public.calculate_placement_financial_clearance(
      p_org_id,
      placement.id
    ) as clearance
  ),
  financial_evaluation as (
    select
      financial.id as placement_id,
      financial.requirement_count,
      (
        financial.requirement_count > 1
        or financial.requirement_count = 1 and (
          financial.requirement_organization_id is distinct from p_org_id
          or financial.requirement_placement_id is distinct from financial.id
          or financial.requirement_advertiser_id
            is distinct from financial.advertiser_id
          or financial.requirement_campaign_id
            is distinct from p_campaign_id
          or financial.requirement_amount
            is distinct from financial.sale_price_cents
          or financial.requirement_amount <= 0
          or financial.requirement_currency
            is distinct from financial.currency
          or financial.requirement_basis
            is distinct from 'full_sale_price'
          or financial.calculated_requirement_id
            is distinct from financial.requirement_row_id
          or financial.calculated_required_amount
            is distinct from financial.sale_price_cents
          or financial.calculated_currency is distinct from financial.currency
          or financial.calculated_conflict is not false
        )
        or financial.requirement_count = 0 and (
          exists (
            select 1 from public.payment_allocations as allocation
            where allocation.placement_id = financial.id
          )
          or exists (
            select 1 from public.placement_payment_waivers as waiver
            where waiver.placement_id = financial.id
          )
        )
        or exists (
          select 1
          from public.payment_allocations as allocation
          left join public.payment_receipts as receipt
            on receipt.id = allocation.receipt_id
          left join public.placement_payment_requirements as requirement
            on requirement.id = allocation.payment_requirement_id
          left join public.organization_memberships as allocator
            on allocator.id = allocation.allocated_by_membership_id
          where (
            allocation.placement_id = financial.id
            or allocation.payment_requirement_id
              = financial.exact_requirement_id
          )
            and (
              financial.requirement_count <> 1
              or allocation.organization_id is distinct from p_org_id
              or allocation.payment_requirement_id
                is distinct from financial.exact_requirement_id
              or allocation.placement_id is distinct from financial.id
              or allocation.advertiser_id
                is distinct from financial.advertiser_id
              or allocation.allocated_amount_cents is null
              or allocation.allocated_amount_cents <= 0
              or receipt.id is null
              or receipt.organization_id is distinct from p_org_id
              or receipt.advertiser_id
                is distinct from financial.advertiser_id
              or receipt.currency is distinct from financial.currency
              or receipt.gross_amount_cents is null
              or receipt.gross_amount_cents <= 0
              or receipt.received_at is null
              or requirement.id is null
              or requirement.organization_id is distinct from p_org_id
              or allocator.id is null
              or allocator.organization_id is distinct from p_org_id
            )
        )
        or exists (
          select 1
          from public.payment_allocations as allocation
          join public.payment_receipts as receipt
            on receipt.id = allocation.receipt_id
          where (
            allocation.placement_id = financial.id
            or allocation.payment_requirement_id
              = financial.exact_requirement_id
          )
          and (
            select coalesce(pg_catalog.sum(
              other_allocation.allocated_amount_cents::numeric
            ), 0)
            from public.payment_allocations as other_allocation
            where other_allocation.receipt_id = receipt.id
          ) > receipt.gross_amount_cents::numeric
        )
        or exists (
          select 1
          from public.payment_allocations as allocation
          join public.payment_receipts as receipt
            on receipt.id = allocation.receipt_id
          join public.payment_receipt_clearances as clearance
            on clearance.receipt_id = receipt.id
          left join public.organization_memberships as clearer
            on clearer.id = clearance.cleared_by_membership_id
          where (
            allocation.placement_id = financial.id
            or allocation.payment_requirement_id
              = financial.exact_requirement_id
          )
          and (
            clearance.organization_id is distinct from p_org_id
            or clearance.cleared_at is null
            or clearance.cleared_at < receipt.received_at
            or clearance.cleared_at > pg_catalog.now()
            or clearer.id is null
            or clearer.organization_id is distinct from p_org_id
            or clearance.clearance_reference is not null and (
              clearance.clearance_reference
                <> pg_catalog.btrim(clearance.clearance_reference)
              or pg_catalog.char_length(clearance.clearance_reference)
                not between 1 and 2000
            )
          )
        )
        or exists (
          select 1
          from public.payment_allocations as allocation
          where (
            allocation.placement_id = financial.id
            or allocation.payment_requirement_id
              = financial.exact_requirement_id
          )
          and (
            select pg_catalog.count(*)
            from public.payment_receipt_clearances as clearance
            where clearance.receipt_id = allocation.receipt_id
          ) > 1
        )
        or exists (
          select 1
          from public.payment_allocations as allocation
          join public.payment_allocation_reversals as reversal
            on reversal.payment_allocation_id = allocation.id
          left join public.payment_receipt_clearances as clearance
            on clearance.receipt_id = allocation.receipt_id
          left join public.organization_memberships as recorder
            on recorder.id = reversal.recorded_by_membership_id
          where (
            allocation.placement_id = financial.id
            or allocation.payment_requirement_id
              = financial.exact_requirement_id
          )
          and (
            reversal.organization_id is distinct from p_org_id
            or reversal.reversal_amount_cents is null
            or reversal.reversal_amount_cents <= 0
            or clearance.id is null
            or reversal.effective_at is null
            or reversal.effective_at < clearance.cleared_at
            or reversal.effective_at > pg_catalog.now()
            or recorder.id is null
            or recorder.organization_id is distinct from p_org_id
          )
        )
        or exists (
          select 1
          from public.payment_allocations as allocation
          where (
            allocation.placement_id = financial.id
            or allocation.payment_requirement_id
              = financial.exact_requirement_id
          )
          and (
            select coalesce(pg_catalog.sum(
              reversal.reversal_amount_cents::numeric
            ), 0)
            from public.payment_allocation_reversals as reversal
            where reversal.payment_allocation_id = allocation.id
          ) > allocation.allocated_amount_cents::numeric
        )
        or exists (
          select 1
          from public.placement_payment_waivers as waiver
          left join public.organization_memberships as waiving_membership
            on waiving_membership.id = waiver.waiving_membership_id
          where (
            waiver.placement_id = financial.id
            or waiver.payment_requirement_id = financial.exact_requirement_id
          )
            and (
              financial.requirement_count <> 1
              or waiver.organization_id is distinct from p_org_id
              or waiver.payment_requirement_id
                is distinct from financial.exact_requirement_id
              or waiver.placement_id is distinct from financial.id
              or waiver.advertiser_id
                is distinct from financial.advertiser_id
              or waiver.reason is null
              or waiver.reason <> pg_catalog.btrim(waiver.reason)
              or pg_catalog.char_length(waiver.reason) not between 1 and 2000
              or waiving_membership.id is null
              or waiving_membership.organization_id is distinct from p_org_id
            )
        )
        or (
          select pg_catalog.count(*)
          from public.placement_payment_waivers as waiver
          where waiver.placement_id = financial.id
            or waiver.payment_requirement_id = financial.exact_requirement_id
        ) > 1
      ) as has_conflict,
      (
        financial.requirement_count = 1
        and financial.calculated_requirement_id
          = financial.requirement_row_id
        and financial.calculated_required_amount = financial.sale_price_cents
        and financial.calculated_currency = financial.currency
        and financial.calculated_satisfied
        and not financial.calculated_conflict
      ) as is_ready
    from financial_base as financial
  ),
  aggregate_facts as (
    select
      (select pg_catalog.count(*) from eligible_placements)
        as eligible_count,
      (select pg_catalog.count(*) from artwork_evaluation where is_ready)
        as artwork_ready_count,
      (select pg_catalog.count(*) from financial_evaluation where is_ready)
        as financial_ready_count,
      exists (
        select 1 from artwork_evaluation where has_conflict
      ) as artwork_conflict,
      exists (
        select 1 from artwork_evaluation
        where not has_conflict and not is_ready
      ) as artwork_incomplete,
      exists (
        select 1 from financial_evaluation where has_conflict
      ) as financial_conflict,
      exists (
        select 1 from financial_evaluation
        where not has_conflict and requirement_count = 0
      ) as payment_requirement_missing,
      exists (
        select 1 from financial_evaluation
        where not has_conflict and requirement_count = 1 and not is_ready
      ) as payment_not_satisfied
  ),
  composition_facts as (
    select
      campaign.data_invalid,
      v_actual_slot_count = 0 as no_slots,
      v_actual_slot_count <> v_campaign.configured_slot_count
        as slot_count_mismatch,
      exists (
        select 1 from slot_rollup where status = 'house_ad'
      ) as has_house_ad,
      exists (
        select 1 from slot_rollup
        where status is null
          or status in ('available', 'held', 'reserved', 'unavailable')
      ) as unsupported_slot_state,
      exists (
        select 1 from slot_rollup
        where status = 'sold'
          and active_count <= 1
          and (active_count = 0 or confirmed_count <> 1)
      ) as slot_incomplete,
      exists (
        select 1 from slot_rollup where active_count > 1
      ) or exists (
        select 1
        from public.placements as placement
        where placement.status in ('held', 'reserved', 'confirmed')
          and (
            placement.campaign_id = p_campaign_id
            or exists (
              select 1 from claimed_slots as slot
              where slot.id = placement.campaign_slot_id
            )
          )
          and not exists (
            select 1
            from claimed_slots as slot
            where slot.id = placement.campaign_slot_id
              and placement.campaign_id = p_campaign_id
          )
      ) as placement_conflict,
      exists (
        select 1 from claimed_slots
        where organization_id is distinct from p_org_id
      ) or exists (
        select 1 from relationship_evaluation where not relationship_valid
      ) as relationship_conflict,
      v_campaign.category_exclusivity_enabled and exists (
        select 1
        from eligible_placements as first_placement
        join eligible_placements as second_placement
          on first_placement.id < second_placement.id
          and first_placement.advertiser_id <> second_placement.advertiser_id
          and pg_catalog.lower(pg_catalog.btrim(
            first_placement.advertiser_category
          )) = pg_catalog.lower(pg_catalog.btrim(
            second_placement.advertiser_category
          ))
      ) as category_conflict
    from campaign_facts as campaign
  ),
  readiness as (
    select
      aggregate.*,
      composition.*,
      not (
        composition.data_invalid
        or composition.no_slots
        or composition.slot_count_mismatch
        or composition.has_house_ad
        or composition.unsupported_slot_state
        or composition.slot_incomplete
        or composition.placement_conflict
        or composition.relationship_conflict
        or composition.category_conflict
      ) and aggregate.eligible_count = v_actual_slot_count
        as composition_is_ready
    from aggregate_facts as aggregate
    cross join composition_facts as composition
  )
  select
    v_campaign.id,
    v_campaign.status,
    v_campaign.configured_slot_count,
    v_actual_slot_count,
    readiness.eligible_count,
    readiness.artwork_ready_count,
    readiness.financial_ready_count,
    readiness.composition_is_ready,
    readiness.composition_is_ready
      and readiness.eligible_count > 0
      and readiness.artwork_ready_count = readiness.eligible_count
      and not readiness.artwork_conflict,
    readiness.composition_is_ready
      and readiness.eligible_count > 0
      and readiness.financial_ready_count = readiness.eligible_count
      and not readiness.financial_conflict,
    readiness.composition_is_ready
      and readiness.eligible_count > 0
      and readiness.artwork_ready_count = readiness.eligible_count
      and readiness.financial_ready_count = readiness.eligible_count
      and not readiness.artwork_conflict
      and not readiness.financial_conflict,
    readiness.artwork_conflict or readiness.financial_conflict,
    case
      -- Exact deterministic precedence:
      -- source/resource are returned above; then campaign data, no slots,
      -- count mismatch, House Ad, unsupported state, incomplete finalized slot,
      -- Placement conflict, relationship, category, artwork conflict,
      -- artwork incomplete, finance conflict, missing requirement, unsatisfied.
      when readiness.data_invalid
        then 'CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID'
      when readiness.no_slots
        then 'CAMPAIGN_RELEASE_NO_SLOTS'
      when readiness.slot_count_mismatch
        then 'CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH'
      when readiness.has_house_ad
        then 'CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED'
      when readiness.unsupported_slot_state
        then 'CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE'
      when readiness.slot_incomplete
        then 'CAMPAIGN_RELEASE_SLOT_INCOMPLETE'
      when readiness.placement_conflict
        then 'CAMPAIGN_RELEASE_PLACEMENT_CONFLICT'
      when readiness.relationship_conflict
        then 'CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT'
      when readiness.category_conflict
        then 'CAMPAIGN_RELEASE_CATEGORY_CONFLICT'
      when readiness.artwork_conflict
        then 'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT'
      when readiness.artwork_incomplete
        then 'CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE'
      when readiness.financial_conflict
        then 'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'
      when readiness.payment_requirement_missing
        then 'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING'
      when readiness.payment_not_satisfied
        then 'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED'
      else null::text
    end
  from readiness;
end
$$;

alter function public.calculate_campaign_production_readiness(uuid, uuid)
  owner to postgres;

comment on function public.calculate_campaign_production_readiness(uuid, uuid)
is 'Internal read-only advisory campaign production-readiness predicate. It does not lock evidence or preserve readiness after return. Blocker precedence is CAMPAIGN_NOT_FOUND; CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID; CAMPAIGN_RELEASE_RESOURCE_LIMIT; CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID; CAMPAIGN_RELEASE_NO_SLOTS; CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH; CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED; CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE; CAMPAIGN_RELEASE_SLOT_INCOMPLETE; CAMPAIGN_RELEASE_PLACEMENT_CONFLICT; CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT; CAMPAIGN_RELEASE_CATEGORY_CONFLICT; CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT; CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE; CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT; CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING; CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED; null when ready.';

revoke all on function public.calculate_campaign_production_readiness(uuid, uuid)
  from public, anon, authenticated, service_role;

create function public.release_campaign_to_ready_for_print(
  p_org_id uuid,
  p_campaign_id uuid,
  p_operation_id uuid
)
returns table(
  campaign_id uuid,
  previous_status public.campaign_status,
  current_status public.campaign_status,
  production_release_id uuid,
  released_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_membership_id uuid;
  v_actor_role public.organization_role;
  v_actor_membership_count integer;
  v_campaign public.campaigns;
  v_existing_operation public.campaign_production_releases;
  v_existing_campaign public.campaign_production_releases;
  v_readiness record;
  v_readiness_row_count integer := 0;
  v_release_id uuid := pg_catalog.gen_random_uuid();
  v_released_at timestamptz := pg_catalog.transaction_timestamp();
  v_changed_count integer;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null
    or p_campaign_id is null
    or p_operation_id is null
  then
    raise exception using
      errcode = '22023',
      message = 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID';
  end if;

  -- Resolve exactly one active, selected, tenant-scoped membership before any
  -- business row is disclosed. The second lookup locks every trusted context
  -- row after the ambiguity check has passed.
  select pg_catalog.count(*)
  into v_actor_membership_count
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id
    and membership.user_id = v_actor_user_id
    and membership.status = 'active';

  if v_actor_membership_count <> 1 then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID';
  end if;

  select membership.id, membership.role
  into v_actor_membership_id, v_actor_role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
  join public.profiles as profile
    on profile.id = membership.user_id
  where membership.organization_id = p_org_id
    and membership.user_id = v_actor_user_id
    and membership.status = 'active'
    and organization.status = 'active'
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  for share of membership, organization, profile;

  if not found then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID';
  end if;

  if v_actor_role not in ('owner', 'administrator', 'designer') then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_RELEASE_NOT_AUTHORIZED';
  end if;

  -- This is the repository's accepted deterministic operation-lock convention.
  -- It serializes the organization/operation no-row-yet replay case, while the
  -- campaign row and unique constraints remain independently authoritative.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'campaign_production_release_operation:'
        || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select campaign.*
  into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'CAMPAIGN_NOT_FOUND';
  end if;

  -- Replay is resolved only after the campaign aggregate is locked. An exact
  -- replay returns the immutable historical proofing-to-ready result even if
  -- the campaign has since advanced or been canceled.
  select release.*
  into v_existing_operation
  from public.campaign_production_releases as release
  where release.organization_id = p_org_id
    and release.operation_id = p_operation_id
  for update;

  if found then
    if v_existing_operation.campaign_id is distinct from p_campaign_id then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_RELEASE_OPERATION_CONFLICT';
    end if;

    return query
    select
      v_existing_operation.campaign_id,
      v_existing_operation.source_status,
      v_existing_operation.target_status,
      v_existing_operation.id,
      v_existing_operation.released_at,
      true;
    return;
  end if;

  select release.*
  into v_existing_campaign
  from public.campaign_production_releases as release
  where release.organization_id = p_org_id
    and release.campaign_id = p_campaign_id
  for update;

  if found then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_ALREADY_RELEASED';
  end if;

  if v_campaign.status = 'ready_for_print' then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_RELEASE_INVARIANT_FAILURE';
  end if;

  if v_campaign.status <> 'proofing' then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID';
  end if;

  -- Readiness-sensitive locks use one deterministic aggregate order:
  -- campaign -> slots -> active Placements -> Opportunities -> artwork graph
  -- -> financial graph -> exact Storage objects. Parent aggregate locks also
  -- serialize accepted workflows that may create new child evidence.
  perform 1
  from public.campaign_slots as slot
  where slot.campaign_id = p_campaign_id
  order by slot.id
  for update;

  perform 1
  from public.placements as placement
  where placement.status in ('held', 'reserved', 'confirmed')
    and (
      placement.campaign_id = p_campaign_id
      or placement.campaign_slot_id in (
        select slot.id
        from public.campaign_slots as slot
        where slot.campaign_id = p_campaign_id
      )
    )
  order by placement.id
  for update;

  perform 1
  from public.opportunities as opportunity
  where opportunity.id in (
    select placement.opportunity_id
    from public.placements as placement
    where placement.status in ('held', 'reserved', 'confirmed')
      and (
        placement.campaign_id = p_campaign_id
        or placement.campaign_slot_id in (
          select slot.id
          from public.campaign_slots as slot
          where slot.campaign_id = p_campaign_id
        )
      )
  )
  order by opportunity.id
  for update;

  perform 1
  from public.artwork_packages as package
  where package.placement_id in (
    select placement.id
    from public.placements as placement
    where placement.status in ('held', 'reserved', 'confirmed')
      and (
        placement.campaign_id = p_campaign_id
        or placement.campaign_slot_id in (
          select slot.id
          from public.campaign_slots as slot
          where slot.campaign_id = p_campaign_id
        )
      )
  )
  order by package.id
  for update;

  perform 1
  from public.artwork_versions as version
  where version.artwork_package_id in (
    select package.id
    from public.artwork_packages as package
    where package.placement_id in (
      select placement.id
      from public.placements as placement
      where placement.status in ('held', 'reserved', 'confirmed')
        and (
          placement.campaign_id = p_campaign_id
          or placement.campaign_slot_id in (
            select slot.id
            from public.campaign_slots as slot
            where slot.campaign_id = p_campaign_id
          )
        )
    )
  )
  order by version.id
  for update;

  perform 1
  from public.artwork_review_decisions as decision
  where decision.artwork_version_id in (
    select version.id
    from public.artwork_versions as version
    where version.artwork_package_id in (
      select package.id
      from public.artwork_packages as package
      where package.placement_id in (
        select placement.id
        from public.placements as placement
        where placement.status in ('held', 'reserved', 'confirmed')
          and (
            placement.campaign_id = p_campaign_id
            or placement.campaign_slot_id in (
              select slot.id
              from public.campaign_slots as slot
              where slot.campaign_id = p_campaign_id
            )
          )
      )
    )
  )
  order by decision.id
  for update;

  perform 1
  from public.artwork_print_ready_releases as print_release
  where print_release.placement_id in (
    select placement.id
    from public.placements as placement
    where placement.status in ('held', 'reserved', 'confirmed')
      and (
        placement.campaign_id = p_campaign_id
        or placement.campaign_slot_id in (
          select slot.id
          from public.campaign_slots as slot
          where slot.campaign_id = p_campaign_id
        )
      )
  )
    or print_release.artwork_package_id in (
      select package.id
      from public.artwork_packages as package
      where package.placement_id in (
        select placement.id
        from public.placements as placement
        where placement.status in ('held', 'reserved', 'confirmed')
          and (
            placement.campaign_id = p_campaign_id
            or placement.campaign_slot_id in (
              select slot.id
              from public.campaign_slots as slot
              where slot.campaign_id = p_campaign_id
            )
          )
      )
    )
  order by print_release.id
  for update;

  perform 1
  from public.artwork_assets as asset
  where asset.artwork_version_id in (
    select version.id
    from public.artwork_versions as version
    where version.artwork_package_id in (
      select package.id
      from public.artwork_packages as package
      where package.placement_id in (
        select placement.id
        from public.placements as placement
        where placement.status in ('held', 'reserved', 'confirmed')
          and (
            placement.campaign_id = p_campaign_id
            or placement.campaign_slot_id in (
              select slot.id
              from public.campaign_slots as slot
              where slot.campaign_id = p_campaign_id
            )
          )
      )
    )
  )
  order by asset.id
  for update;

  perform 1
  from public.placement_payment_requirements as requirement
  where requirement.placement_id in (
    select placement.id
    from public.placements as placement
    where placement.status in ('held', 'reserved', 'confirmed')
      and (
        placement.campaign_id = p_campaign_id
        or placement.campaign_slot_id in (
          select slot.id
          from public.campaign_slots as slot
          where slot.campaign_id = p_campaign_id
        )
      )
  )
  order by requirement.id
  for update;

  perform 1
  from public.payment_receipts as receipt
  where receipt.id in (
    select allocation.receipt_id
    from public.payment_allocations as allocation
    where allocation.placement_id in (
      select placement.id
      from public.placements as placement
      where placement.status in ('held', 'reserved', 'confirmed')
        and (
          placement.campaign_id = p_campaign_id
          or placement.campaign_slot_id in (
            select slot.id
            from public.campaign_slots as slot
            where slot.campaign_id = p_campaign_id
          )
        )
    )
      or allocation.payment_requirement_id in (
        select requirement.id
        from public.placement_payment_requirements as requirement
        where requirement.placement_id in (
          select placement.id
          from public.placements as placement
          where placement.status in ('held', 'reserved', 'confirmed')
            and (
              placement.campaign_id = p_campaign_id
              or placement.campaign_slot_id in (
                select slot.id
                from public.campaign_slots as slot
                where slot.campaign_id = p_campaign_id
              )
            )
        )
      )
  )
  order by receipt.id
  for update;

  perform 1
  from public.payment_receipt_clearances as clearance
  where clearance.receipt_id in (
    select allocation.receipt_id
    from public.payment_allocations as allocation
    where allocation.placement_id in (
      select placement.id
      from public.placements as placement
      where placement.status in ('held', 'reserved', 'confirmed')
        and (
          placement.campaign_id = p_campaign_id
          or placement.campaign_slot_id in (
            select slot.id
            from public.campaign_slots as slot
            where slot.campaign_id = p_campaign_id
          )
        )
    )
      or allocation.payment_requirement_id in (
        select requirement.id
        from public.placement_payment_requirements as requirement
        where requirement.placement_id in (
          select placement.id
          from public.placements as placement
          where placement.status in ('held', 'reserved', 'confirmed')
            and (
              placement.campaign_id = p_campaign_id
              or placement.campaign_slot_id in (
                select slot.id
                from public.campaign_slots as slot
                where slot.campaign_id = p_campaign_id
              )
            )
        )
      )
  )
  order by clearance.receipt_id, clearance.id
  for update;

  perform 1
  from public.payment_allocations as allocation
  where allocation.placement_id in (
    select placement.id
    from public.placements as placement
    where placement.status in ('held', 'reserved', 'confirmed')
      and (
        placement.campaign_id = p_campaign_id
        or placement.campaign_slot_id in (
          select slot.id
          from public.campaign_slots as slot
          where slot.campaign_id = p_campaign_id
        )
      )
  )
    or allocation.payment_requirement_id in (
      select requirement.id
      from public.placement_payment_requirements as requirement
      where requirement.placement_id in (
        select placement.id
        from public.placements as placement
        where placement.status in ('held', 'reserved', 'confirmed')
          and (
            placement.campaign_id = p_campaign_id
            or placement.campaign_slot_id in (
              select slot.id
              from public.campaign_slots as slot
              where slot.campaign_id = p_campaign_id
            )
          )
      )
    )
  order by allocation.id
  for update;

  perform 1
  from public.payment_allocation_reversals as reversal
  where reversal.payment_allocation_id in (
    select allocation.id
    from public.payment_allocations as allocation
    where allocation.placement_id in (
      select placement.id
      from public.placements as placement
      where placement.status in ('held', 'reserved', 'confirmed')
        and (
          placement.campaign_id = p_campaign_id
          or placement.campaign_slot_id in (
            select slot.id
            from public.campaign_slots as slot
            where slot.campaign_id = p_campaign_id
          )
        )
    )
      or allocation.payment_requirement_id in (
        select requirement.id
        from public.placement_payment_requirements as requirement
        where requirement.placement_id in (
          select placement.id
          from public.placements as placement
          where placement.status in ('held', 'reserved', 'confirmed')
            and (
              placement.campaign_id = p_campaign_id
              or placement.campaign_slot_id in (
                select slot.id
                from public.campaign_slots as slot
                where slot.campaign_id = p_campaign_id
              )
            )
        )
      )
  )
  order by reversal.payment_allocation_id, reversal.id
  for update;

  perform 1
  from public.placement_payment_waivers as waiver
  where waiver.placement_id in (
    select placement.id
    from public.placements as placement
    where placement.status in ('held', 'reserved', 'confirmed')
      and (
        placement.campaign_id = p_campaign_id
        or placement.campaign_slot_id in (
          select slot.id
          from public.campaign_slots as slot
          where slot.campaign_id = p_campaign_id
        )
      )
  )
    or waiver.payment_requirement_id in (
      select requirement.id
      from public.placement_payment_requirements as requirement
      where requirement.placement_id in (
        select placement.id
        from public.placements as placement
        where placement.status in ('held', 'reserved', 'confirmed')
          and (
            placement.campaign_id = p_campaign_id
            or placement.campaign_slot_id in (
              select slot.id
              from public.campaign_slots as slot
              where slot.campaign_id = p_campaign_id
            )
          )
      )
    )
  order by waiver.id
  for update;

  perform 1
  from storage.objects as object
  where (object.bucket_id, object.name) in (
    select asset.storage_bucket, asset.storage_object_path
    from public.artwork_assets as asset
    where asset.artwork_version_id in (
      select version.id
      from public.artwork_versions as version
      where version.artwork_package_id in (
        select package.id
        from public.artwork_packages as package
        where package.placement_id in (
          select placement.id
          from public.placements as placement
          where placement.status in ('held', 'reserved', 'confirmed')
            and (
              placement.campaign_id = p_campaign_id
              or placement.campaign_slot_id in (
                select slot.id
                from public.campaign_slots as slot
                where slot.campaign_id = p_campaign_id
              )
            )
        )
      )
    )
  )
  order by object.bucket_id, object.name
  for share;

  -- Consume exactly one authoritative readiness row and fail closed on any
  -- malformed, contradictory, or unknown result contract.
  for v_readiness in
    select readiness.*
    from public.calculate_campaign_production_readiness(
      p_org_id,
      p_campaign_id
    ) as readiness
  loop
    v_readiness_row_count := v_readiness_row_count + 1;
    if v_readiness_row_count > 1 then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_RELEASE_INVARIANT_FAILURE';
    end if;
  end loop;

  if v_readiness_row_count <> 1
    or v_readiness.campaign_id is distinct from p_campaign_id
    or v_readiness.campaign_status is distinct from 'proofing'
    or v_readiness.composition_ready is null
    or v_readiness.artwork_ready is null
    or v_readiness.financial_ready is null
    or v_readiness.overall_ready is null
    or v_readiness.evidence_conflict_detected is null
    or v_readiness.actual_slot_count is null
    or v_readiness.actual_slot_count < 0
    or v_readiness.overall_ready is distinct from (
      v_readiness.composition_ready
      and v_readiness.artwork_ready
      and v_readiness.financial_ready
    )
    or v_readiness.overall_ready
      is distinct from (v_readiness.primary_blocker is null)
    or v_readiness.overall_ready and (
      v_readiness.evidence_conflict_detected
      or v_readiness.configured_slot_count is null
      or v_readiness.configured_slot_count not between 1 and 500
      or v_readiness.actual_slot_count < 1
      or v_readiness.eligible_placement_count
        is distinct from v_readiness.actual_slot_count
      or v_readiness.artwork_ready_placement_count
        is distinct from v_readiness.eligible_placement_count
      or v_readiness.financially_satisfied_placement_count
        is distinct from v_readiness.eligible_placement_count
    )
    or v_readiness.primary_blocker is distinct from
      'CAMPAIGN_RELEASE_RESOURCE_LIMIT'
      and (
        v_readiness.eligible_placement_count is null
        or v_readiness.artwork_ready_placement_count is null
        or v_readiness.financially_satisfied_placement_count is null
        or v_readiness.eligible_placement_count < 0
        or v_readiness.artwork_ready_placement_count < 0
        or v_readiness.financially_satisfied_placement_count < 0
        or v_readiness.eligible_placement_count
          > v_readiness.actual_slot_count
        or v_readiness.artwork_ready_placement_count
          > v_readiness.eligible_placement_count
        or v_readiness.financially_satisfied_placement_count
          > v_readiness.eligible_placement_count
      )
    or v_readiness.evidence_conflict_detected is distinct from
      coalesce(
        v_readiness.primary_blocker in (
          'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT',
          'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'
        ),
        false
      )
    or v_readiness.primary_blocker is not null
      and v_readiness.primary_blocker not in (
        'CAMPAIGN_NOT_FOUND',
        'CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID',
        'CAMPAIGN_RELEASE_RESOURCE_LIMIT',
        'CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID',
        'CAMPAIGN_RELEASE_NO_SLOTS',
        'CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH',
        'CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED',
        'CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE',
        'CAMPAIGN_RELEASE_SLOT_INCOMPLETE',
        'CAMPAIGN_RELEASE_PLACEMENT_CONFLICT',
        'CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT',
        'CAMPAIGN_RELEASE_CATEGORY_CONFLICT',
        'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT',
        'CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE',
        'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT',
        'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING',
        'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED'
      )
  then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_RELEASE_INVARIANT_FAILURE';
  end if;

  if not v_readiness.overall_ready then
    raise exception using
      errcode = '55000',
      message = v_readiness.primary_blocker;
  end if;

  insert into public.campaign_production_releases(
    id,
    organization_id,
    campaign_id,
    operation_id,
    source_status,
    target_status,
    released_at,
    releasing_membership_id
  ) values (
    v_release_id,
    p_org_id,
    p_campaign_id,
    p_operation_id,
    'proofing',
    'ready_for_print',
    v_released_at,
    v_actor_membership_id
  );

  update public.campaigns as campaign
  set status = 'ready_for_print'
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id
    and campaign.status = 'proofing';
  get diagnostics v_changed_count = row_count;

  if v_changed_count <> 1 then
    raise exception using
      errcode = '40001',
      message = 'CAMPAIGN_RELEASE_CONCURRENT_STATE_CHANGE';
  end if;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  ) values (
    p_org_id,
    v_actor_user_id,
    'campaign.production_released',
    'campaign',
    p_campaign_id,
    pg_catalog.jsonb_build_object(
      'production_release_id', v_release_id,
      'previous_status', 'proofing',
      'current_status', 'ready_for_print',
      'campaign_slot_count', v_readiness.actual_slot_count,
      'eligible_placement_count', v_readiness.eligible_placement_count,
      'artwork_ready_placement_count',
        v_readiness.artwork_ready_placement_count,
      'financially_satisfied_placement_count',
        v_readiness.financially_satisfied_placement_count
    )
  );

  return query
  select
    p_campaign_id,
    'proofing'::public.campaign_status,
    'ready_for_print'::public.campaign_status,
    v_release_id,
    v_released_at,
    false;
exception
  when unique_violation then
    -- A concurrent winner is classified only from the two authoritative
    -- organization-scoped unique identities. No constraint name is exposed.
    select release.*
    into v_existing_operation
    from public.campaign_production_releases as release
    where release.organization_id = p_org_id
      and release.operation_id = p_operation_id;

    if found then
      if v_existing_operation.campaign_id is distinct from p_campaign_id then
        raise exception using
          errcode = '55000',
          message = 'CAMPAIGN_RELEASE_OPERATION_CONFLICT';
      end if;

      return query
      select
        v_existing_operation.campaign_id,
        v_existing_operation.source_status,
        v_existing_operation.target_status,
        v_existing_operation.id,
        v_existing_operation.released_at,
        true;
      return;
    end if;

    if exists (
      select 1
      from public.campaign_production_releases as release
      where release.organization_id = p_org_id
        and release.campaign_id = p_campaign_id
    ) then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_ALREADY_RELEASED';
    end if;

    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_RELEASE_INVARIANT_FAILURE';
  when serialization_failure or deadlock_detected then
    raise exception using
      errcode = '40001',
      message = 'CAMPAIGN_RELEASE_CONCURRENT_STATE_CHANGE';
  when others then
    if sqlerrm in (
      'AUTH_REQUIRED',
      'CAMPAIGN_RELEASE_NOT_AUTHORIZED',
      'CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID',
      'CAMPAIGN_NOT_FOUND',
      'CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID',
      'CAMPAIGN_ALREADY_RELEASED',
      'CAMPAIGN_RELEASE_OPERATION_CONFLICT',
      'CAMPAIGN_RELEASE_NO_SLOTS',
      'CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH',
      'CAMPAIGN_RELEASE_SLOT_INCOMPLETE',
      'CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE',
      'CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED',
      'CAMPAIGN_RELEASE_PLACEMENT_CONFLICT',
      'CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT',
      'CAMPAIGN_RELEASE_CATEGORY_CONFLICT',
      'CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID',
      'CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE',
      'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT',
      'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING',
      'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED',
      'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT',
      'CAMPAIGN_RELEASE_RESOURCE_LIMIT',
      'CAMPAIGN_RELEASE_CONCURRENT_STATE_CHANGE',
      'CAMPAIGN_RELEASE_INVARIANT_FAILURE'
    ) then
      raise;
    end if;

    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_RELEASE_INVARIANT_FAILURE';
end
$$;

alter function public.release_campaign_to_ready_for_print(uuid, uuid, uuid)
  owner to postgres;

comment on function public.release_campaign_to_ready_for_print(
  uuid,
  uuid,
  uuid
) is
  'Atomically records and applies one replay-safe campaign production release.';

revoke all on function public.release_campaign_to_ready_for_print(
  uuid,
  uuid,
  uuid
) from public, anon, authenticated, service_role;

grant execute on function public.release_campaign_to_ready_for_print(
  uuid,
  uuid,
  uuid
) to authenticated;

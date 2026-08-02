create function public.list_placement_financial_statuses(
  p_org_id uuid
)
returns table(
  placement_id uuid,
  advertiser_id uuid,
  advertiser_name text,
  campaign_id uuid,
  campaign_name text,
  campaign_status public.campaign_status,
  campaign_slot_id uuid,
  slot_identifier text,
  placement_status public.placement_status,
  sale_price_cents bigint,
  currency text,
  payment_requirement_id uuid,
  requirement_present boolean,
  required_amount_cents bigint,
  gross_allocated_amount_cents bigint,
  cleared_allocated_amount_cents bigint,
  reversed_amount_cents bigint,
  net_cleared_allocated_amount_cents bigint,
  full_waiver_present boolean,
  requirement_satisfied boolean,
  evidence_conflict_detected boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_membership_count integer;
  v_actor_role public.organization_role;
  v_candidate_count bigint;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null then
    raise exception using errcode = '22023', message = 'FINANCIAL_READ_INVALID';
  end if;

  select
    pg_catalog.count(*),
    pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_actor_role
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

  if v_membership_count <> 1
    or v_actor_role not in ('owner', 'administrator', 'finance')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select pg_catalog.count(*)
  into v_candidate_count
  from public.placements as placement
  where placement.organization_id = p_org_id
    and (
      placement.status in ('reserved', 'confirmed')
      or exists (
        select 1
        from public.placement_payment_requirements as requirement
        where requirement.placement_id = placement.id
      )
      or exists (
        select 1
        from public.payment_allocations as allocation
        where allocation.placement_id = placement.id
      )
      or exists (
        select 1
        from public.placement_payment_waivers as waiver
        where waiver.placement_id = placement.id
      )
    );

  if v_candidate_count > 2000 then
    raise exception using
      errcode = '54000',
      message = 'FINANCIAL_READ_RESULT_LIMIT_EXCEEDED';
  end if;

  -- Missing tenant-local identity rows are not allowed to disappear through joins.
  if exists (
    select 1
    from public.placements as placement
    left join public.advertisers as advertiser
      on advertiser.organization_id = placement.organization_id
      and advertiser.id = placement.advertiser_id
    left join public.campaigns as campaign
      on campaign.organization_id = placement.organization_id
      and campaign.id = placement.campaign_id
    left join public.campaign_slots as slot
      on slot.organization_id = placement.organization_id
      and slot.campaign_id = placement.campaign_id
      and slot.id = placement.campaign_slot_id
    where placement.organization_id = p_org_id
      and (
        placement.status in ('reserved', 'confirmed')
        or exists (
          select 1 from public.placement_payment_requirements as requirement
          where requirement.placement_id = placement.id
        )
        or exists (
          select 1 from public.payment_allocations as allocation
          where allocation.placement_id = placement.id
        )
        or exists (
          select 1 from public.placement_payment_waivers as waiver
          where waiver.placement_id = placement.id
        )
      )
      and (
        advertiser.id is null
        or campaign.id is null
        or slot.id is null
        or campaign.currency is distinct from placement.currency
        or slot.currency is distinct from placement.currency
      )
  ) then
    raise exception using
      errcode = '55000',
      message = 'FINANCIAL_READ_EVIDENCE_CONFLICT';
  end if;

  return query
  with candidates as (
    select
      placement.*,
      advertiser.name as safe_advertiser_name,
      campaign.name as safe_campaign_name,
      campaign.status as safe_campaign_status,
      campaign.publication_date,
      slot.identifier as safe_slot_identifier
    from public.placements as placement
    join public.advertisers as advertiser
      on advertiser.organization_id = placement.organization_id
      and advertiser.id = placement.advertiser_id
    join public.campaigns as campaign
      on campaign.organization_id = placement.organization_id
      and campaign.id = placement.campaign_id
    join public.campaign_slots as slot
      on slot.organization_id = placement.organization_id
      and slot.campaign_id = placement.campaign_id
      and slot.id = placement.campaign_slot_id
    where placement.organization_id = p_org_id
      and (
        placement.status in ('reserved', 'confirmed')
        or exists (
          select 1 from public.placement_payment_requirements as requirement
          where requirement.placement_id = placement.id
        )
        or exists (
          select 1 from public.payment_allocations as allocation
          where allocation.placement_id = placement.id
        )
        or exists (
          select 1 from public.placement_payment_waivers as waiver
          where waiver.placement_id = placement.id
        )
      )
  ),
  requirement_rollup as (
    select
      candidate.id as placement_id,
      pg_catalog.count(requirement.id) as requirement_count,
      pg_catalog.min(requirement.id::text)::uuid as exact_requirement_id
    from candidates as candidate
    left join public.placement_payment_requirements as requirement
      on requirement.organization_id = p_org_id
      and requirement.placement_id = candidate.id
    group by candidate.id
  )
  select
    candidate.id,
    candidate.advertiser_id,
    candidate.safe_advertiser_name,
    candidate.campaign_id,
    candidate.safe_campaign_name,
    candidate.safe_campaign_status,
    candidate.campaign_slot_id,
    candidate.safe_slot_identifier,
    candidate.status,
    candidate.sale_price_cents,
    candidate.currency,
    case when rollup.requirement_count = 1
      then clearance.payment_requirement_id else null::uuid end,
    rollup.requirement_count > 0,
    case when rollup.requirement_count = 1
      then clearance.required_amount_cents else null::bigint end,
    case when rollup.requirement_count = 1
      then clearance.gross_allocated_amount_cents else 0::bigint end,
    case when rollup.requirement_count = 1
      then clearance.cleared_allocated_amount_cents else 0::bigint end,
    case when rollup.requirement_count = 1
      then clearance.reversed_amount_cents else 0::bigint end,
    case when rollup.requirement_count = 1
      then clearance.net_cleared_allocated_amount_cents else 0::bigint end,
    case when rollup.requirement_count = 1
      then clearance.full_waiver_present else false end,
    case
      when conflict.has_conflict then false
      when rollup.requirement_count = 1 then clearance.requirement_satisfied
      else false
    end,
    conflict.has_conflict
  from candidates as candidate
  join requirement_rollup as rollup on rollup.placement_id = candidate.id
  left join lateral public.calculate_placement_financial_clearance(
    p_org_id,
    candidate.id
  ) as clearance on rollup.requirement_count = 1
  cross join lateral (
    select (
      rollup.requirement_count > 1
      or coalesce(clearance.evidence_conflict_detected, false)
      or exists (
        select 1
        from public.placement_payment_requirements as requirement
        where requirement.placement_id = candidate.id
          and (
            requirement.organization_id <> p_org_id
            or requirement.advertiser_id <> candidate.advertiser_id
            or requirement.campaign_id <> candidate.campaign_id
            or requirement.currency <> candidate.currency
            or requirement.required_amount_cents <> candidate.sale_price_cents
            or requirement.required_amount_cents <= 0
            or requirement.requirement_basis <> 'full_sale_price'
          )
      )
      or exists (
        select 1
        from public.payment_allocations as allocation
        left join public.payment_receipts as receipt
          on receipt.id = allocation.receipt_id
        left join public.placement_payment_requirements as requirement
          on requirement.id = allocation.payment_requirement_id
        where allocation.placement_id = candidate.id
          and (
            rollup.requirement_count <> 1
            or allocation.organization_id <> p_org_id
            or allocation.payment_requirement_id <> rollup.exact_requirement_id
            or allocation.advertiser_id <> candidate.advertiser_id
            or receipt.id is null
            or receipt.organization_id <> p_org_id
            or receipt.advertiser_id <> candidate.advertiser_id
            or requirement.id is null
            or requirement.organization_id <> p_org_id
            or receipt.currency <> requirement.currency
          )
      )
      or exists (
        select 1
        from public.payment_allocations as allocation
        join public.payment_receipts as receipt on receipt.id = allocation.receipt_id
        where allocation.placement_id = candidate.id
          and (
            select coalesce(pg_catalog.sum(other_allocation.allocated_amount_cents::numeric), 0)
            from public.payment_allocations as other_allocation
            where other_allocation.receipt_id = receipt.id
          ) > receipt.gross_amount_cents::numeric
      )
      or exists (
        select 1
        from public.payment_allocations as allocation
        join public.payment_receipts as receipt on receipt.id = allocation.receipt_id
        join public.payment_receipt_clearances as receipt_clearance
          on receipt_clearance.receipt_id = receipt.id
        where allocation.placement_id = candidate.id
          and (
            receipt_clearance.organization_id <> p_org_id
            or receipt_clearance.cleared_at < receipt.received_at
            or receipt_clearance.cleared_at > pg_catalog.now()
            or receipt_clearance.clearance_reference is not null
              and (
                receipt_clearance.clearance_reference
                  <> pg_catalog.btrim(receipt_clearance.clearance_reference)
                or pg_catalog.char_length(receipt_clearance.clearance_reference)
                  not between 1 and 2000
              )
          )
      )
      or exists (
        select 1
        from public.payment_allocations as allocation
        where allocation.placement_id = candidate.id
          and (
            select pg_catalog.count(*)
            from public.payment_receipt_clearances as receipt_clearance
            where receipt_clearance.receipt_id = allocation.receipt_id
          ) > 1
      )
      or exists (
        select 1
        from public.payment_allocations as allocation
        join public.payment_allocation_reversals as reversal
          on reversal.payment_allocation_id = allocation.id
        left join public.payment_receipt_clearances as receipt_clearance
          on receipt_clearance.receipt_id = allocation.receipt_id
        where allocation.placement_id = candidate.id
          and (
            reversal.organization_id <> p_org_id
            or receipt_clearance.id is null
            or reversal.effective_at < receipt_clearance.cleared_at
            or reversal.effective_at > pg_catalog.now()
          )
      )
      or exists (
        select 1
        from public.placement_payment_waivers as waiver
        where waiver.placement_id = candidate.id
          and (
            rollup.requirement_count <> 1
            or waiver.organization_id <> p_org_id
            or waiver.payment_requirement_id <> rollup.exact_requirement_id
            or waiver.advertiser_id <> candidate.advertiser_id
          )
      )
    ) as has_conflict
  ) as conflict
  order by
    candidate.publication_date desc,
    candidate.safe_campaign_name,
    candidate.safe_slot_identifier,
    candidate.id;
end
$$;

alter function public.list_placement_financial_statuses(uuid) owner to postgres;
revoke all on function public.list_placement_financial_statuses(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.list_placement_financial_statuses(uuid)
  to authenticated;

create function public.list_payment_receipt_summaries(
  p_org_id uuid
)
returns table(
  receipt_id uuid,
  advertiser_id uuid,
  advertiser_name text,
  gross_amount_cents bigint,
  currency text,
  payment_method text,
  received_at timestamptz,
  cleared boolean,
  cleared_at timestamptz,
  total_allocated_amount_cents bigint,
  remaining_allocatable_amount_cents bigint,
  allocation_count bigint
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_membership_count integer;
  v_actor_role public.organization_role;
  v_candidate_count bigint;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'FINANCIAL_READ_INVALID';
  end if;

  select pg_catalog.count(*),
    pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_actor_role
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

  if v_membership_count <> 1
    or v_actor_role not in ('owner', 'administrator', 'finance')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select pg_catalog.count(*) into v_candidate_count
  from public.payment_receipts as receipt
  where receipt.organization_id = p_org_id;

  if v_candidate_count > 2000 then
    raise exception using errcode = '54000',
      message = 'FINANCIAL_READ_RESULT_LIMIT_EXCEEDED';
  end if;

  if exists (
    select 1
    from public.payment_receipts as receipt
    left join public.advertisers as advertiser
      on advertiser.organization_id = receipt.organization_id
      and advertiser.id = receipt.advertiser_id
    where receipt.organization_id = p_org_id
      and advertiser.id is null
  )
  or exists (
    select 1
    from public.payment_receipts as receipt
    join public.payment_receipt_clearances as clearance
      on clearance.receipt_id = receipt.id
    where receipt.organization_id = p_org_id
      and (
        clearance.organization_id <> p_org_id
        or clearance.cleared_at < receipt.received_at
        or clearance.cleared_at > pg_catalog.now()
        or clearance.clearance_reference is not null
          and (
            clearance.clearance_reference
              <> pg_catalog.btrim(clearance.clearance_reference)
            or pg_catalog.char_length(clearance.clearance_reference)
              not between 1 and 2000
          )
      )
  )
  or exists (
    select 1
    from public.payment_receipts as receipt
    where receipt.organization_id = p_org_id
      and (
        select pg_catalog.count(*)
        from public.payment_receipt_clearances as clearance
        where clearance.receipt_id = receipt.id
      ) > 1
  )
  or exists (
    select 1
    from public.payment_receipts as receipt
    join public.payment_allocations as allocation
      on allocation.receipt_id = receipt.id
    left join public.placement_payment_requirements as requirement
      on requirement.id = allocation.payment_requirement_id
    left join public.placements as placement
      on placement.id = allocation.placement_id
    where receipt.organization_id = p_org_id
      and (
        allocation.organization_id <> p_org_id
        or allocation.advertiser_id <> receipt.advertiser_id
        or requirement.id is null
        or requirement.organization_id <> p_org_id
        or placement.id is null
        or placement.organization_id <> p_org_id
        or requirement.placement_id <> placement.id
        or requirement.advertiser_id <> receipt.advertiser_id
        or allocation.placement_id <> requirement.placement_id
        or allocation.advertiser_id <> requirement.advertiser_id
        or receipt.currency <> requirement.currency
        or requirement.currency <> placement.currency
        or requirement.required_amount_cents <> placement.sale_price_cents
        or requirement.campaign_id <> placement.campaign_id
      )
  )
  or exists (
    select 1
    from public.payment_receipts as receipt
    where receipt.organization_id = p_org_id
      and (
        select coalesce(pg_catalog.sum(allocation.allocated_amount_cents::numeric), 0)
        from public.payment_allocations as allocation
        where allocation.receipt_id = receipt.id
      ) > receipt.gross_amount_cents::numeric
  )
  or exists (
    select 1
    from public.payment_receipts as receipt
    join public.payment_allocations as allocation
      on allocation.receipt_id = receipt.id
    join public.payment_allocation_reversals as reversal
      on reversal.payment_allocation_id = allocation.id
    left join public.payment_receipt_clearances as clearance
      on clearance.receipt_id = receipt.id
    where receipt.organization_id = p_org_id
      and (
        reversal.organization_id <> p_org_id
        or clearance.id is null
        or reversal.effective_at < clearance.cleared_at
        or reversal.effective_at > pg_catalog.now()
      )
  )
  or exists (
    select 1
    from public.payment_receipts as receipt
    join public.payment_allocations as allocation
      on allocation.receipt_id = receipt.id
    where receipt.organization_id = p_org_id
      and (
        select coalesce(pg_catalog.sum(reversal.reversal_amount_cents::numeric), 0)
        from public.payment_allocation_reversals as reversal
        where reversal.payment_allocation_id = allocation.id
      ) > allocation.allocated_amount_cents::numeric
  ) then
    raise exception using errcode = '55000',
      message = 'FINANCIAL_READ_EVIDENCE_CONFLICT';
  end if;

  return query
  select
    receipt.id,
    receipt.advertiser_id,
    advertiser.name,
    receipt.gross_amount_cents,
    receipt.currency,
    receipt.payment_method,
    receipt.received_at,
    clearance.id is not null,
    clearance.cleared_at,
    coalesce(allocation.total_amount, 0)::bigint,
    (receipt.gross_amount_cents::numeric
      - coalesce(allocation.total_amount, 0))::bigint,
    coalesce(allocation.allocation_count, 0)
  from public.payment_receipts as receipt
  join public.advertisers as advertiser
    on advertiser.organization_id = receipt.organization_id
    and advertiser.id = receipt.advertiser_id
  left join public.payment_receipt_clearances as clearance
    on clearance.organization_id = receipt.organization_id
    and clearance.receipt_id = receipt.id
  left join lateral (
    select
      pg_catalog.sum(item.allocated_amount_cents::numeric) as total_amount,
      pg_catalog.count(*) as allocation_count
    from public.payment_allocations as item
    where item.organization_id = receipt.organization_id
      and item.receipt_id = receipt.id
  ) as allocation on true
  where receipt.organization_id = p_org_id
  order by receipt.received_at desc, receipt.created_at desc, receipt.id;
end
$$;

alter function public.list_payment_receipt_summaries(uuid) owner to postgres;
revoke all on function public.list_payment_receipt_summaries(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.list_payment_receipt_summaries(uuid)
  to authenticated;

create function public.list_payment_allocation_summaries(
  p_org_id uuid
)
returns table(
  payment_allocation_id uuid,
  receipt_id uuid,
  placement_id uuid,
  payment_requirement_id uuid,
  advertiser_id uuid,
  advertiser_name text,
  campaign_id uuid,
  campaign_name text,
  campaign_slot_id uuid,
  slot_identifier text,
  allocated_amount_cents bigint,
  currency text,
  receipt_cleared boolean,
  cleared_at timestamptz,
  reversed_amount_cents bigint,
  remaining_reversible_amount_cents bigint,
  reversal_count bigint,
  allocation_created_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_membership_count integer;
  v_actor_role public.organization_role;
  v_candidate_count bigint;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'FINANCIAL_READ_INVALID';
  end if;

  select pg_catalog.count(*),
    pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_actor_role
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

  if v_membership_count <> 1
    or v_actor_role not in ('owner', 'administrator', 'finance')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select pg_catalog.count(*) into v_candidate_count
  from public.payment_allocations as allocation
  where allocation.organization_id = p_org_id;

  if v_candidate_count > 2000 then
    raise exception using errcode = '54000',
      message = 'FINANCIAL_READ_RESULT_LIMIT_EXCEEDED';
  end if;

  if exists (
    select 1
    from public.payment_allocations as allocation
    left join public.payment_receipts as receipt
      on receipt.id = allocation.receipt_id
    left join public.placement_payment_requirements as requirement
      on requirement.id = allocation.payment_requirement_id
    left join public.placements as placement
      on placement.id = allocation.placement_id
    left join public.advertisers as advertiser
      on advertiser.id = allocation.advertiser_id
    left join public.campaigns as campaign
      on campaign.id = placement.campaign_id
    left join public.campaign_slots as slot
      on slot.id = placement.campaign_slot_id
    where allocation.organization_id = p_org_id
      and (
        receipt.id is null
        or requirement.id is null
        or placement.id is null
        or advertiser.id is null
        or campaign.id is null
        or slot.id is null
        or receipt.organization_id <> p_org_id
        or requirement.organization_id <> p_org_id
        or placement.organization_id <> p_org_id
        or advertiser.organization_id <> p_org_id
        or campaign.organization_id <> p_org_id
        or slot.organization_id <> p_org_id
        or allocation.advertiser_id <> receipt.advertiser_id
        or allocation.advertiser_id <> requirement.advertiser_id
        or allocation.advertiser_id <> placement.advertiser_id
        or allocation.placement_id <> requirement.placement_id
        or requirement.campaign_id <> placement.campaign_id
        or slot.campaign_id <> placement.campaign_id
        or receipt.currency <> requirement.currency
        or requirement.currency <> placement.currency
        or slot.currency <> placement.currency
        or requirement.required_amount_cents <> placement.sale_price_cents
        or requirement.requirement_basis <> 'full_sale_price'
      )
  )
  or exists (
    select 1
    from public.payment_allocations as allocation
    join public.payment_receipts as receipt on receipt.id = allocation.receipt_id
    join public.payment_receipt_clearances as clearance
      on clearance.receipt_id = receipt.id
    where allocation.organization_id = p_org_id
      and (
        clearance.organization_id <> p_org_id
        or clearance.cleared_at < receipt.received_at
        or clearance.cleared_at > pg_catalog.now()
        or clearance.clearance_reference is not null
          and (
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
    where allocation.organization_id = p_org_id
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
    where allocation.organization_id = p_org_id
      and (
        reversal.organization_id <> p_org_id
        or clearance.id is null
        or reversal.effective_at < clearance.cleared_at
        or reversal.effective_at > pg_catalog.now()
      )
  )
  or exists (
    select 1
    from public.payment_allocations as allocation
    where allocation.organization_id = p_org_id
      and (
        select coalesce(pg_catalog.sum(reversal.reversal_amount_cents::numeric), 0)
        from public.payment_allocation_reversals as reversal
        where reversal.payment_allocation_id = allocation.id
      ) > allocation.allocated_amount_cents::numeric
  )
  or exists (
    select 1
    from public.payment_allocations as allocation
    join public.payment_receipts as receipt on receipt.id = allocation.receipt_id
    where allocation.organization_id = p_org_id
      and (
        select coalesce(pg_catalog.sum(other_allocation.allocated_amount_cents::numeric), 0)
        from public.payment_allocations as other_allocation
        where other_allocation.receipt_id = receipt.id
      ) > receipt.gross_amount_cents::numeric
  ) then
    raise exception using errcode = '55000',
      message = 'FINANCIAL_READ_EVIDENCE_CONFLICT';
  end if;

  return query
  select
    allocation.id,
    allocation.receipt_id,
    allocation.placement_id,
    allocation.payment_requirement_id,
    allocation.advertiser_id,
    advertiser.name,
    placement.campaign_id,
    campaign.name,
    placement.campaign_slot_id,
    slot.identifier,
    allocation.allocated_amount_cents,
    receipt.currency,
    clearance.id is not null,
    clearance.cleared_at,
    coalesce(reversal.total_amount, 0)::bigint,
    (allocation.allocated_amount_cents::numeric
      - coalesce(reversal.total_amount, 0))::bigint,
    coalesce(reversal.reversal_count, 0),
    allocation.created_at
  from public.payment_allocations as allocation
  join public.payment_receipts as receipt on receipt.id = allocation.receipt_id
  join public.placements as placement on placement.id = allocation.placement_id
  join public.advertisers as advertiser on advertiser.id = allocation.advertiser_id
  join public.campaigns as campaign on campaign.id = placement.campaign_id
  join public.campaign_slots as slot on slot.id = placement.campaign_slot_id
  left join public.payment_receipt_clearances as clearance
    on clearance.organization_id = allocation.organization_id
    and clearance.receipt_id = allocation.receipt_id
  left join lateral (
    select
      pg_catalog.sum(item.reversal_amount_cents::numeric) as total_amount,
      pg_catalog.count(*) as reversal_count
    from public.payment_allocation_reversals as item
    where item.organization_id = allocation.organization_id
      and item.payment_allocation_id = allocation.id
  ) as reversal on true
  where allocation.organization_id = p_org_id
  order by allocation.created_at desc, allocation.id;
end
$$;

alter function public.list_payment_allocation_summaries(uuid) owner to postgres;
revoke all on function public.list_payment_allocation_summaries(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.list_payment_allocation_summaries(uuid)
  to authenticated;

-- The existing advertisers table read is broader than this financial contract:
-- it includes archived rows, more columns, and all internal roles. Keep the
-- receipt form's selector narrow and independently authorized.
create function public.list_payment_advertiser_options(
  p_org_id uuid
)
returns table(
  advertiser_id uuid,
  advertiser_name text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_membership_count integer;
  v_actor_role public.organization_role;
  v_candidate_count bigint;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'FINANCIAL_READ_INVALID';
  end if;

  select pg_catalog.count(*),
    pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_actor_role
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

  if v_membership_count <> 1
    or v_actor_role not in ('owner', 'administrator', 'finance')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select pg_catalog.count(*) into v_candidate_count
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and advertiser.status = 'active';

  if v_candidate_count > 2000 then
    raise exception using errcode = '54000',
      message = 'FINANCIAL_READ_RESULT_LIMIT_EXCEEDED';
  end if;

  return query
  select advertiser.id, advertiser.name
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and advertiser.status = 'active'
  order by advertiser.name, advertiser.id;
end
$$;

alter function public.list_payment_advertiser_options(uuid) owner to postgres;
revoke all on function public.list_payment_advertiser_options(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.list_payment_advertiser_options(uuid)
  to authenticated;

alter table public.payment_allocations
  add column operation_id uuid;

alter table public.payment_allocation_reversals
  add column operation_id uuid;

alter table public.placement_payment_waivers
  add column operation_id uuid;

create unique index payment_allocations_org_operation_key
  on public.payment_allocations(organization_id, operation_id)
  where operation_id is not null;

create unique index payment_allocation_reversals_org_operation_key
  on public.payment_allocation_reversals(organization_id, operation_id)
  where operation_id is not null;

create unique index placement_payment_waivers_org_operation_key
  on public.placement_payment_waivers(organization_id, operation_id)
  where operation_id is not null;

create function public.allocate_payment_receipt_to_placement(
  p_org_id uuid,
  p_operation_id uuid,
  p_receipt_id uuid,
  p_placement_id uuid,
  p_allocated_amount_cents bigint
)
returns table(
  payment_allocation_id uuid,
  receipt_id uuid,
  payment_requirement_id uuid,
  placement_id uuid,
  allocated_amount_cents bigint,
  currency text,
  receipt_cleared boolean,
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
  v_placement public.placements;
  v_requirement public.placement_payment_requirements;
  v_receipt public.payment_receipts;
  v_existing_allocation public.payment_allocations;
  v_allocated_total numeric;
  v_receipt_cleared boolean;
  v_allocation_id uuid;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null
    or p_operation_id is null
    or p_receipt_id is null
    or p_placement_id is null
    or p_allocated_amount_cents is null
    or p_allocated_amount_cents <= 0
  then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_ALLOCATION_INVALID';
  end if;

  select
    pg_catalog.count(*),
    pg_catalog.min(membership.id::text)::uuid,
    pg_catalog.min(membership.role::text)::public.organization_role
  into
    v_actor_membership_count,
    v_actor_membership_id,
    v_actor_role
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
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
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

  if not found
    or v_actor_role not in ('owner', 'administrator', 'finance')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  -- Shared financial lock order: actor -> placement -> requirement -> receipt.
  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'PLACEMENT_NOT_FOUND';
  end if;

  select requirement.*
  into v_requirement
  from public.placement_payment_requirements as requirement
  where requirement.organization_id = p_org_id
    and requirement.placement_id = p_placement_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_REQUIREMENT_NOT_FOUND';
  end if;

  select receipt.*
  into v_receipt
  from public.payment_receipts as receipt
  where receipt.organization_id = p_org_id
    and receipt.id = p_receipt_id
  for update;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_RECEIPT_NOT_FOUND';
  end if;

  -- Serialize the no-row-yet idempotency case only after the durable rows above.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'payment_allocation_operation:'
        || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select allocation.*
  into v_existing_allocation
  from public.payment_allocations as allocation
  where allocation.organization_id = p_org_id
    and allocation.operation_id = p_operation_id
  for update;

  if found then
    if v_existing_allocation.receipt_id is distinct from p_receipt_id
      or v_existing_allocation.payment_requirement_id
        is distinct from v_requirement.id
      or v_existing_allocation.placement_id is distinct from p_placement_id
      or v_existing_allocation.advertiser_id
        is distinct from v_placement.advertiser_id
      or v_existing_allocation.allocated_amount_cents
        is distinct from p_allocated_amount_cents
    then
      raise exception using
        errcode = '55000',
        message = 'PAYMENT_ALLOCATION_IDEMPOTENCY_CONFLICT';
    end if;

    select exists(
      select 1
      from public.payment_receipt_clearances as clearance
      where clearance.organization_id = p_org_id
        and clearance.receipt_id = p_receipt_id
    ) into v_receipt_cleared;

    return query
    select
      v_existing_allocation.id,
      v_existing_allocation.receipt_id,
      v_existing_allocation.payment_requirement_id,
      v_existing_allocation.placement_id,
      v_existing_allocation.allocated_amount_cents,
      v_requirement.currency,
      v_receipt_cleared,
      true;
    return;
  end if;

  if v_placement.status = 'canceled' then
    raise exception using errcode = '55000', message = 'PLACEMENT_CANCELED';
  end if;

  if v_placement.status not in ('reserved', 'confirmed') then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_PLACEMENT_INVALID_STATE';
  end if;

  if v_requirement.placement_id is distinct from v_placement.id
    or v_requirement.advertiser_id is distinct from v_placement.advertiser_id
    or v_requirement.campaign_id is distinct from v_placement.campaign_id
    or v_requirement.currency is distinct from v_placement.currency
    or v_requirement.required_amount_cents
      is distinct from v_placement.sale_price_cents
    or v_requirement.required_amount_cents <= 0
    or v_requirement.requirement_basis is distinct from 'full_sale_price'
  then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_REQUIREMENT_CONFLICT';
  end if;

  if v_receipt.advertiser_id is distinct from v_placement.advertiser_id then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_ADVERTISER_MISMATCH';
  end if;

  if v_receipt.currency is distinct from v_requirement.currency
    or v_receipt.currency is distinct from v_placement.currency
  then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_CURRENCY_MISMATCH';
  end if;

  if v_receipt.gross_amount_cents <= 0
    or v_receipt.currency !~ '^[A-Z]{3}$'
    or v_receipt.received_at is null
    or v_receipt.received_at > pg_catalog.now()
    or v_receipt.payment_method not in (
      'cash', 'check', 'ach', 'card', 'money_order', 'other'
    )
    or v_receipt.reference is not null
      and (
        v_receipt.reference <> pg_catalog.btrim(v_receipt.reference)
        or pg_catalog.char_length(v_receipt.reference) not between 1 and 160
      )
  then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_RECEIPT_STATE_CONFLICT';
  end if;

  select coalesce(
    pg_catalog.sum(allocation.allocated_amount_cents::numeric),
    0::numeric
  )
  into v_allocated_total
  from public.payment_allocations as allocation
  where allocation.organization_id = p_org_id
    and allocation.receipt_id = p_receipt_id;

  if v_allocated_total + p_allocated_amount_cents::numeric
      > v_receipt.gross_amount_cents::numeric
  then
    raise exception using
      errcode = '23514',
      message = 'PAYMENT_RECEIPT_OVERALLOCATED';
  end if;

  select exists(
    select 1
    from public.payment_receipt_clearances as clearance
    where clearance.organization_id = p_org_id
      and clearance.receipt_id = p_receipt_id
  ) into v_receipt_cleared;

  insert into public.payment_allocations(
    organization_id,
    receipt_id,
    payment_requirement_id,
    placement_id,
    advertiser_id,
    allocated_amount_cents,
    allocated_by_membership_id,
    operation_id
  )
  values (
    p_org_id,
    p_receipt_id,
    v_requirement.id,
    p_placement_id,
    v_placement.advertiser_id,
    p_allocated_amount_cents,
    v_actor_membership_id,
    p_operation_id
  )
  returning id into v_allocation_id;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  )
  values (
    p_org_id,
    v_actor_user_id,
    'payment_allocation.created',
    'payment_allocation',
    v_allocation_id,
    pg_catalog.jsonb_build_object(
      'receipt_id', p_receipt_id,
      'payment_requirement_id', v_requirement.id,
      'placement_id', p_placement_id,
      'allocated_amount_cents', p_allocated_amount_cents,
      'currency', v_requirement.currency,
      'receipt_cleared', v_receipt_cleared
    )
  );

  return query
  select
    v_allocation_id,
    p_receipt_id,
    v_requirement.id,
    p_placement_id,
    p_allocated_amount_cents,
    v_requirement.currency,
    v_receipt_cleared,
    false;
end
$$;

alter function public.allocate_payment_receipt_to_placement(
  uuid, uuid, uuid, uuid, bigint
) owner to postgres;

revoke all on function public.allocate_payment_receipt_to_placement(
  uuid, uuid, uuid, uuid, bigint
) from public, anon, authenticated, service_role;
grant execute on function public.allocate_payment_receipt_to_placement(
  uuid, uuid, uuid, uuid, bigint
) to authenticated;

create function public.record_payment_allocation_reversal(
  p_org_id uuid,
  p_operation_id uuid,
  p_payment_allocation_id uuid,
  p_reversal_type text,
  p_reversal_amount_cents bigint,
  p_effective_at timestamptz,
  p_reason text
)
returns table(
  reversal_id uuid,
  payment_allocation_id uuid,
  reversal_type text,
  reversal_amount_cents bigint,
  currency text,
  effective_at timestamptz,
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
  v_normalized_type text;
  v_normalized_reason text;
  v_identified_placement_id uuid;
  v_identified_requirement_id uuid;
  v_identified_receipt_id uuid;
  v_placement public.placements;
  v_requirement public.placement_payment_requirements;
  v_receipt public.payment_receipts;
  v_clearance public.payment_receipt_clearances;
  v_allocation public.payment_allocations;
  v_existing_reversal public.payment_allocation_reversals;
  v_reversed_total numeric;
  v_reversal_id uuid;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null
    or p_operation_id is null
    or p_payment_allocation_id is null
    or p_reversal_type is null
    or p_reversal_amount_cents is null
    or p_reversal_amount_cents <= 0
    or p_effective_at is null
    or p_reason is null
  then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_ALLOCATION_REVERSAL_INVALID';
  end if;

  select
    pg_catalog.count(*),
    pg_catalog.min(membership.id::text)::uuid,
    pg_catalog.min(membership.role::text)::public.organization_role
  into
    v_actor_membership_count,
    v_actor_membership_id,
    v_actor_role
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
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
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

  if not found
    or v_actor_role not in ('owner', 'administrator', 'finance')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  v_normalized_type := pg_catalog.lower(pg_catalog.btrim(p_reversal_type));
  v_normalized_reason := pg_catalog.btrim(p_reason);

  if v_normalized_type not in ('refund', 'dispute', 'chargeback')
    or pg_catalog.char_length(v_normalized_reason) not between 1 and 1000
    or p_effective_at > pg_catalog.now()
  then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_ALLOCATION_REVERSAL_INVALID';
  end if;

  -- Identify the immutable relationship without taking the allocation lock.
  select
    allocation.placement_id,
    allocation.payment_requirement_id,
    allocation.receipt_id
  into
    v_identified_placement_id,
    v_identified_requirement_id,
    v_identified_receipt_id
  from public.payment_allocations as allocation
  where allocation.organization_id = p_org_id
    and allocation.id = p_payment_allocation_id;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_ALLOCATION_NOT_FOUND';
  end if;

  -- Shared lock order: placement -> requirement -> receipt -> clearance -> allocation.
  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = v_identified_placement_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_RELATIONSHIP_CONFLICT';
  end if;

  select requirement.*
  into v_requirement
  from public.placement_payment_requirements as requirement
  where requirement.organization_id = p_org_id
    and requirement.id = v_identified_requirement_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_RELATIONSHIP_CONFLICT';
  end if;

  select receipt.*
  into v_receipt
  from public.payment_receipts as receipt
  where receipt.organization_id = p_org_id
    and receipt.id = v_identified_receipt_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_RELATIONSHIP_CONFLICT';
  end if;

  select clearance.*
  into v_clearance
  from public.payment_receipt_clearances as clearance
  where clearance.organization_id = p_org_id
    and clearance.receipt_id = v_receipt.id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_RECEIPT_NOT_CLEARED';
  end if;

  select allocation.*
  into v_allocation
  from public.payment_allocations as allocation
  where allocation.organization_id = p_org_id
    and allocation.id = p_payment_allocation_id
  for update;

  if not found
    or v_allocation.placement_id is distinct from v_identified_placement_id
    or v_allocation.payment_requirement_id
      is distinct from v_identified_requirement_id
    or v_allocation.receipt_id is distinct from v_identified_receipt_id
  then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_RELATIONSHIP_CONFLICT';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'payment_allocation_reversal_operation:'
        || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select reversal.*
  into v_existing_reversal
  from public.payment_allocation_reversals as reversal
  where reversal.organization_id = p_org_id
    and reversal.operation_id = p_operation_id
  for update;

  if found then
    if v_existing_reversal.payment_allocation_id
        is distinct from p_payment_allocation_id
      or v_existing_reversal.reversal_type is distinct from v_normalized_type
      or v_existing_reversal.reversal_amount_cents
        is distinct from p_reversal_amount_cents
      or v_existing_reversal.effective_at is distinct from p_effective_at
      or v_existing_reversal.reason is distinct from v_normalized_reason
    then
      raise exception using
        errcode = '55000',
        message = 'PAYMENT_ALLOCATION_REVERSAL_IDEMPOTENCY_CONFLICT';
    end if;

    return query
    select
      v_existing_reversal.id,
      v_existing_reversal.payment_allocation_id,
      v_existing_reversal.reversal_type,
      v_existing_reversal.reversal_amount_cents,
      v_requirement.currency,
      v_existing_reversal.effective_at,
      true;
    return;
  end if;

  if v_allocation.placement_id is distinct from v_placement.id
    or v_allocation.payment_requirement_id is distinct from v_requirement.id
    or v_allocation.advertiser_id is distinct from v_placement.advertiser_id
    or v_receipt.advertiser_id is distinct from v_placement.advertiser_id
    or v_requirement.placement_id is distinct from v_placement.id
    or v_requirement.advertiser_id is distinct from v_placement.advertiser_id
    or v_requirement.campaign_id is distinct from v_placement.campaign_id
    or v_requirement.currency is distinct from v_placement.currency
    or v_receipt.currency is distinct from v_requirement.currency
    or v_requirement.required_amount_cents
      is distinct from v_placement.sale_price_cents
    or v_requirement.required_amount_cents <= 0
    or v_requirement.requirement_basis is distinct from 'full_sale_price'
    or v_receipt.gross_amount_cents <= 0
    or v_receipt.currency !~ '^[A-Z]{3}$'
    or v_receipt.received_at is null
    or v_receipt.payment_method not in (
      'cash', 'check', 'ach', 'card', 'money_order', 'other'
    )
    or v_receipt.reference is not null
      and (
        v_receipt.reference <> pg_catalog.btrim(v_receipt.reference)
        or pg_catalog.char_length(v_receipt.reference) not between 1 and 160
      )
    or v_clearance.cleared_at < v_receipt.received_at
    or v_clearance.cleared_at > pg_catalog.now()
    or v_clearance.clearance_reference is not null
      and (
        v_clearance.clearance_reference
          <> pg_catalog.btrim(v_clearance.clearance_reference)
        or pg_catalog.char_length(v_clearance.clearance_reference)
          not between 1 and 2000
      )
  then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_RELATIONSHIP_CONFLICT';
  end if;

  if p_effective_at < v_clearance.cleared_at then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_ALLOCATION_REVERSAL_INVALID';
  end if;

  select coalesce(
    pg_catalog.sum(reversal.reversal_amount_cents::numeric),
    0::numeric
  )
  into v_reversed_total
  from public.payment_allocation_reversals as reversal
  where reversal.organization_id = p_org_id
    and reversal.payment_allocation_id = p_payment_allocation_id;

  if v_reversed_total + p_reversal_amount_cents::numeric
      > v_allocation.allocated_amount_cents::numeric
  then
    raise exception using
      errcode = '23514',
      message = 'PAYMENT_ALLOCATION_OVERREVERSED';
  end if;

  insert into public.payment_allocation_reversals(
    organization_id,
    payment_allocation_id,
    reversal_type,
    reversal_amount_cents,
    reason,
    recorded_by_membership_id,
    effective_at,
    operation_id
  )
  values (
    p_org_id,
    p_payment_allocation_id,
    v_normalized_type,
    p_reversal_amount_cents,
    v_normalized_reason,
    v_actor_membership_id,
    p_effective_at,
    p_operation_id
  )
  returning id into v_reversal_id;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  )
  values (
    p_org_id,
    v_actor_user_id,
    'payment_allocation_reversal.recorded',
    'payment_allocation_reversal',
    v_reversal_id,
    pg_catalog.jsonb_build_object(
      'payment_allocation_id', p_payment_allocation_id,
      'reversal_type', v_normalized_type,
      'reversal_amount_cents', p_reversal_amount_cents,
      'currency', v_requirement.currency,
      'effective_at', p_effective_at
    )
  );

  return query
  select
    v_reversal_id,
    p_payment_allocation_id,
    v_normalized_type,
    p_reversal_amount_cents,
    v_requirement.currency,
    p_effective_at,
    false;
end
$$;

alter function public.record_payment_allocation_reversal(
  uuid, uuid, uuid, text, bigint, timestamptz, text
) owner to postgres;

revoke all on function public.record_payment_allocation_reversal(
  uuid, uuid, uuid, text, bigint, timestamptz, text
) from public, anon, authenticated, service_role;
grant execute on function public.record_payment_allocation_reversal(
  uuid, uuid, uuid, text, bigint, timestamptz, text
) to authenticated;

create function public.waive_placement_payment_requirement(
  p_org_id uuid,
  p_operation_id uuid,
  p_placement_id uuid,
  p_reason text
)
returns table(
  waiver_id uuid,
  payment_requirement_id uuid,
  placement_id uuid,
  required_amount_cents bigint,
  currency text,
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
  v_normalized_reason text;
  v_placement public.placements;
  v_requirement public.placement_payment_requirements;
  v_existing_operation_waiver public.placement_payment_waivers;
  v_existing_requirement_waiver public.placement_payment_waivers;
  v_waiver_id uuid;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null
    or p_operation_id is null
    or p_placement_id is null
    or p_reason is null
  then
    raise exception using
      errcode = '22023',
      message = 'PLACEMENT_PAYMENT_WAIVER_INVALID';
  end if;

  select
    pg_catalog.count(*),
    pg_catalog.min(membership.id::text)::uuid,
    pg_catalog.min(membership.role::text)::public.organization_role
  into
    v_actor_membership_count,
    v_actor_membership_id,
    v_actor_role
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
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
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

  if not found
    or v_actor_role not in ('owner', 'administrator')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  v_normalized_reason := pg_catalog.btrim(p_reason);

  if pg_catalog.char_length(v_normalized_reason) not between 1 and 1000 then
    raise exception using
      errcode = '22023',
      message = 'PLACEMENT_PAYMENT_WAIVER_INVALID';
  end if;

  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'PLACEMENT_NOT_FOUND';
  end if;

  select requirement.*
  into v_requirement
  from public.placement_payment_requirements as requirement
  where requirement.organization_id = p_org_id
    and requirement.placement_id = p_placement_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_REQUIREMENT_NOT_FOUND';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'placement_payment_waiver_operation:'
        || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select waiver.*
  into v_existing_operation_waiver
  from public.placement_payment_waivers as waiver
  where waiver.organization_id = p_org_id
    and waiver.operation_id = p_operation_id
  for update;

  if found then
    if v_existing_operation_waiver.payment_requirement_id
        is distinct from v_requirement.id
      or v_existing_operation_waiver.placement_id
        is distinct from p_placement_id
      or v_existing_operation_waiver.advertiser_id
        is distinct from v_placement.advertiser_id
      or v_existing_operation_waiver.reason is distinct from v_normalized_reason
    then
      raise exception using
        errcode = '55000',
        message = 'PLACEMENT_PAYMENT_WAIVER_IDEMPOTENCY_CONFLICT';
    end if;

    return query
    select
      v_existing_operation_waiver.id,
      v_existing_operation_waiver.payment_requirement_id,
      v_existing_operation_waiver.placement_id,
      v_requirement.required_amount_cents,
      v_requirement.currency,
      true;
    return;
  end if;

  if v_placement.status = 'canceled' then
    raise exception using errcode = '55000', message = 'PLACEMENT_CANCELED';
  end if;

  if v_placement.status not in ('reserved', 'confirmed') then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_WAIVER_INVALID_STATE';
  end if;

  if v_requirement.placement_id is distinct from v_placement.id
    or v_requirement.advertiser_id is distinct from v_placement.advertiser_id
    or v_requirement.campaign_id is distinct from v_placement.campaign_id
    or v_requirement.currency is distinct from v_placement.currency
    or v_requirement.required_amount_cents
      is distinct from v_placement.sale_price_cents
    or v_requirement.required_amount_cents <= 0
    or v_requirement.requirement_basis is distinct from 'full_sale_price'
  then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_REQUIREMENT_CONFLICT';
  end if;

  select waiver.*
  into v_existing_requirement_waiver
  from public.placement_payment_waivers as waiver
  where waiver.organization_id = p_org_id
    and waiver.payment_requirement_id = v_requirement.id
  for update;

  if found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_WAIVER_ALREADY_EXISTS';
  end if;

  insert into public.placement_payment_waivers(
    organization_id,
    payment_requirement_id,
    placement_id,
    advertiser_id,
    waiving_membership_id,
    reason,
    operation_id
  )
  values (
    p_org_id,
    v_requirement.id,
    p_placement_id,
    v_placement.advertiser_id,
    v_actor_membership_id,
    v_normalized_reason,
    p_operation_id
  )
  returning id into v_waiver_id;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  )
  values (
    p_org_id,
    v_actor_user_id,
    'placement_payment_waiver.created',
    'placement_payment_waiver',
    v_waiver_id,
    pg_catalog.jsonb_build_object(
      'payment_requirement_id', v_requirement.id,
      'placement_id', p_placement_id,
      'required_amount_cents', v_requirement.required_amount_cents,
      'currency', v_requirement.currency
    )
  );

  return query
  select
    v_waiver_id,
    v_requirement.id,
    p_placement_id,
    v_requirement.required_amount_cents,
    v_requirement.currency,
    false;
end
$$;

alter function public.waive_placement_payment_requirement(
  uuid, uuid, uuid, text
) owner to postgres;

revoke all on function public.waive_placement_payment_requirement(
  uuid, uuid, uuid, text
) from public, anon, authenticated, service_role;
grant execute on function public.waive_placement_payment_requirement(
  uuid, uuid, uuid, text
) to authenticated;

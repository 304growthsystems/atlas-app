alter table public.payment_receipts
  add column operation_id uuid;

create unique index payment_receipts_org_operation_key
  on public.payment_receipts(organization_id, operation_id)
  where operation_id is not null;

create function public.ensure_placement_payment_requirement(
  p_org_id uuid,
  p_placement_id uuid
)
returns table(
  payment_requirement_id uuid,
  placement_id uuid,
  required_amount_cents bigint,
  currency text,
  requirement_basis text,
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
  v_requirement_id uuid;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null or p_placement_id is null then
    raise exception using
      errcode = '22023',
      message = 'PLACEMENT_PAYMENT_REQUIREMENT_INVALID';
  end if;

  select
    count(*),
    min(membership.id::text)::uuid,
    min(membership.role::text)::public.organization_role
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

  -- Aggregate lock prefix: placement -> requirement -> audit event.
  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'PLACEMENT_NOT_FOUND';
  end if;

  if v_placement.status = 'canceled' then
    raise exception using errcode = '55000', message = 'PLACEMENT_CANCELED';
  end if;

  if v_placement.status not in ('reserved', 'confirmed')
    or v_placement.sale_price_cents <= 0
    or v_placement.currency !~ '^[A-Z]{3}$'
  then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_REQUIREMENT_INVALID_STATE';
  end if;

  perform 1
    from public.advertisers as advertiser
    join public.campaigns as campaign
      on campaign.organization_id = p_org_id
      and campaign.id = v_placement.campaign_id
    join public.campaign_slots as slot
      on slot.organization_id = p_org_id
      and slot.campaign_id = v_placement.campaign_id
      and slot.id = v_placement.campaign_slot_id
    join public.opportunities as opportunity
      on opportunity.organization_id = p_org_id
      and opportunity.id = v_placement.opportunity_id
      and opportunity.advertiser_id = v_placement.advertiser_id
      and opportunity.campaign_id = v_placement.campaign_id
    where advertiser.organization_id = p_org_id
      and advertiser.id = v_placement.advertiser_id
      and campaign.currency = v_placement.currency
      and slot.currency = v_placement.currency
  for share of advertiser, campaign, slot, opportunity;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_RELATIONSHIP_CONFLICT';
  end if;

  select requirement.*
  into v_requirement
  from public.placement_payment_requirements as requirement
  where requirement.organization_id = p_org_id
    and requirement.placement_id = p_placement_id
  for update;

  if found then
    if v_requirement.advertiser_id is distinct from v_placement.advertiser_id
      or v_requirement.campaign_id is distinct from v_placement.campaign_id
      or v_requirement.required_amount_cents
        is distinct from v_placement.sale_price_cents
      or v_requirement.currency is distinct from v_placement.currency
      or v_requirement.requirement_basis is distinct from 'full_sale_price'
    then
      raise exception using
        errcode = '55000',
        message = 'PLACEMENT_PAYMENT_REQUIREMENT_CONFLICT';
    end if;

    return query
    select
      v_requirement.id,
      v_requirement.placement_id,
      v_requirement.required_amount_cents,
      v_requirement.currency,
      v_requirement.requirement_basis,
      true;
    return;
  end if;

  insert into public.placement_payment_requirements(
    organization_id,
    placement_id,
    advertiser_id,
    campaign_id,
    required_amount_cents,
    currency,
    requirement_basis,
    created_by_membership_id
  )
  values (
    p_org_id,
    p_placement_id,
    v_placement.advertiser_id,
    v_placement.campaign_id,
    v_placement.sale_price_cents,
    v_placement.currency,
    'full_sale_price',
    v_actor_membership_id
  )
  returning id into v_requirement_id;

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
    'placement_payment_requirement.created',
    'placement_payment_requirement',
    v_requirement_id,
    pg_catalog.jsonb_build_object(
      'placement_id', p_placement_id,
      'advertiser_id', v_placement.advertiser_id,
      'campaign_id', v_placement.campaign_id,
      'required_amount_cents', v_placement.sale_price_cents,
      'currency', v_placement.currency,
      'requirement_basis', 'full_sale_price'
    )
  );

  return query
  select
    v_requirement_id,
    p_placement_id,
    v_placement.sale_price_cents,
    v_placement.currency,
    'full_sale_price'::text,
    false;
end
$$;

alter function public.ensure_placement_payment_requirement(uuid, uuid)
  owner to postgres;

revoke all on function public.ensure_placement_payment_requirement(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.ensure_placement_payment_requirement(uuid, uuid)
  to authenticated;

create function public.record_payment_receipt(
  p_org_id uuid,
  p_operation_id uuid,
  p_advertiser_id uuid,
  p_gross_amount_cents bigint,
  p_currency text,
  p_received_at timestamptz,
  p_payment_method text,
  p_reference text
)
returns table(
  receipt_id uuid,
  advertiser_id uuid,
  gross_amount_cents bigint,
  currency text,
  payment_method text,
  received_at timestamptz,
  cleared boolean,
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
  v_currency text;
  v_payment_method text;
  v_reference text;
  v_existing_receipt public.payment_receipts;
  v_receipt_id uuid;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null
    or p_operation_id is null
    or p_advertiser_id is null
    or p_gross_amount_cents is null
    or p_currency is null
    or p_received_at is null
    or p_payment_method is null
  then
    raise exception using errcode = '22023', message = 'PAYMENT_RECEIPT_INVALID';
  end if;

  select
    count(*),
    min(membership.id::text)::uuid,
    min(membership.role::text)::public.organization_role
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

  v_currency := pg_catalog.upper(pg_catalog.btrim(p_currency));
  v_payment_method := pg_catalog.lower(pg_catalog.btrim(p_payment_method));
  v_reference := nullif(pg_catalog.btrim(p_reference), '');

  if p_gross_amount_cents <= 0
    or v_currency !~ '^[A-Z]{3}$'
    or v_payment_method not in (
      'cash', 'check', 'ach', 'card', 'money_order', 'other'
    )
    or p_received_at > pg_catalog.now()
    or v_reference is not null
      and pg_catalog.char_length(v_reference) > 160
  then
    raise exception using errcode = '22023', message = 'PAYMENT_RECEIPT_INVALID';
  end if;

  perform 1
    from public.advertisers as advertiser
    where advertiser.organization_id = p_org_id
      and advertiser.id = p_advertiser_id
  for share;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_RECEIPT_ADVERTISER_NOT_FOUND';
  end if;

  -- There is no pre-existing aggregate row for an operation. This transaction
  -- lock serializes one organization/operation key before the receipt row lock.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'payment_receipt_operation:'
        || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select receipt.*
  into v_existing_receipt
  from public.payment_receipts as receipt
  where receipt.organization_id = p_org_id
    and receipt.operation_id = p_operation_id
  for update;

  if found then
    if v_existing_receipt.advertiser_id is distinct from p_advertiser_id
      or v_existing_receipt.gross_amount_cents
        is distinct from p_gross_amount_cents
      or v_existing_receipt.currency is distinct from v_currency
      or v_existing_receipt.received_at is distinct from p_received_at
      or v_existing_receipt.payment_method is distinct from v_payment_method
      or v_existing_receipt.reference is distinct from v_reference
    then
      raise exception using
        errcode = '55000',
        message = 'PAYMENT_RECEIPT_IDEMPOTENCY_CONFLICT';
    end if;

    return query
    select
      v_existing_receipt.id,
      v_existing_receipt.advertiser_id,
      v_existing_receipt.gross_amount_cents,
      v_existing_receipt.currency,
      v_existing_receipt.payment_method,
      v_existing_receipt.received_at,
      false,
      true;
    return;
  end if;

  insert into public.payment_receipts(
    organization_id,
    advertiser_id,
    gross_amount_cents,
    currency,
    received_at,
    payment_method,
    reference,
    recorded_by_membership_id,
    operation_id
  )
  values (
    p_org_id,
    p_advertiser_id,
    p_gross_amount_cents,
    v_currency,
    p_received_at,
    v_payment_method,
    v_reference,
    v_actor_membership_id,
    p_operation_id
  )
  returning id into v_receipt_id;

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
    'payment_receipt.recorded',
    'payment_receipt',
    v_receipt_id,
    pg_catalog.jsonb_build_object(
      'advertiser_id', p_advertiser_id,
      'gross_amount_cents', p_gross_amount_cents,
      'currency', v_currency,
      'payment_method', v_payment_method,
      'cleared', false
    )
  );

  return query
  select
    v_receipt_id,
    p_advertiser_id,
    p_gross_amount_cents,
    v_currency,
    v_payment_method,
    p_received_at,
    false,
    false;
end
$$;

alter function public.record_payment_receipt(
  uuid, uuid, uuid, bigint, text, timestamptz, text, text
) owner to postgres;

revoke all on function public.record_payment_receipt(
  uuid, uuid, uuid, bigint, text, timestamptz, text, text
) from public, anon, authenticated, service_role;
grant execute on function public.record_payment_receipt(
  uuid, uuid, uuid, bigint, text, timestamptz, text, text
) to authenticated;

create function public.clear_payment_receipt(
  p_org_id uuid,
  p_receipt_id uuid,
  p_cleared_at timestamptz,
  p_clearance_reference text
)
returns table(
  receipt_clearance_id uuid,
  receipt_id uuid,
  gross_amount_cents bigint,
  currency text,
  cleared_at timestamptz,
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
  v_clearance_reference text;
  v_receipt public.payment_receipts;
  v_existing_clearance public.payment_receipt_clearances;
  v_clearance_id uuid;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null or p_receipt_id is null or p_cleared_at is null then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_RECEIPT_CLEARANCE_INVALID';
  end if;

  select
    count(*),
    min(membership.id::text)::uuid,
    min(membership.role::text)::public.organization_role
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

  v_clearance_reference :=
    nullif(pg_catalog.btrim(p_clearance_reference), '');

  if p_cleared_at > pg_catalog.now()
    or v_clearance_reference is not null
      and pg_catalog.char_length(v_clearance_reference) > 160
  then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_RECEIPT_CLEARANCE_INVALID';
  end if;

  -- D2A1 aggregate lock prefix: receipt -> clearance evidence -> audit event.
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

  perform 1
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and advertiser.id = v_receipt.advertiser_id
  for share;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_RECEIPT_STATE_CONFLICT';
  end if;

  if v_receipt.gross_amount_cents <= 0
    or v_receipt.currency !~ '^[A-Z]{3}$'
    or v_receipt.payment_method not in (
      'cash', 'check', 'ach', 'card', 'money_order', 'other'
    )
    or v_receipt.received_at is null
    or v_receipt.reference is not null
      and (
        v_receipt.reference <> pg_catalog.btrim(v_receipt.reference)
        or pg_catalog.char_length(v_receipt.reference) > 160
      )
  then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_RECEIPT_STATE_CONFLICT';
  end if;

  if p_cleared_at < v_receipt.received_at then
    raise exception using
      errcode = '22023',
      message = 'PAYMENT_RECEIPT_CLEARANCE_INVALID';
  end if;

  select clearance.*
  into v_existing_clearance
  from public.payment_receipt_clearances as clearance
  where clearance.organization_id = p_org_id
    and clearance.receipt_id = p_receipt_id
  for update;

  if found then
    if v_existing_clearance.cleared_at is distinct from p_cleared_at
      or v_existing_clearance.clearance_reference
        is distinct from v_clearance_reference
    then
      raise exception using
        errcode = '55000',
        message = 'PAYMENT_RECEIPT_CLEARANCE_CONFLICT';
    end if;

    return query
    select
      v_existing_clearance.id,
      v_existing_clearance.receipt_id,
      v_receipt.gross_amount_cents,
      v_receipt.currency,
      v_existing_clearance.cleared_at,
      true;
    return;
  end if;

  insert into public.payment_receipt_clearances(
    organization_id,
    receipt_id,
    cleared_by_membership_id,
    cleared_at,
    clearance_reference
  )
  values (
    p_org_id,
    p_receipt_id,
    v_actor_membership_id,
    p_cleared_at,
    v_clearance_reference
  )
  returning id into v_clearance_id;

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
    'payment_receipt.cleared',
    'payment_receipt_clearance',
    v_clearance_id,
    pg_catalog.jsonb_build_object(
      'receipt_id', p_receipt_id,
      'advertiser_id', v_receipt.advertiser_id,
      'gross_amount_cents', v_receipt.gross_amount_cents,
      'currency', v_receipt.currency,
      'cleared', true
    )
  );

  return query
  select
    v_clearance_id,
    p_receipt_id,
    v_receipt.gross_amount_cents,
    v_receipt.currency,
    p_cleared_at,
    false;
end
$$;

alter function public.clear_payment_receipt(uuid, uuid, timestamptz, text)
  owner to postgres;

revoke all on function public.clear_payment_receipt(
  uuid, uuid, timestamptz, text
) from public, anon, authenticated, service_role;
grant execute on function public.clear_payment_receipt(
  uuid, uuid, timestamptz, text
) to authenticated;

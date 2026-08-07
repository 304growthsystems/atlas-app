create table public.placement_confirmations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  placement_id uuid not null,
  campaign_id uuid not null,
  campaign_slot_id uuid not null,
  operation_id uuid not null,
  source_placement_status public.placement_status not null,
  target_placement_status public.placement_status not null,
  source_slot_status public.slot_status not null,
  target_slot_status public.slot_status not null,
  confirmed_at timestamptz not null default now(),
  confirming_membership_id uuid not null,
  constraint placement_confirmations_placement_fk
    foreign key (organization_id, placement_id)
    references public.placements(organization_id, id),
  constraint placement_confirmations_campaign_fk
    foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id),
  constraint placement_confirmations_slot_fk
    foreign key (organization_id, campaign_id, campaign_slot_id)
    references public.campaign_slots(organization_id, campaign_id, id),
  constraint placement_confirmations_membership_fk
    foreign key (organization_id, confirming_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint placement_confirmations_placement_key
    unique (organization_id, placement_id),
  constraint placement_confirmations_slot_key
    unique (organization_id, campaign_slot_id),
  constraint placement_confirmations_operation_key
    unique (organization_id, operation_id),
  constraint placement_confirmations_org_id_key
    unique (organization_id, id),
  constraint placement_confirmations_source_placement_check
    check (source_placement_status = 'reserved'),
  constraint placement_confirmations_target_placement_check
    check (target_placement_status = 'confirmed'),
  constraint placement_confirmations_source_slot_check
    check (source_slot_status = 'reserved'),
  constraint placement_confirmations_target_slot_check
    check (target_slot_status = 'sold')
);

create function public.reject_placement_confirmation_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000',
    message = 'PLACEMENT_CONFIRMATION_IMMUTABLE';
end
$$;

alter function public.reject_placement_confirmation_mutation() owner to postgres;
revoke all on function public.reject_placement_confirmation_mutation()
  from public, anon, authenticated, service_role;

create trigger placement_confirmations_reject_mutation
before update or delete on public.placement_confirmations
for each row
execute function public.reject_placement_confirmation_mutation();

alter table public.placement_confirmations enable row level security;

revoke all on public.placement_confirmations
  from public, anon, authenticated, service_role;

-- The service role has no direct aggregate-mutation path around this workflow.
revoke all on public.placements, public.campaign_slots from service_role;

create function public.confirm_reserved_placement(
  p_org_id uuid,
  p_placement_id uuid,
  p_operation_id uuid
)
returns table(
  placement_id uuid,
  campaign_id uuid,
  campaign_slot_id uuid,
  previous_placement_status public.placement_status,
  current_placement_status public.placement_status,
  previous_slot_status public.slot_status,
  current_slot_status public.slot_status,
  placement_confirmation_id uuid,
  confirmed_at timestamptz,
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
  v_identified_campaign_id uuid;
  v_identified_slot_id uuid;
  v_campaign public.campaigns;
  v_slot public.campaign_slots;
  v_placement public.placements;
  v_opportunity public.opportunities;
  v_requirement public.placement_payment_requirements;
  v_financial record;
  v_existing_operation public.placement_confirmations;
  v_existing_placement public.placement_confirmations;
  v_existing_slot public.placement_confirmations;
  v_confirmation_id uuid;
  v_confirmed_at timestamptz := pg_catalog.statement_timestamp();
  v_changed_count integer;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null
    or p_placement_id is null
    or p_operation_id is null
  then
    raise exception using
      errcode = '22023',
      message = 'PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID';
  end if;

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
      message = 'PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID';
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
      message = 'PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID';
  end if;

  if v_actor_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson'
  ) then
    raise exception using
      errcode = '42501',
      message = 'PLACEMENT_CONFIRMATION_NOT_AUTHORIZED';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'placement_confirmation_operation:'
        || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  -- Identify immutable aggregate keys without locking the Placement first.
  select placement.campaign_id, placement.campaign_slot_id
  into v_identified_campaign_id, v_identified_slot_id
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id;

  if not found then
    raise exception using errcode = '22023', message = 'PLACEMENT_NOT_FOUND';
  end if;

  -- Future production release uses the same campaign -> slot -> Placement order.
  select campaign.*
  into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = v_identified_campaign_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT';
  end if;

  select slot.*
  into v_slot
  from public.campaign_slots as slot
  where slot.organization_id = p_org_id
    and slot.campaign_id = v_identified_campaign_id
    and slot.id = v_identified_slot_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT';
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

  if v_placement.campaign_id is distinct from v_identified_campaign_id
    or v_placement.campaign_slot_id is distinct from v_identified_slot_id
  then
    raise exception using
      errcode = '40001',
      message = 'PLACEMENT_CONFIRMATION_CONCURRENT_STATE_CHANGE';
  end if;

  select opportunity.*
  into v_opportunity
  from public.opportunities as opportunity
  where opportunity.organization_id = p_org_id
    and opportunity.id = v_placement.opportunity_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT';
  end if;

  if v_actor_role = 'salesperson'
    and v_actor_membership_id <> v_placement.assigned_membership_id
    and v_actor_membership_id <> v_opportunity.assigned_membership_id
  then
    raise exception using
      errcode = '42501',
      message = 'PLACEMENT_CONFIRMATION_NOT_AUTHORIZED';
  end if;

  select requirement.*
  into v_requirement
  from public.placement_payment_requirements as requirement
  where requirement.organization_id = p_org_id
    and requirement.placement_id = p_placement_id
  for update;

  -- Lock all calculator inputs in the financial workflows' established order.
  perform 1
  from public.payment_receipts as receipt
  where receipt.organization_id = p_org_id
    and receipt.id in (
      select allocation.receipt_id
      from public.payment_allocations as allocation
      where allocation.organization_id = p_org_id
        and allocation.placement_id = p_placement_id
    )
  order by receipt.id
  for update;

  perform 1
  from public.payment_receipt_clearances as clearance
  where clearance.organization_id = p_org_id
    and clearance.receipt_id in (
      select allocation.receipt_id
      from public.payment_allocations as allocation
      where allocation.organization_id = p_org_id
        and allocation.placement_id = p_placement_id
    )
  order by clearance.receipt_id, clearance.id
  for update;

  perform 1
  from public.payment_allocations as allocation
  where allocation.organization_id = p_org_id
    and allocation.placement_id = p_placement_id
  order by allocation.id
  for update;

  perform 1
  from public.payment_allocation_reversals as reversal
  where reversal.organization_id = p_org_id
    and reversal.payment_allocation_id in (
      select allocation.id
      from public.payment_allocations as allocation
      where allocation.organization_id = p_org_id
        and allocation.placement_id = p_placement_id
    )
  order by reversal.payment_allocation_id, reversal.id
  for update;

  perform 1
  from public.placement_payment_waivers as waiver
  where waiver.organization_id = p_org_id
    and waiver.placement_id = p_placement_id
  order by waiver.id
  for update;

  select confirmation.*
  into v_existing_operation
  from public.placement_confirmations as confirmation
  where confirmation.organization_id = p_org_id
    and confirmation.operation_id = p_operation_id
  for update;

  if found then
    if v_existing_operation.placement_id is distinct from p_placement_id then
      raise exception using
        errcode = '55000',
        message = 'PLACEMENT_CONFIRMATION_OPERATION_CONFLICT';
    end if;

    return query
    select
      v_existing_operation.placement_id,
      v_existing_operation.campaign_id,
      v_existing_operation.campaign_slot_id,
      v_existing_operation.source_placement_status,
      v_existing_operation.target_placement_status,
      v_existing_operation.source_slot_status,
      v_existing_operation.target_slot_status,
      v_existing_operation.id,
      v_existing_operation.confirmed_at,
      true;
    return;
  end if;

  select confirmation.*
  into v_existing_placement
  from public.placement_confirmations as confirmation
  where confirmation.organization_id = p_org_id
    and confirmation.placement_id = p_placement_id
  for update;

  if found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_ALREADY_CONFIRMED';
  end if;

  select confirmation.*
  into v_existing_slot
  from public.placement_confirmations as confirmation
  where confirmation.organization_id = p_org_id
    and confirmation.campaign_slot_id = v_placement.campaign_slot_id
  for update;

  if found then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT';
  end if;

  if v_campaign.status not in ('selling', 'artwork_collection', 'proofing') then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID';
  end if;

  if v_placement.status <> 'reserved' then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_SOURCE_STATUS_INVALID';
  end if;

  if v_slot.status <> 'reserved' then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_SLOT_STATUS_INVALID';
  end if;

  if v_slot.campaign_id is distinct from v_campaign.id
    or v_placement.campaign_id is distinct from v_campaign.id
    or v_placement.campaign_slot_id is distinct from v_slot.id
    or v_opportunity.advertiser_id is distinct from v_placement.advertiser_id
    or v_opportunity.campaign_id is distinct from v_placement.campaign_id
    or v_opportunity.stage <> 'reserved'
    or not exists (
      select 1
      from public.advertisers as advertiser
      where advertiser.organization_id = p_org_id
        and advertiser.id = v_placement.advertiser_id
    )
    or exists (
      select 1
      from public.placements as other
      where other.organization_id = p_org_id
        and other.campaign_slot_id = v_slot.id
        and other.id <> v_placement.id
        and other.status in ('held', 'reserved', 'confirmed')
    )
  then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT';
  end if;

  if v_requirement.id is null then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_PAYMENT_REQUIREMENT_MISSING';
  end if;

  select clearance.*
  into v_financial
  from public.calculate_placement_financial_clearance(
    p_org_id,
    p_placement_id
  ) as clearance;

  if v_financial.evidence_conflict_detected
    or v_financial.required_amount_cents
      is distinct from v_placement.sale_price_cents
    or v_financial.currency is distinct from v_placement.currency
  then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT';
  end if;

  if v_financial.payment_requirement_id is null then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_PAYMENT_REQUIREMENT_MISSING';
  end if;

  if not v_financial.requirement_satisfied then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED';
  end if;

  insert into public.placement_confirmations(
    organization_id,
    placement_id,
    campaign_id,
    campaign_slot_id,
    operation_id,
    source_placement_status,
    target_placement_status,
    source_slot_status,
    target_slot_status,
    confirmed_at,
    confirming_membership_id
  ) values (
    p_org_id,
    p_placement_id,
    v_campaign.id,
    v_slot.id,
    p_operation_id,
    'reserved',
    'confirmed',
    'reserved',
    'sold',
    v_confirmed_at,
    v_actor_membership_id
  )
  returning id into v_confirmation_id;

  update public.placements as placement
  set status = 'confirmed'
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
    and placement.status = 'reserved';
  get diagnostics v_changed_count = row_count;

  if v_changed_count <> 1 then
    raise exception using
      errcode = '40001',
      message = 'PLACEMENT_CONFIRMATION_CONCURRENT_STATE_CHANGE';
  end if;

  update public.campaign_slots as slot
  set status = 'sold'
  where slot.organization_id = p_org_id
    and slot.campaign_id = v_campaign.id
    and slot.id = v_slot.id
    and slot.status = 'reserved';
  get diagnostics v_changed_count = row_count;

  if v_changed_count <> 1 then
    raise exception using
      errcode = '40001',
      message = 'PLACEMENT_CONFIRMATION_CONCURRENT_STATE_CHANGE';
  end if;

  update public.opportunities as opportunity
  set stage = 'won'
  where opportunity.organization_id = p_org_id
    and opportunity.id = v_opportunity.id
    and opportunity.stage = 'reserved';
  get diagnostics v_changed_count = row_count;

  if v_changed_count <> 1 then
    raise exception using
      errcode = '40001',
      message = 'PLACEMENT_CONFIRMATION_CONCURRENT_STATE_CHANGE';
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
    'placement.confirmed',
    'placement',
    p_placement_id,
    pg_catalog.jsonb_build_object(
      'campaign_id', v_campaign.id,
      'campaign_slot_id', v_slot.id,
      'previous_placement_status', 'reserved',
      'current_placement_status', 'confirmed',
      'previous_slot_status', 'reserved',
      'current_slot_status', 'sold'
    )
  );

  return query
  select
    p_placement_id,
    v_campaign.id,
    v_slot.id,
    'reserved'::public.placement_status,
    'confirmed'::public.placement_status,
    'reserved'::public.slot_status,
    'sold'::public.slot_status,
    v_confirmation_id,
    v_confirmed_at,
    false;
exception
  when others then
    if sqlerrm in (
      'AUTH_REQUIRED',
      'PLACEMENT_CONFIRMATION_NOT_AUTHORIZED',
      'PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID',
      'PLACEMENT_NOT_FOUND',
      'PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID',
      'PLACEMENT_CONFIRMATION_SOURCE_STATUS_INVALID',
      'PLACEMENT_CONFIRMATION_SLOT_STATUS_INVALID',
      'PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT',
      'PLACEMENT_CONFIRMATION_PAYMENT_REQUIREMENT_MISSING',
      'PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED',
      'PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT',
      'PLACEMENT_CONFIRMATION_OPERATION_CONFLICT',
      'PLACEMENT_ALREADY_CONFIRMED',
      'PLACEMENT_CONFIRMATION_CONCURRENT_STATE_CHANGE'
    ) then
      raise;
    end if;

    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CONFIRMATION_INVARIANT_FAILURE';
end
$$;

alter function public.confirm_reserved_placement(uuid, uuid, uuid)
  owner to postgres;

revoke all on function public.confirm_reserved_placement(uuid, uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.confirm_reserved_placement(uuid, uuid, uuid)
  to authenticated;

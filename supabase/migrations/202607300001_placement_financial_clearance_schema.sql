create table public.placement_payment_requirements (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  placement_id uuid not null,
  advertiser_id uuid not null,
  campaign_id uuid not null,
  required_amount_cents bigint not null
    check (required_amount_cents > 0),
  currency text not null
    check (currency ~ '^[A-Z]{3}$'),
  requirement_basis text not null
    check (requirement_basis = 'full_sale_price'),
  created_by_membership_id uuid not null,
  created_at timestamptz not null default now(),
  constraint placement_payment_requirements_placement_fk
    foreign key (organization_id, placement_id)
    references public.placements(organization_id, id),
  constraint placement_payment_requirements_advertiser_fk
    foreign key (organization_id, advertiser_id)
    references public.advertisers(organization_id, id),
  constraint placement_payment_requirements_campaign_fk
    foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id),
  constraint placement_payment_requirements_creator_fk
    foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint placement_payment_requirements_placement_key
    unique (organization_id, placement_id),
  constraint placement_payment_requirements_org_id_key
    unique (organization_id, id),
  constraint placement_payment_requirements_org_identity_key
    unique (
      organization_id,
      id,
      placement_id,
      advertiser_id
    ),
  constraint placement_payment_requirements_identity_key
    unique (
      organization_id,
      id,
      placement_id,
      advertiser_id,
      campaign_id,
      currency
    )
);

create table public.payment_receipts (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  advertiser_id uuid not null,
  gross_amount_cents bigint not null
    check (gross_amount_cents > 0),
  currency text not null
    check (currency ~ '^[A-Z]{3}$'),
  received_at timestamptz not null,
  payment_method text not null
    check (payment_method in (
      'cash',
      'check',
      'ach',
      'card',
      'money_order',
      'other'
    )),
  reference text
    check (
      reference is null
      or length(trim(reference)) between 1 and 160
    ),
  recorded_by_membership_id uuid not null,
  created_at timestamptz not null default now(),
  constraint payment_receipts_advertiser_fk
    foreign key (organization_id, advertiser_id)
    references public.advertisers(organization_id, id),
  constraint payment_receipts_recorder_fk
    foreign key (organization_id, recorded_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint payment_receipts_org_id_key
    unique (organization_id, id),
  constraint payment_receipts_org_identity_key
    unique (organization_id, id, advertiser_id),
  constraint payment_receipts_identity_key
    unique (organization_id, id, advertiser_id, currency)
);

create table public.payment_receipt_clearances (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  receipt_id uuid not null,
  cleared_by_membership_id uuid not null,
  cleared_at timestamptz not null,
  clearance_reference text
    check (
      clearance_reference is null
      or length(trim(clearance_reference)) between 1 and 2000
    ),
  created_at timestamptz not null default now(),
  constraint payment_receipt_clearances_receipt_fk
    foreign key (organization_id, receipt_id)
    references public.payment_receipts(organization_id, id),
  constraint payment_receipt_clearances_membership_fk
    foreign key (organization_id, cleared_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint payment_receipt_clearances_receipt_key
    unique (receipt_id)
);

create table public.payment_allocations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  receipt_id uuid not null,
  payment_requirement_id uuid not null,
  placement_id uuid not null,
  advertiser_id uuid not null,
  allocated_amount_cents bigint not null
    check (allocated_amount_cents > 0),
  allocated_by_membership_id uuid not null,
  created_at timestamptz not null default now(),
  constraint payment_allocations_receipt_fk
    foreign key (organization_id, receipt_id, advertiser_id)
    references public.payment_receipts(
      organization_id,
      id,
      advertiser_id
    ),
  constraint payment_allocations_requirement_fk
    foreign key (
      organization_id,
      payment_requirement_id,
      placement_id,
      advertiser_id
    )
    references public.placement_payment_requirements(
      organization_id,
      id,
      placement_id,
      advertiser_id
    ),
  constraint payment_allocations_allocator_fk
    foreign key (organization_id, allocated_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint payment_allocations_org_id_key
    unique (organization_id, id),
  constraint payment_allocations_identity_key
    unique (
      organization_id,
      id,
      payment_requirement_id,
      placement_id,
      advertiser_id
    )
);

create table public.payment_allocation_reversals (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  payment_allocation_id uuid not null,
  reversal_type text not null
    check (reversal_type in ('refund', 'dispute', 'chargeback')),
  reversal_amount_cents bigint not null
    check (reversal_amount_cents > 0),
  reason text not null
    check (
      reason = trim(reason)
      and length(reason) between 1 and 2000
    ),
  recorded_by_membership_id uuid not null,
  effective_at timestamptz not null,
  created_at timestamptz not null default now(),
  constraint payment_allocation_reversals_allocation_fk
    foreign key (organization_id, payment_allocation_id)
    references public.payment_allocations(organization_id, id),
  constraint payment_allocation_reversals_recorder_fk
    foreign key (organization_id, recorded_by_membership_id)
    references public.organization_memberships(organization_id, id)
);

create table public.placement_payment_waivers (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  payment_requirement_id uuid not null,
  placement_id uuid not null,
  advertiser_id uuid not null,
  waiving_membership_id uuid not null,
  reason text not null
    check (
      reason = trim(reason)
      and length(reason) between 1 and 2000
    ),
  created_at timestamptz not null default now(),
  constraint placement_payment_waivers_requirement_fk
    foreign key (
      organization_id,
      payment_requirement_id,
      placement_id,
      advertiser_id
    )
    references public.placement_payment_requirements(
      organization_id,
      id,
      placement_id,
      advertiser_id
    ),
  constraint placement_payment_waivers_membership_fk
    foreign key (organization_id, waiving_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint placement_payment_waivers_requirement_key
    unique (payment_requirement_id)
);

create index payment_receipt_clearances_receipt_org_idx
  on public.payment_receipt_clearances(organization_id, receipt_id);

create index payment_allocations_receipt_idx
  on public.payment_allocations(organization_id, receipt_id);

create index payment_allocations_requirement_idx
  on public.payment_allocations(organization_id, payment_requirement_id);

create index payment_allocation_reversals_allocation_idx
  on public.payment_allocation_reversals(organization_id, payment_allocation_id);

create index placement_payment_waivers_requirement_org_idx
  on public.placement_payment_waivers(organization_id, payment_requirement_id);

create function public.require_active_financial_membership_reference()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_membership_id uuid;
begin
  if tg_table_name = 'placement_payment_requirements' then
    v_membership_id := new.created_by_membership_id;
  elsif tg_table_name = 'payment_receipts' then
    v_membership_id := new.recorded_by_membership_id;
  elsif tg_table_name = 'payment_receipt_clearances' then
    v_membership_id := new.cleared_by_membership_id;
  elsif tg_table_name = 'payment_allocations' then
    v_membership_id := new.allocated_by_membership_id;
  elsif tg_table_name = 'payment_allocation_reversals' then
    v_membership_id := new.recorded_by_membership_id;
  else
    v_membership_id := new.waiving_membership_id;
  end if;

  if not exists (
    select 1
    from public.organization_memberships as membership
    where membership.organization_id = new.organization_id
      and membership.id = v_membership_id
      and membership.status = 'active'
  ) then
    raise exception using
      errcode = '23514',
      message = 'INACTIVE_MEMBERSHIP_REFERENCE';
  end if;

  return new;
end
$$;

revoke all on function public.require_active_financial_membership_reference()
  from public, anon, authenticated;

create function public.validate_placement_payment_requirement()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_placement public.placements;
begin
  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = new.organization_id
    and placement.id = new.placement_id
  for share;

  if not found then
    raise exception using
      errcode = '23503',
      message = 'PLACEMENT_REQUIREMENT_PLACEMENT_MISSING';
  end if;

  if new.advertiser_id <> v_placement.advertiser_id
    or new.campaign_id <> v_placement.campaign_id
    or new.currency <> v_placement.currency
    or new.required_amount_cents <> v_placement.sale_price_cents
    or v_placement.sale_price_cents <= 0
  then
    raise exception using
      errcode = '23514',
      message = 'PLACEMENT_REQUIREMENT_INVARIANT_VIOLATION';
  end if;

  return new;
end
$$;

revoke all on function public.validate_placement_payment_requirement()
  from public, anon, authenticated;

create function public.validate_payment_allocation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_receipt public.payment_receipts;
  v_requirement public.placement_payment_requirements;
  v_allocated_total bigint;
begin
  select receipt.*
  into v_receipt
  from public.payment_receipts as receipt
  where receipt.organization_id = new.organization_id
    and receipt.id = new.receipt_id
  for update;

  if not found then
    raise exception using
      errcode = '23503',
      message = 'PAYMENT_ALLOCATION_RECEIPT_NOT_FOUND';
  end if;

  select requirement.*
  into v_requirement
  from public.placement_payment_requirements as requirement
  where requirement.organization_id = new.organization_id
    and requirement.id = new.payment_requirement_id
  for share;

  if not found then
    raise exception using
      errcode = '23503',
      message = 'PAYMENT_ALLOCATION_REQUIREMENT_NOT_FOUND';
  end if;

  if v_receipt.currency <> v_requirement.currency then
    raise exception using
      errcode = '23514',
      message = 'PAYMENT_ALLOCATION_CURRENCY_MISMATCH';
  end if;

  select coalesce(sum(allocation.allocated_amount_cents), 0)
  into v_allocated_total
  from public.payment_allocations as allocation
  where allocation.organization_id = new.organization_id
    and allocation.receipt_id = new.receipt_id;

  if v_allocated_total + new.allocated_amount_cents
      > v_receipt.gross_amount_cents
  then
    raise exception using
      errcode = '23514',
      message = 'PAYMENT_RECEIPT_OVERALLOCATED';
  end if;

  return new;
end
$$;

revoke all on function public.validate_payment_allocation()
  from public, anon, authenticated;

create function public.validate_payment_allocation_reversal()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_allocation public.payment_allocations;
  v_reversed_total bigint;
begin
  select allocation.*
  into v_allocation
  from public.payment_allocations as allocation
  where allocation.organization_id = new.organization_id
    and allocation.id = new.payment_allocation_id
  for update;

  if not found then
    raise exception using
      errcode = '23503',
      message = 'PAYMENT_REVERSAL_ALLOCATION_NOT_FOUND';
  end if;

  select coalesce(sum(reversal.reversal_amount_cents), 0)
  into v_reversed_total
  from public.payment_allocation_reversals as reversal
  where reversal.organization_id = new.organization_id
    and reversal.payment_allocation_id = new.payment_allocation_id;

  if v_reversed_total + new.reversal_amount_cents
      > v_allocation.allocated_amount_cents
  then
    raise exception using
      errcode = '23514',
      message = 'PAYMENT_ALLOCATION_OVERREVERSED';
  end if;

  return new;
end
$$;

revoke all on function public.validate_payment_allocation_reversal()
  from public, anon, authenticated;

create function public.reject_financial_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_table_name = 'placement_payment_requirements' then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_PAYMENT_REQUIREMENT_IMMUTABLE';
  elsif tg_table_name = 'payment_receipts' then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_RECEIPT_IMMUTABLE';
  elsif tg_table_name = 'payment_receipt_clearances' then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_RECEIPT_CLEARANCE_IMMUTABLE';
  elsif tg_table_name = 'payment_allocations' then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_IMMUTABLE';
  elsif tg_table_name = 'payment_allocation_reversals' then
    raise exception using
      errcode = '55000',
      message = 'PAYMENT_ALLOCATION_REVERSAL_IMMUTABLE';
  end if;

  raise exception using
    errcode = '55000',
    message = 'PLACEMENT_PAYMENT_WAIVER_IMMUTABLE';
end
$$;

revoke all on function public.reject_financial_evidence_mutation()
  from public, anon, authenticated;

create trigger placement_payment_requirements_require_active_membership
before insert on public.placement_payment_requirements
for each row
execute function public.require_active_financial_membership_reference();

create trigger payment_receipts_require_active_membership
before insert on public.payment_receipts
for each row
execute function public.require_active_financial_membership_reference();

create trigger payment_receipt_clearances_require_active_membership
before insert on public.payment_receipt_clearances
for each row
execute function public.require_active_financial_membership_reference();

create trigger payment_allocations_require_active_membership
before insert on public.payment_allocations
for each row
execute function public.require_active_financial_membership_reference();

create trigger payment_allocation_reversals_require_active_membership
before insert on public.payment_allocation_reversals
for each row
execute function public.require_active_financial_membership_reference();

create trigger placement_payment_waivers_require_active_membership
before insert on public.placement_payment_waivers
for each row
execute function public.require_active_financial_membership_reference();

create trigger placement_payment_requirements_validate
before insert on public.placement_payment_requirements
for each row
execute function public.validate_placement_payment_requirement();

create trigger payment_allocations_validate
before insert on public.payment_allocations
for each row
execute function public.validate_payment_allocation();

create trigger payment_allocation_reversals_validate
before insert on public.payment_allocation_reversals
for each row
execute function public.validate_payment_allocation_reversal();

create trigger placement_payment_requirements_reject_mutation
before update or delete on public.placement_payment_requirements
for each row
execute function public.reject_financial_evidence_mutation();

create trigger payment_receipts_reject_mutation
before update or delete on public.payment_receipts
for each row
execute function public.reject_financial_evidence_mutation();

create trigger payment_receipt_clearances_reject_mutation
before update or delete on public.payment_receipt_clearances
for each row
execute function public.reject_financial_evidence_mutation();

create trigger payment_allocations_reject_mutation
before update or delete on public.payment_allocations
for each row
execute function public.reject_financial_evidence_mutation();

create trigger payment_allocation_reversals_reject_mutation
before update or delete on public.payment_allocation_reversals
for each row
execute function public.reject_financial_evidence_mutation();

create trigger placement_payment_waivers_reject_mutation
before update or delete on public.placement_payment_waivers
for each row
execute function public.reject_financial_evidence_mutation();

alter table public.placement_payment_requirements enable row level security;
alter table public.payment_receipts enable row level security;
alter table public.payment_receipt_clearances enable row level security;
alter table public.payment_allocations enable row level security;
alter table public.payment_allocation_reversals enable row level security;
alter table public.placement_payment_waivers enable row level security;

revoke all on public.placement_payment_requirements,
  public.payment_receipts,
  public.payment_receipt_clearances,
  public.payment_allocations,
  public.payment_allocation_reversals,
  public.placement_payment_waivers
  from public, anon, authenticated, service_role;

create function public.calculate_placement_financial_clearance(
  p_org_id uuid,
  p_placement_id uuid
)
returns table(
  payment_requirement_id uuid,
  required_amount_cents bigint,
  currency text,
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
  v_placement public.placements;
  v_requirement public.placement_payment_requirements;
  v_requirement_count bigint;
  v_waiver_count bigint;
  v_gross_allocated_numeric numeric;
  v_cleared_allocated_numeric numeric;
  v_reversed_numeric numeric;
  v_net_cleared_numeric numeric;
  v_duplicate_clearance_count bigint;
  v_bad_allocation_count bigint;
  v_overreversed_count bigint;
  v_conflict boolean := false;
  v_bigint_limit constant numeric := 9223372036854775807;
begin
  if p_org_id is null or p_placement_id is null then
    raise exception using
      errcode = '22023',
      message = 'PLACEMENT_FINANCIAL_CLEARANCE_INVALID';
  end if;

  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id;

  if not found then
    return query
    select
      null::uuid,
      null::bigint,
      null::text,
      0::bigint,
      0::bigint,
      0::bigint,
      0::bigint,
      false,
      false,
      true;
    return;
  end if;

  select count(*)
  into v_requirement_count
  from public.placement_payment_requirements as requirement
  where requirement.organization_id = p_org_id
    and requirement.placement_id = p_placement_id;

  if v_requirement_count <> 1 then
    return query
    select
      null::uuid,
      null::bigint,
      v_placement.currency,
      0::bigint,
      0::bigint,
      0::bigint,
      0::bigint,
      false,
      false,
      true;
    return;
  end if;

  select requirement.*
  into v_requirement
  from public.placement_payment_requirements as requirement
  where requirement.organization_id = p_org_id
    and requirement.placement_id = p_placement_id;

  if v_requirement.required_amount_cents <= 0
    or v_requirement.required_amount_cents <> v_placement.sale_price_cents
    or v_requirement.currency <> v_placement.currency
    or v_requirement.advertiser_id <> v_placement.advertiser_id
    or v_requirement.campaign_id <> v_placement.campaign_id
  then
    v_conflict := true;
  end if;

  select count(*)
  into v_waiver_count
  from public.placement_payment_waivers as waiver
  where waiver.organization_id = p_org_id
    and waiver.payment_requirement_id = v_requirement.id;

  if v_waiver_count > 1 then
    v_conflict := true;
  end if;

  select count(*)
  into v_duplicate_clearance_count
  from (
    select clearance.receipt_id
    from public.payment_receipt_clearances as clearance
    join public.payment_allocations as allocation
      on allocation.organization_id = clearance.organization_id
      and allocation.receipt_id = clearance.receipt_id
    where allocation.organization_id = p_org_id
      and allocation.payment_requirement_id = v_requirement.id
    group by clearance.receipt_id
    having count(*) > 1
  ) as duplicate_clearance;

  if v_duplicate_clearance_count > 0 then
    v_conflict := true;
  end if;

  select count(*)
  into v_bad_allocation_count
  from public.payment_allocations as allocation
  join public.payment_receipts as receipt
    on receipt.organization_id = allocation.organization_id
    and receipt.id = allocation.receipt_id
  where allocation.organization_id = p_org_id
    and allocation.payment_requirement_id = v_requirement.id
    and (
      allocation.placement_id <> v_requirement.placement_id
      or allocation.advertiser_id <> v_requirement.advertiser_id
      or receipt.advertiser_id <> v_requirement.advertiser_id
      or receipt.currency <> v_requirement.currency
    );

  if v_bad_allocation_count > 0 then
    v_conflict := true;
  end if;

  select count(*)
  into v_overreversed_count
  from (
    select
      allocation.id,
      allocation.allocated_amount_cents,
      coalesce(sum(reversal.reversal_amount_cents), 0) as reversed_total
    from public.payment_allocations as allocation
    left join public.payment_allocation_reversals as reversal
      on reversal.organization_id = allocation.organization_id
      and reversal.payment_allocation_id = allocation.id
    where allocation.organization_id = p_org_id
      and allocation.payment_requirement_id = v_requirement.id
    group by allocation.id, allocation.allocated_amount_cents
    having coalesce(sum(reversal.reversal_amount_cents), 0)
      > allocation.allocated_amount_cents
  ) as overreversed;

  if v_overreversed_count > 0 then
    v_conflict := true;
  end if;

  select coalesce(sum(allocation.allocated_amount_cents::numeric), 0)
  into v_gross_allocated_numeric
  from public.payment_allocations as allocation
  where allocation.organization_id = p_org_id
    and allocation.payment_requirement_id = v_requirement.id;

  select coalesce(sum(allocation.allocated_amount_cents::numeric), 0)
  into v_cleared_allocated_numeric
  from public.payment_allocations as allocation
  where allocation.organization_id = p_org_id
    and allocation.payment_requirement_id = v_requirement.id
    and exists (
      select 1
      from public.payment_receipt_clearances as clearance
      where clearance.organization_id = allocation.organization_id
        and clearance.receipt_id = allocation.receipt_id
    );

  select coalesce(sum(reversal.reversal_amount_cents::numeric), 0)
  into v_reversed_numeric
  from public.payment_allocation_reversals as reversal
  join public.payment_allocations as allocation
    on allocation.organization_id = reversal.organization_id
    and allocation.id = reversal.payment_allocation_id
  where allocation.organization_id = p_org_id
    and allocation.payment_requirement_id = v_requirement.id
    and exists (
      select 1
      from public.payment_receipt_clearances as clearance
      where clearance.organization_id = allocation.organization_id
        and clearance.receipt_id = allocation.receipt_id
    );

  v_net_cleared_numeric := v_cleared_allocated_numeric - v_reversed_numeric;

  if abs(v_gross_allocated_numeric) > v_bigint_limit
    or abs(v_cleared_allocated_numeric) > v_bigint_limit
    or abs(v_reversed_numeric) > v_bigint_limit
    or abs(v_net_cleared_numeric) > v_bigint_limit
  then
    v_conflict := true;
  end if;

  return query
  select
    v_requirement.id,
    v_requirement.required_amount_cents,
    v_requirement.currency,
    case
      when abs(coalesce(v_gross_allocated_numeric, 0)) > v_bigint_limit
        then null::bigint
      else coalesce(v_gross_allocated_numeric, 0)::bigint
    end,
    case
      when abs(coalesce(v_cleared_allocated_numeric, 0)) > v_bigint_limit
        then null::bigint
      else coalesce(v_cleared_allocated_numeric, 0)::bigint
    end,
    case
      when abs(coalesce(v_reversed_numeric, 0)) > v_bigint_limit
        then null::bigint
      else coalesce(v_reversed_numeric, 0)::bigint
    end,
    case
      when abs(coalesce(v_net_cleared_numeric, 0)) > v_bigint_limit
        then null::bigint
      else coalesce(v_net_cleared_numeric, 0)::bigint
    end,
    v_waiver_count = 1,
    case
      when v_conflict then false
      when v_waiver_count = 1 then true
      else coalesce(v_net_cleared_numeric, 0)
          >= v_requirement.required_amount_cents
    end,
    v_conflict;
end
$$;

revoke all on function public.calculate_placement_financial_clearance(
  uuid,
  uuid
)
from public, anon, authenticated;

grant execute on function public.calculate_placement_financial_clearance(
  uuid,
  uuid
) to service_role;

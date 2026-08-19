-- Command Center resolution paths stay narrow: opaque financial focus resolution
-- and one selected-Organization timezone correction command.

create function public.resolve_command_center_payment_navigation(
  p_org_id uuid,
  p_navigation_key text
)
returns table(
  action_code text,
  placement_id uuid,
  receipt_id uuid
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_action_code text;
  v_placement_id uuid;
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
begin
  if p_navigation_key is null
    or p_navigation_key !~ '^ccn1_[0-9a-f]{64}$'
  then
    raise exception using
      errcode = '22023', message = 'COMMAND_CENTER_NAVIGATION_INVALID';
  end if;

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  if v_actor.actor_role not in ('owner', 'administrator', 'finance') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select attention.action_code, attention.subject_id
  into v_action_code, v_placement_id
  from public.get_command_center_operational_attention(p_org_id, 200) as attention
  where attention.kind = 'financial'
    and attention.subject_type = 'placement'
    and attention.navigation_key = p_navigation_key
    and attention.can_act
    and attention.action_code in (
      'financial_requirement_create',
      'financial_receipt_clear',
      'financial_receipt_allocate',
      'financial_resolve'
    )
  limit 1;

  if not found then
    return;
  end if;

  if v_action_code = 'financial_receipt_clear' then
    return query
    select v_action_code, placement.id, receipt.id
    from public.placements as placement
    join public.payment_receipts as receipt
      on receipt.organization_id = placement.organization_id
      and receipt.advertiser_id = placement.advertiser_id
      and receipt.currency = placement.currency
    where placement.organization_id = p_org_id
      and placement.id = v_placement_id
      and placement.status in ('reserved', 'confirmed')
      and receipt.received_at <= v_statement_at
      and not exists (
        select 1
        from public.payment_receipt_clearances as clearance
        where clearance.organization_id = p_org_id
          and clearance.receipt_id = receipt.id
      )
      and (
        exists (
          select 1
          from public.payment_allocations as allocation
          where allocation.organization_id = p_org_id
            and allocation.receipt_id = receipt.id
            and allocation.placement_id = placement.id
        )
        or receipt.gross_amount_cents::numeric > (
          select coalesce(
            pg_catalog.sum(allocation.allocated_amount_cents::numeric), 0
          )
          from public.payment_allocations as allocation
          where allocation.organization_id = p_org_id
            and allocation.receipt_id = receipt.id
        )
      )
    order by receipt.received_at, receipt.id
    limit 2000;
    return;
  end if;

  if v_action_code = 'financial_receipt_allocate' then
    return query
    select v_action_code, placement.id, receipt.id
    from public.placements as placement
    join public.payment_receipts as receipt
      on receipt.organization_id = placement.organization_id
      and receipt.advertiser_id = placement.advertiser_id
      and receipt.currency = placement.currency
    join public.payment_receipt_clearances as clearance
      on clearance.organization_id = receipt.organization_id
      and clearance.receipt_id = receipt.id
    where placement.organization_id = p_org_id
      and placement.id = v_placement_id
      and placement.status in ('reserved', 'confirmed')
      and clearance.cleared_at <= v_statement_at
      and receipt.gross_amount_cents::numeric > (
        select coalesce(
          pg_catalog.sum(allocation.allocated_amount_cents::numeric), 0
        )
        from public.payment_allocations as allocation
        where allocation.organization_id = p_org_id
          and allocation.receipt_id = receipt.id
      )
    order by receipt.received_at, receipt.id
    limit 2000;
    return;
  end if;

  return query select v_action_code, v_placement_id, null::uuid;
end
$$;

alter function public.resolve_command_center_payment_navigation(uuid, text)
  owner to postgres;
revoke all on function public.resolve_command_center_payment_navigation(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.resolve_command_center_payment_navigation(uuid, text)
  to authenticated;

create function public.get_selected_organization_timezone_settings(
  p_org_id uuid
)
returns table(
  timezone text,
  context_key text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    organization.timezone,
    public.command_center_navigation_key(
      p_org_id, 'organization_configuration', p_org_id
    )
  from public.organizations as organization
  where organization.id = p_org_id
    and organization.status = 'active';
end
$$;

alter function public.get_selected_organization_timezone_settings(uuid)
  owner to postgres;
revoke all on function public.get_selected_organization_timezone_settings(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.get_selected_organization_timezone_settings(uuid)
  to authenticated;

create function public.update_selected_organization_timezone(
  p_org_id uuid,
  p_context_key text,
  p_expected_timezone text,
  p_timezone text
)
returns table(
  timezone text,
  changed boolean,
  replayed boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_current_timezone text;
begin
  if p_context_key is null
    or p_context_key !~ '^ccn1_[0-9a-f]{64}$'
    or p_expected_timezone is null
    or pg_catalog.char_length(p_expected_timezone) not between 1 and 100
    or p_timezone is null
    or p_timezone <> pg_catalog.btrim(p_timezone)
    or pg_catalog.char_length(p_timezone) not between 1 and 100
    or not exists (
      select 1
      from pg_catalog.pg_timezone_names as accepted
      where accepted.name = p_timezone
    )
  then
    raise exception using
      errcode = '22023', message = 'ORGANIZATION_TIMEZONE_INVALID';
  end if;

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if p_context_key <> public.command_center_navigation_key(
    p_org_id, 'organization_configuration', p_org_id
  ) then
    raise exception using
      errcode = '40001', message = 'ORGANIZATION_CONTEXT_STALE';
  end if;

  select organization.timezone
  into v_current_timezone
  from public.organizations as organization
  where organization.id = p_org_id
    and organization.status = 'active'
  for update;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if v_current_timezone = p_timezone then
    return query select v_current_timezone, false, true;
    return;
  end if;

  if v_current_timezone is distinct from p_expected_timezone then
    raise exception using
      errcode = '40001', message = 'ORGANIZATION_TIMEZONE_STALE';
  end if;

  update public.organizations as organization
  set timezone = p_timezone
  where organization.id = p_org_id;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  ) values (
    p_org_id,
    auth.uid(),
    'organization.timezone_updated',
    'organization',
    p_org_id,
    pg_catalog.jsonb_build_object(
      'previous_timezone', v_current_timezone,
      'timezone', p_timezone
    )
  );

  return query select p_timezone, true, false;
end
$$;

alter function public.update_selected_organization_timezone(uuid, text, text, text)
  owner to postgres;
revoke all on function public.update_selected_organization_timezone(uuid, text, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.update_selected_organization_timezone(uuid, text, text, text)
  to authenticated;

-- Defense-in-depth lifecycle guards for campaigns that have entered the
-- immutable production lifecycle. Guard lookups are deliberately read-only:
-- controlled writers retain their existing aggregate locks, and no trigger
-- introduces a campaign-after-Placement row-lock dependency.

create function public.is_campaign_in_protected_production_state(
  p_org_id uuid,
  p_campaign_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.campaigns as campaign
    join public.campaign_production_releases as release
      on release.organization_id = campaign.organization_id
      and release.campaign_id = campaign.id
    where campaign.organization_id = p_org_id
      and campaign.id = p_campaign_id
      and campaign.status in (
        'ready_for_print',
        'sent_to_printer',
        'mailed_or_published',
        'completed'
      )
  )
$$;

alter function public.is_campaign_in_protected_production_state(uuid, uuid)
  owner to postgres;
revoke all on function public.is_campaign_in_protected_production_state(
  uuid,
  uuid
) from public, anon, authenticated, service_role;

create function public.is_campaign_release_ready_for_print(
  p_org_id uuid,
  p_campaign_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.campaigns as campaign
    join public.campaign_production_releases as release
      on release.organization_id = campaign.organization_id
      and release.campaign_id = campaign.id
    where campaign.organization_id = p_org_id
      and campaign.id = p_campaign_id
      and campaign.status = 'ready_for_print'
  )
$$;

alter function public.is_campaign_release_ready_for_print(uuid, uuid)
  owner to postgres;
revoke all on function public.is_campaign_release_ready_for_print(uuid, uuid)
  from public, anon, authenticated, service_role;

create function public.guard_campaign_slot_production_composition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old_protected boolean := false;
  v_new_protected boolean := false;
begin
  if tg_op <> 'INSERT' then
    v_old_protected := public.is_campaign_in_protected_production_state(
      old.organization_id,
      old.campaign_id
    );
  end if;

  if tg_op <> 'DELETE' then
    v_new_protected := public.is_campaign_in_protected_production_state(
      new.organization_id,
      new.campaign_id
    );
  end if;

  if tg_op = 'INSERT' and v_new_protected then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  elsif tg_op = 'DELETE' and v_old_protected then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  elsif tg_op = 'UPDATE'
    and (v_old_protected or v_new_protected)
    and (
      pg_catalog.to_jsonb(new) - 'updated_at'
        is distinct from pg_catalog.to_jsonb(old) - 'updated_at'
    )
  then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end
$$;

alter function public.guard_campaign_slot_production_composition()
  owner to postgres;
revoke all on function public.guard_campaign_slot_production_composition()
  from public, anon, authenticated, service_role;

create trigger campaign_slots_production_composition_guard
before insert or update or delete on public.campaign_slots
for each row
execute function public.guard_campaign_slot_production_composition();

create function public.guard_placement_production_composition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old_protected boolean := false;
  v_new_protected boolean := false;
begin
  if tg_op <> 'INSERT' then
    v_old_protected := public.is_campaign_in_protected_production_state(
      old.organization_id,
      old.campaign_id
    );
  end if;

  if tg_op <> 'DELETE' then
    v_new_protected := public.is_campaign_in_protected_production_state(
      new.organization_id,
      new.campaign_id
    );
  end if;

  if tg_op = 'INSERT' and v_new_protected then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  elsif tg_op = 'DELETE' and v_old_protected then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  elsif tg_op = 'UPDATE'
    and (v_old_protected or v_new_protected)
    and (
      pg_catalog.to_jsonb(new) - 'updated_at'
        is distinct from pg_catalog.to_jsonb(old) - 'updated_at'
    )
  then
    if new.artwork_status is distinct from old.artwork_status then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE';
    end if;

    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end
$$;

alter function public.guard_placement_production_composition()
  owner to postgres;
revoke all on function public.guard_placement_production_composition()
  from public, anon, authenticated, service_role;

create trigger placements_production_composition_guard
before insert or update or delete on public.placements
for each row
execute function public.guard_placement_production_composition();

create function public.guard_campaign_production_artwork_evidence()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old_org_id uuid;
  v_old_campaign_id uuid;
  v_new_org_id uuid;
  v_new_campaign_id uuid;
  v_old_protected boolean := false;
  v_new_protected boolean := false;
begin
  if tg_table_name = 'artwork_packages' then
    if tg_op <> 'INSERT' then
      select placement.organization_id, placement.campaign_id
      into v_old_org_id, v_old_campaign_id
      from public.placements as placement
      where placement.organization_id = old.organization_id
        and placement.id = old.placement_id;
    end if;
    if tg_op <> 'DELETE' then
      select placement.organization_id, placement.campaign_id
      into v_new_org_id, v_new_campaign_id
      from public.placements as placement
      where placement.organization_id = new.organization_id
        and placement.id = new.placement_id;
    end if;
  elsif tg_table_name = 'artwork_versions' then
    if tg_op <> 'INSERT' then
      select package.organization_id, placement.campaign_id
      into v_old_org_id, v_old_campaign_id
      from public.artwork_packages as package
      join public.placements as placement
        on placement.organization_id = package.organization_id
        and placement.id = package.placement_id
      where package.organization_id = old.organization_id
        and package.id = old.artwork_package_id;
    end if;
    if tg_op <> 'DELETE' then
      select package.organization_id, placement.campaign_id
      into v_new_org_id, v_new_campaign_id
      from public.artwork_packages as package
      join public.placements as placement
        on placement.organization_id = package.organization_id
        and placement.id = package.placement_id
      where package.organization_id = new.organization_id
        and package.id = new.artwork_package_id;
    end if;
  elsif tg_table_name = 'artwork_assets' then
    if tg_op <> 'INSERT' then
      select version.organization_id, placement.campaign_id
      into v_old_org_id, v_old_campaign_id
      from public.artwork_versions as version
      join public.artwork_packages as package
        on package.organization_id = version.organization_id
        and package.id = version.artwork_package_id
      join public.placements as placement
        on placement.organization_id = package.organization_id
        and placement.id = package.placement_id
      where version.organization_id = old.organization_id
        and version.id = old.artwork_version_id;
    end if;
    if tg_op <> 'DELETE' then
      select version.organization_id, placement.campaign_id
      into v_new_org_id, v_new_campaign_id
      from public.artwork_versions as version
      join public.artwork_packages as package
        on package.organization_id = version.organization_id
        and package.id = version.artwork_package_id
      join public.placements as placement
        on placement.organization_id = package.organization_id
        and placement.id = package.placement_id
      where version.organization_id = new.organization_id
        and version.id = new.artwork_version_id;
    end if;
  elsif tg_table_name = 'artwork_review_decisions' then
    if tg_op <> 'INSERT' then
      select placement.organization_id, placement.campaign_id
      into v_old_org_id, v_old_campaign_id
      from public.placements as placement
      where placement.organization_id = old.organization_id
        and placement.id = old.placement_id;
    end if;
    if tg_op <> 'DELETE' then
      select placement.organization_id, placement.campaign_id
      into v_new_org_id, v_new_campaign_id
      from public.placements as placement
      where placement.organization_id = new.organization_id
        and placement.id = new.placement_id;
    end if;
  elsif tg_table_name = 'artwork_print_ready_releases' then
    if tg_op <> 'INSERT' then
      select placement.organization_id, placement.campaign_id
      into v_old_org_id, v_old_campaign_id
      from public.placements as placement
      where placement.organization_id = old.organization_id
        and placement.id = old.placement_id;
    end if;
    if tg_op <> 'DELETE' then
      select placement.organization_id, placement.campaign_id
      into v_new_org_id, v_new_campaign_id
      from public.placements as placement
      where placement.organization_id = new.organization_id
        and placement.id = new.placement_id;
    end if;
  end if;

  if tg_op <> 'INSERT' and v_old_campaign_id is not null then
    v_old_protected := public.is_campaign_in_protected_production_state(
      v_old_org_id,
      v_old_campaign_id
    );
  end if;
  if tg_op <> 'DELETE' and v_new_campaign_id is not null then
    v_new_protected := public.is_campaign_in_protected_production_state(
      v_new_org_id,
      v_new_campaign_id
    );
  end if;

  if (tg_op = 'INSERT' and v_new_protected)
    or (tg_op = 'DELETE' and v_old_protected)
    or (
      tg_op = 'UPDATE'
      and (v_old_protected or v_new_protected)
      and (
        pg_catalog.to_jsonb(new) - 'updated_at'
          is distinct from pg_catalog.to_jsonb(old) - 'updated_at'
      )
    )
  then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end
$$;

alter function public.guard_campaign_production_artwork_evidence()
  owner to postgres;
revoke all on function public.guard_campaign_production_artwork_evidence()
  from public, anon, authenticated, service_role;

create trigger artwork_packages_production_lifecycle_guard
before insert or update or delete on public.artwork_packages
for each row
execute function public.guard_campaign_production_artwork_evidence();

create trigger artwork_versions_production_lifecycle_guard
before insert or update or delete on public.artwork_versions
for each row
execute function public.guard_campaign_production_artwork_evidence();

create trigger artwork_assets_production_lifecycle_guard
before insert or update or delete on public.artwork_assets
for each row
execute function public.guard_campaign_production_artwork_evidence();

create trigger artwork_review_decisions_production_lifecycle_guard
before insert or update or delete on public.artwork_review_decisions
for each row
execute function public.guard_campaign_production_artwork_evidence();

create trigger artwork_print_ready_releases_production_lifecycle_guard
before insert or update or delete on public.artwork_print_ready_releases
for each row
execute function public.guard_campaign_production_artwork_evidence();

create function public.guard_campaign_production_financial_evidence()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org_id uuid;
  v_campaign_id uuid;
begin
  if tg_table_name = 'placement_payment_requirements' then
    if public.is_campaign_in_protected_production_state(
      new.organization_id,
      new.campaign_id
    ) then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PAYMENT_REQUIREMENT_IMMUTABLE';
    end if;
  elsif tg_table_name = 'placement_payment_waivers' then
    select requirement.organization_id, requirement.campaign_id
    into v_org_id, v_campaign_id
    from public.placement_payment_requirements as requirement
    where requirement.organization_id = new.organization_id
      and requirement.id = new.payment_requirement_id;

    if v_campaign_id is not null
      and public.is_campaign_in_protected_production_state(
        v_org_id,
        v_campaign_id
      )
    then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_WAIVER_IMMUTABLE';
    end if;
  elsif tg_table_name = 'payment_allocation_reversals' then
    select allocation.organization_id, placement.campaign_id
    into v_org_id, v_campaign_id
    from public.payment_allocations as allocation
    join public.placements as placement
      on placement.organization_id = allocation.organization_id
      and placement.id = allocation.placement_id
    where allocation.organization_id = new.organization_id
      and allocation.id = new.payment_allocation_id;

    if v_campaign_id is not null
      and public.is_campaign_release_ready_for_print(
        v_org_id,
        v_campaign_id
      )
    then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_REVERSAL_BLOCKED';
    end if;
  end if;

  return new;
end
$$;

alter function public.guard_campaign_production_financial_evidence()
  owner to postgres;
revoke all on function public.guard_campaign_production_financial_evidence()
  from public, anon, authenticated, service_role;

create trigger placement_payment_requirements_production_lifecycle_guard
before insert on public.placement_payment_requirements
for each row
execute function public.guard_campaign_production_financial_evidence();

create trigger placement_payment_waivers_production_lifecycle_guard
before insert on public.placement_payment_waivers
for each row
execute function public.guard_campaign_production_financial_evidence();

create trigger payment_allocation_reversals_production_lifecycle_guard
before insert on public.payment_allocation_reversals
for each row
execute function public.guard_campaign_production_financial_evidence();

-- Replacement required for lifecycle-guard compatibility.
-- Lock order: campaign -> all campaign slots -> active Placements -> linked
-- Opportunities. The campaign is then marked canceled before dependent rows
-- are cleaned, so the row guards observe a non-protected current lifecycle.
create or replace function public.cancel_campaign(
  org_id uuid,
  campaign_id uuid,
  reason text
)
returns table(
  authoritative_campaign_id uuid,
  status public.campaign_status
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  old_status public.campaign_status;
  actor_role public.organization_role;
  placement_row record;
  released integer;
  occurred_at timestamptz := pg_catalog.now();
  clean_reason text := pg_catalog.btrim(reason);
begin
  if uid is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if clean_reason is null
    or pg_catalog.length(clean_reason) not between 1 and 500
  then
    raise exception using errcode = '22023', message = 'INVALID_CANCELLATION';
  end if;

  select membership.role
  into actor_role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = org_id
    and membership.user_id = uid
    and membership.status = 'active';

  if actor_role is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select campaign.status
  into old_status
  from public.campaigns as campaign
  where campaign.id = cancel_campaign.campaign_id
    and campaign.organization_id = cancel_campaign.org_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_CAMPAIGN';
  end if;

  if old_status in ('completed', 'canceled') then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_ALREADY_TERMINAL';
  end if;

  if not (
    actor_role in ('owner', 'administrator')
    or (
      actor_role = 'sales_manager'
      and old_status in ('draft', 'selling', 'artwork_collection')
    )
  ) then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED';
  end if;

  perform 1
  from public.campaign_slots as slot
  where slot.organization_id = org_id
    and slot.campaign_id = cancel_campaign.campaign_id
  order by slot.id
  for update;

  perform 1
  from public.placements as placement
  where placement.organization_id = org_id
    and placement.campaign_id = cancel_campaign.campaign_id
    and placement.status in ('held', 'reserved', 'confirmed')
  order by placement.id
  for update;

  perform 1
  from public.opportunities as opportunity
  where opportunity.organization_id = org_id
    and opportunity.id in (
      select placement.opportunity_id
      from public.placements as placement
      where placement.organization_id = org_id
        and placement.campaign_id = cancel_campaign.campaign_id
        and placement.status in ('held', 'reserved', 'confirmed')
    )
  order by opportunity.id
  for update;

  update public.campaigns as campaign
  set status = 'canceled'
  where campaign.organization_id = org_id
    and campaign.id = cancel_campaign.campaign_id;

  for placement_row in
    select placement.id, placement.opportunity_id, placement.campaign_slot_id
    from public.placements as placement
    where placement.organization_id = org_id
      and placement.campaign_id = cancel_campaign.campaign_id
      and placement.status in ('held', 'reserved', 'confirmed')
    order by placement.id
  loop
    update public.placements as placement
    set status = 'canceled',
        canceled_at = occurred_at,
        cancellation_reason = clean_reason
    where placement.id = placement_row.id;

    update public.opportunities as opportunity
    set stage = 'lost'
    where opportunity.id = placement_row.opportunity_id
      and opportunity.stage <> 'lost';

    if found then
      insert into public.audit_events(
        organization_id,
        actor_user_id,
        event_type,
        entity_type,
        entity_id,
        details
      ) values (
        org_id,
        uid,
        'opportunity.status_changed',
        'opportunity',
        placement_row.opportunity_id,
        pg_catalog.jsonb_build_object(
          'campaign_id', campaign_id,
          'placement_id', placement_row.id,
          'old_status', 'reserved',
          'new_status', 'lost',
          'reason', clean_reason,
          'occurred_at', occurred_at
        )
      );
    end if;

    update public.campaign_slots as slot
    set status = 'available'
    where slot.id = placement_row.campaign_slot_id
      and slot.status in ('held', 'reserved', 'sold')
      and not exists (
        select 1
        from public.placements as other
        where other.campaign_slot_id = placement_row.campaign_slot_id
          and other.id <> placement_row.id
          and other.status in ('held', 'reserved', 'confirmed')
      );
    get diagnostics released = row_count;

    insert into public.audit_events(
      organization_id,
      actor_user_id,
      event_type,
      entity_type,
      entity_id,
      details
    ) values (
      org_id,
      uid,
      'placement.canceled',
      'placement',
      placement_row.id,
      pg_catalog.jsonb_build_object(
        'campaign_id', campaign_id,
        'opportunity_id', placement_row.opportunity_id,
        'slot_id', placement_row.campaign_slot_id,
        'reason', clean_reason,
        'occurred_at', occurred_at
      )
    );

    if released = 1 then
      insert into public.audit_events(
        organization_id,
        actor_user_id,
        event_type,
        entity_type,
        entity_id,
        details
      ) values (
        org_id,
        uid,
        'slot.released',
        'campaign_slot',
        placement_row.campaign_slot_id,
        pg_catalog.jsonb_build_object(
          'campaign_id', campaign_id,
          'placement_id', placement_row.id,
          'opportunity_id', placement_row.opportunity_id,
          'reason', clean_reason,
          'occurred_at', occurred_at
        )
      );
    end if;
  end loop;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  ) values (
    org_id,
    uid,
    'campaign.status_changed',
    'campaign',
    campaign_id,
    pg_catalog.jsonb_build_object(
      'old_status', old_status,
      'new_status', 'canceled',
      'reason', clean_reason,
      'occurred_at', occurred_at
    )
  );

  return query
  select campaign_id, 'canceled'::public.campaign_status;
end
$$;

alter function public.cancel_campaign(uuid, uuid, text) owner to postgres;
revoke all on function public.cancel_campaign(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.cancel_campaign(uuid, uuid, text)
  to authenticated;

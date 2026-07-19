-- Make artwork requests authoritative: generic transitions cannot request
-- artwork, and the request RPC creates the package, status change, and audits.

create or replace function public.transition_artwork_status(
  org_id uuid,
  placement_id uuid,
  new_status public.artwork_status
)
returns table(
  authoritative_placement_id uuid,
  campaign_id uuid,
  artwork_status public.artwork_status
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  placement_row public.placements;
  actor_role public.organization_role;
  actor_membership_id uuid;
  opportunity_assigned_membership_id uuid;
  is_assigned boolean := false;
begin
  if uid is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.role, membership.id
  into actor_role, actor_membership_id
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = transition_artwork_status.org_id
    and membership.user_id = uid
    and membership.status = 'active';

  if actor_role is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select placement.*
  into placement_row
  from public.placements as placement
  where placement.id = transition_artwork_status.placement_id
    and placement.organization_id = transition_artwork_status.org_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_PLACEMENT';
  end if;

  select opportunity.assigned_membership_id
  into opportunity_assigned_membership_id
  from public.opportunities as opportunity
  where opportunity.id = placement_row.opportunity_id
    and opportunity.organization_id = placement_row.organization_id;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_PLACEMENT';
  end if;

  is_assigned :=
    actor_membership_id = placement_row.assigned_membership_id
    or actor_membership_id = opportunity_assigned_membership_id;

  if placement_row.status = 'canceled' then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_ALREADY_CANCELED';
  end if;

  if placement_row.artwork_status = 'print_ready' then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_ALREADY_TERMINAL';
  end if;

  if not (
    (
      placement_row.artwork_status = 'not_requested'
      and new_status = 'requested'
    )
    or (
      placement_row.artwork_status = 'requested'
      and new_status = 'received'
    )
    or (
      placement_row.artwork_status = 'received'
      and new_status in ('revision_required', 'approved')
    )
    or (
      placement_row.artwork_status = 'revision_required'
      and new_status = 'received'
    )
    or (
      placement_row.artwork_status = 'approved'
      and new_status = 'print_ready'
    )
  ) then
    raise exception using
      errcode = '55000',
      message = 'INVALID_ARTWORK_TRANSITION';
  end if;

  if not (
    actor_role in ('owner', 'administrator')
    or (
      actor_role = 'sales_manager'
      and new_status in ('requested', 'received', 'revision_required')
    )
    or (
      actor_role = 'designer'
      and new_status in (
        'requested',
        'received',
        'revision_required',
        'print_ready'
      )
    )
    or (
      actor_role = 'salesperson'
      and is_assigned
      and new_status in ('requested', 'received', 'revision_required')
    )
  ) then
    raise exception using
      errcode = '42501',
      message = 'ARTWORK_TRANSITION_NOT_AUTHORIZED';
  end if;

  if placement_row.artwork_status = 'not_requested'
    and new_status = 'requested'
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_REQUEST_REQUIRED';
  end if;

  update public.placements as placement
  set artwork_status = new_status
  where placement.id = transition_artwork_status.placement_id;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  )
  values (
    org_id,
    uid,
    'placement.artwork_status_changed',
    'placement',
    placement_id,
    jsonb_build_object(
      'campaign_id', placement_row.campaign_id,
      'old_artwork_status', placement_row.artwork_status,
      'new_artwork_status', new_status
    )
  );

  return query
  select
    transition_artwork_status.placement_id,
    placement_row.campaign_id,
    new_status;
end
$$;

revoke execute on function public.transition_artwork_status(
  uuid,
  uuid,
  public.artwork_status
) from public, anon;

grant execute on function public.transition_artwork_status(
  uuid,
  uuid,
  public.artwork_status
) to authenticated;

create function public.request_placement_artwork(
  p_org_id uuid,
  p_placement_id uuid,
  p_requirement_summary text,
  p_required_asset_count integer,
  p_due_at timestamptz
)
returns table(
  artwork_package_id uuid,
  placement_id uuid,
  artwork_status public.artwork_status,
  due_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  clean_requirement_summary text := trim(p_requirement_summary);
  placement_row public.placements;
  actor_role public.organization_role;
  actor_membership_id uuid;
  opportunity_assigned_membership_id uuid;
  new_artwork_package_id uuid;
  is_assigned boolean := false;
begin
  if uid is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.role, membership.id
  into actor_role, actor_membership_id
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id
    and membership.user_id = uid
    and membership.status = 'active';

  if actor_role is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if clean_requirement_summary is null
    or length(clean_requirement_summary) not between 1 and 2000
    or p_required_asset_count is null
    or p_required_asset_count not between 1 and 50
    or p_due_at is null
  then
    raise exception using
      errcode = '22023',
      message = 'INVALID_ARTWORK_REQUEST';
  end if;

  select placement.*
  into placement_row
  from public.placements as placement
  where placement.id = p_placement_id
    and placement.organization_id = p_org_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_PLACEMENT';
  end if;

  select opportunity.assigned_membership_id
  into opportunity_assigned_membership_id
  from public.opportunities as opportunity
  where opportunity.id = placement_row.opportunity_id
    and opportunity.organization_id = placement_row.organization_id;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_PLACEMENT';
  end if;

  is_assigned :=
    actor_membership_id = placement_row.assigned_membership_id
    or actor_membership_id = opportunity_assigned_membership_id;

  if not (
    actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
    or (
      actor_role = 'salesperson'
      and is_assigned
    )
  ) then
    raise exception using
      errcode = '42501',
      message = 'ARTWORK_TRANSITION_NOT_AUTHORIZED';
  end if;

  if placement_row.status = 'canceled' then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_ALREADY_CANCELED';
  end if;

  if exists (
    select 1
    from public.artwork_packages as package
    where package.organization_id = p_org_id
      and package.placement_id = p_placement_id
  ) then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_PACKAGE_ALREADY_EXISTS';
  end if;

  if placement_row.artwork_status <> 'not_requested' then
    raise exception using
      errcode = '55000',
      message = 'INVALID_ARTWORK_REQUEST_STATUS';
  end if;

  insert into public.artwork_packages(
    organization_id,
    placement_id,
    requirement_summary,
    required_asset_count,
    due_at,
    requested_by_membership_id,
    current_version_id
  )
  values (
    p_org_id,
    p_placement_id,
    clean_requirement_summary,
    p_required_asset_count,
    p_due_at,
    actor_membership_id,
    null
  )
  returning id into new_artwork_package_id;

  update public.placements as placement
  set artwork_status = 'requested'::public.artwork_status
  where placement.id = p_placement_id;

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
    uid,
    'placement.artwork_status_changed',
    'placement',
    p_placement_id,
    jsonb_build_object(
      'campaign_id', placement_row.campaign_id,
      'old_artwork_status', placement_row.artwork_status,
      'new_artwork_status', 'requested'::public.artwork_status
    )
  );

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
    uid,
    'artwork.request_created',
    'artwork_package',
    new_artwork_package_id,
    jsonb_build_object(
      'placement_id', p_placement_id,
      'required_asset_count', p_required_asset_count,
      'due_at', p_due_at
    )
  );

  return query
  select
    new_artwork_package_id,
    p_placement_id,
    'requested'::public.artwork_status,
    p_due_at;
end
$$;

revoke all on function public.request_placement_artwork(
  uuid,
  uuid,
  text,
  integer,
  timestamptz
) from public, anon;

grant execute on function public.request_placement_artwork(
  uuid,
  uuid,
  text,
  integer,
  timestamptz
) to authenticated;

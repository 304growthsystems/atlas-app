-- Atomically release the exact current approved immutable artwork version.
-- The placement row remains the serialization boundary shared with artwork
-- request, version recording, intake consumption, review, and transitions.

alter table public.artwork_review_decisions
  add constraint artwork_review_decisions_release_reference_key
  unique (
    organization_id,
    id,
    placement_id,
    artwork_package_id,
    artwork_version_id
  );

create table public.artwork_print_ready_releases (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  placement_id uuid not null,
  artwork_package_id uuid not null,
  artwork_version_id uuid not null,
  approval_review_decision_id uuid not null,
  releasing_membership_id uuid not null,
  created_at timestamptz not null default now(),
  constraint artwork_print_ready_releases_package_placement_fk
    foreign key (organization_id, artwork_package_id, placement_id)
    references public.artwork_packages(
      organization_id,
      id,
      placement_id
    ),
  constraint artwork_print_ready_releases_version_package_fk
    foreign key (organization_id, artwork_version_id, artwork_package_id)
    references public.artwork_versions(
      organization_id,
      id,
      artwork_package_id
    ),
  constraint artwork_print_ready_releases_approval_decision_fk
    foreign key (
      organization_id,
      approval_review_decision_id,
      placement_id,
      artwork_package_id,
      artwork_version_id
    )
    references public.artwork_review_decisions(
      organization_id,
      id,
      placement_id,
      artwork_package_id,
      artwork_version_id
    ),
  constraint artwork_print_ready_releases_releaser_fk
    foreign key (organization_id, releasing_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint artwork_print_ready_releases_version_key
    unique (artwork_version_id)
);

create index artwork_print_ready_releases_org_placement_created_idx
  on public.artwork_print_ready_releases(
    organization_id,
    placement_id,
    created_at desc
  );

create function public.require_artwork_print_ready_release_approval()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from public.artwork_review_decisions as review
    where review.organization_id = new.organization_id
      and review.id = new.approval_review_decision_id
      and review.placement_id = new.placement_id
      and review.artwork_package_id = new.artwork_package_id
      and review.artwork_version_id = new.artwork_version_id
      and review.decision = 'approve'
  ) then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_REVIEW_STATE_CONFLICT';
  end if;

  return new;
end
$$;

revoke all on function public.require_artwork_print_ready_release_approval()
  from public, anon, authenticated;

create trigger artwork_print_ready_releases_require_approval
before insert on public.artwork_print_ready_releases
for each row
execute function public.require_artwork_print_ready_release_approval();

create function public.reject_artwork_print_ready_release_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000',
    message = 'ARTWORK_PRINT_READY_RELEASE_IMMUTABLE';
end
$$;

revoke all on function public.reject_artwork_print_ready_release_mutation()
  from public, anon, authenticated;

create trigger artwork_print_ready_releases_reject_mutation
before update or delete on public.artwork_print_ready_releases
for each row
execute function public.reject_artwork_print_ready_release_mutation();

alter table public.artwork_print_ready_releases enable row level security;

-- Print-ready releases are part of the accepted immutable artwork history and
-- therefore use the same tenant, actor-state, role, and assignment visibility
-- model as packages, versions, assets, and review decisions.
create policy artwork_print_ready_releases_select_authorized
on public.artwork_print_ready_releases
for select
to authenticated
using (
  exists (
    select 1
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    join public.placements as placement
      on placement.organization_id = membership.organization_id
      and placement.id = artwork_print_ready_releases.placement_id
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where membership.organization_id =
        artwork_print_ready_releases.organization_id
      and membership.user_id = auth.uid()
      and membership.status = 'active'
      and (
        membership.role in (
          'owner',
          'administrator',
          'sales_manager',
          'designer'
        )
        or (
          membership.role = 'salesperson'
          and (
            membership.id = placement.assigned_membership_id
            or membership.id = opportunity.assigned_membership_id
          )
        )
      )
  )
);

revoke all on public.artwork_print_ready_releases
  from public, anon, authenticated;

grant select on public.artwork_print_ready_releases to authenticated;

create function public.release_current_artwork_version_for_print(
  p_org_id uuid,
  p_placement_id uuid,
  p_expected_version_id uuid
)
returns table(
  print_ready_release_id uuid,
  artwork_version_id uuid,
  artwork_status text,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_role public.organization_role;
  v_actor_membership_id uuid;
  v_placement public.placements;
  v_package public.artwork_packages;
  v_package_count integer;
  v_version public.artwork_versions;
  v_approval_decision public.artwork_review_decisions;
  v_approval_decision_count integer;
  v_existing_release public.artwork_print_ready_releases;
  v_existing_release_count integer;
  v_total_asset_count integer;
  v_matching_asset_count integer;
  v_malformed_asset_count integer;
  v_asset public.artwork_assets;
  v_object_metadata jsonb;
  v_object_byte_size bigint;
  v_object_mime_type text;
  v_release_id uuid;
  v_updated_count integer;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.role, membership.id
  into v_actor_role, v_actor_membership_id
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

  if v_actor_membership_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if v_actor_role not in ('owner', 'administrator', 'designer') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if p_org_id is null
    or p_placement_id is null
    or p_expected_version_id is null
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_PRINT_READY_INVALID';
  end if;

  -- Lock graph:
  -- placement -> exact package -> exact current version
  --           -> approval decision -> existing release
  --           -> immutable assets -> exact Storage objects.
  --
  -- Opportunity assignment is irrelevant to the accepted print-ready role
  -- matrix, so no opportunity lock is needed. Request, version recording,
  -- intake consumption, review, and generic transition all start with the same
  -- placement lock; workflows that touch a package then use the same package
  -- second. Assets and Storage are read only after those shared locks.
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

  select package.*
  into v_package
  from public.artwork_packages as package
  where package.organization_id = p_org_id
    and package.placement_id = p_placement_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_PRINT_READY_STATE_CONFLICT';
  end if;

  select count(*)
  into v_package_count
  from public.artwork_packages as package
  where package.organization_id = p_org_id
    and package.placement_id = p_placement_id;

  if v_package_count <> 1 or v_package.current_version_id is null then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
  end if;

  select version.*
  into v_version
  from public.artwork_versions as version
  where version.organization_id = p_org_id
    and version.artwork_package_id = v_package.id
    and version.id = v_package.current_version_id
  for share;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
  end if;

  if p_expected_version_id is distinct from v_version.id then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_PRINT_READY_STATE_CONFLICT';
  end if;

  select review.*
  into v_approval_decision
  from public.artwork_review_decisions as review
  where review.artwork_version_id = v_version.id
  for share;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_REVIEW_STATE_CONFLICT';
  end if;

  select count(*)
  into v_approval_decision_count
  from public.artwork_review_decisions as review
  where review.artwork_version_id = v_version.id;

  if v_approval_decision_count <> 1
    or v_approval_decision.organization_id <> p_org_id
    or v_approval_decision.placement_id <> p_placement_id
    or v_approval_decision.artwork_package_id <> v_package.id
    or v_approval_decision.artwork_version_id <> v_version.id
    or v_approval_decision.decision <> 'approve'
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_REVIEW_STATE_CONFLICT';
  end if;

  select release.*
  into v_existing_release
  from public.artwork_print_ready_releases as release
  where release.organization_id = p_org_id
    and release.placement_id = p_placement_id
  for update;

  if found then
    select count(*)
    into v_existing_release_count
    from public.artwork_print_ready_releases as release
    where release.organization_id = p_org_id
      and release.placement_id = p_placement_id;

    if v_existing_release_count <> 1
      or v_existing_release.organization_id <> p_org_id
      or v_existing_release.placement_id <> p_placement_id
      or v_existing_release.artwork_package_id <> v_package.id
      or v_existing_release.artwork_version_id <> v_version.id
      or v_existing_release.approval_review_decision_id
        <> v_approval_decision.id
      or v_placement.artwork_status <> 'print_ready'
    then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_PRINT_READY_STATE_CONFLICT';
    end if;

    return query
    select
      v_existing_release.id,
      v_existing_release.artwork_version_id,
      'print_ready'::text,
      true;
    return;
  end if;

  if v_placement.artwork_status <> 'approved' then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_PRINT_READY_STATE_CONFLICT';
  end if;

  select
    count(*),
    count(*) filter (
      where asset.organization_id = p_org_id
        and asset.artwork_version_id = v_version.id
    ),
    count(*) filter (
      where asset.asset_role !~ '^[a-z][a-z0-9_]{0,79}$'
        or length(trim(asset.storage_bucket)) not between 1 and 63
        or asset.storage_bucket
          !~ '^[a-z0-9][a-z0-9_-]{0,62}$'
        or length(trim(asset.storage_object_path)) not between 1 and 1024
        or asset.storage_object_path ~ '^/'
        or asset.storage_object_path ~ '//'
        or asset.storage_object_path ~ '(^|/)\.\.(/|$)'
        or length(trim(asset.original_filename)) not between 1 and 255
        or asset.original_filename ~ '[\\/[:cntrl:]]'
        or asset.byte_size not between 1 and 104857600
        or asset.mime_type not in (
          'image/png',
          'image/jpeg',
          'image/webp',
          'image/svg+xml',
          'application/pdf'
        )
        or asset.sha256_checksum is not null
          and asset.sha256_checksum !~ '^[0-9a-f]{64}$'
        or asset.metadata is null
        or jsonb_typeof(asset.metadata) <> 'object'
        or asset.metadata - array[
          'width_px',
          'height_px',
          'page_count',
          'color_space'
        ] <> '{}'::jsonb
    )
  into
    v_total_asset_count,
    v_matching_asset_count,
    v_malformed_asset_count
  from public.artwork_assets as asset
  where asset.artwork_version_id = v_version.id;

  if v_total_asset_count < v_package.required_asset_count
    or v_matching_asset_count <> v_total_asset_count
    or v_malformed_asset_count <> 0
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_ASSET_STATE_CONFLICT';
  end if;

  for v_asset in
    select asset.*
    from public.artwork_assets as asset
    where asset.organization_id = p_org_id
      and asset.artwork_version_id = v_version.id
    order by asset.id
  loop
    select object.metadata
    into v_object_metadata
    from storage.objects as object
    where object.bucket_id = v_asset.storage_bucket
      and object.name = v_asset.storage_object_path
    for share;

    if not found then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_UPLOAD_NOT_FOUND';
    end if;

    if v_object_metadata is null
      or jsonb_typeof(v_object_metadata) <> 'object'
      or not (v_object_metadata ?& array['size', 'mimetype'])
      or jsonb_typeof(v_object_metadata->'size') not in (
        'number',
        'string'
      )
      or jsonb_typeof(v_object_metadata->'mimetype') <> 'string'
      or (v_object_metadata->>'size') !~ '^[0-9]+$'
      or length(v_object_metadata->>'size') > 19
    then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_UPLOAD_METADATA_MISMATCH';
    end if;

    begin
      v_object_byte_size := (v_object_metadata->>'size')::bigint;
    exception
      when numeric_value_out_of_range then
        raise exception using
          errcode = '55000',
          message = 'ARTWORK_UPLOAD_METADATA_MISMATCH';
    end;

    v_object_mime_type :=
      lower(trim(v_object_metadata->>'mimetype'));

    if v_object_byte_size <> v_asset.byte_size
      or v_object_mime_type <> v_asset.mime_type
    then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_UPLOAD_METADATA_MISMATCH';
    end if;
  end loop;

  insert into public.artwork_print_ready_releases(
    organization_id,
    placement_id,
    artwork_package_id,
    artwork_version_id,
    approval_review_decision_id,
    releasing_membership_id
  )
  values (
    p_org_id,
    p_placement_id,
    v_package.id,
    v_version.id,
    v_approval_decision.id,
    v_actor_membership_id
  )
  returning id into v_release_id;

  update public.placements as placement
  set artwork_status = 'print_ready'::public.artwork_status
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
    and placement.artwork_status = 'approved';

  get diagnostics v_updated_count = row_count;

  if v_updated_count <> 1 then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_PRINT_READY_STATE_CONFLICT';
  end if;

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
    'placement.artwork_status_changed',
    'placement',
    p_placement_id,
    jsonb_build_object(
      'campaign_id', v_placement.campaign_id,
      'old_artwork_status', v_placement.artwork_status,
      'new_artwork_status', 'print_ready'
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
    v_actor_user_id,
    'artwork.print_ready_release_recorded',
    'artwork_print_ready_release',
    v_release_id,
    jsonb_build_object(
      'placement_id', p_placement_id,
      'artwork_package_id', v_package.id,
      'artwork_version_id', v_version.id,
      'approval_review_decision_id', v_approval_decision.id,
      'releasing_membership_id', v_actor_membership_id
    )
  );

  return query
  select
    v_release_id,
    v_version.id,
    'print_ready'::text,
    false;
end
$$;

alter function public.release_current_artwork_version_for_print(
  uuid,
  uuid,
  uuid
) owner to postgres;

comment on function public.release_current_artwork_version_for_print(
  uuid,
  uuid,
  uuid
) is
  'Atomically releases the exact current approved immutable artwork version.';

revoke all on function public.release_current_artwork_version_for_print(
  uuid,
  uuid,
  uuid
) from public, anon, authenticated;

grant execute on function public.release_current_artwork_version_for_print(
  uuid,
  uuid,
  uuid
) to authenticated;

-- The generic function retains unrelated accepted transitions, but the
-- approved -> print_ready edge now requires the dedicated release workflow.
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

  if placement_row.artwork_status = 'not_requested'
    and new_status = 'requested'
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_REQUEST_REQUIRED';
  end if;

  if (
    placement_row.artwork_status = 'requested'
    and new_status = 'received'
  ) or (
    placement_row.artwork_status = 'revision_required'
    and new_status = 'received'
  ) then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_REQUIRED';
  end if;

  if not (
    (
      placement_row.artwork_status = 'received'
      and new_status in ('revision_required', 'approved')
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
      and placement_row.artwork_status = 'received'
      and new_status = 'revision_required'
    )
    or (
      actor_role = 'designer'
      and (
        (
          placement_row.artwork_status = 'received'
          and new_status = 'revision_required'
        )
        or (
          placement_row.artwork_status = 'approved'
          and new_status = 'print_ready'
        )
      )
    )
    or (
      actor_role = 'salesperson'
      and is_assigned
      and placement_row.artwork_status = 'received'
      and new_status = 'revision_required'
    )
  ) then
    raise exception using
      errcode = '42501',
      message = 'ARTWORK_TRANSITION_NOT_AUTHORIZED';
  end if;

  if placement_row.artwork_status = 'approved'
    and new_status = 'print_ready'
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_PRINT_READY_RELEASE_REQUIRED';
  end if;

  if placement_row.artwork_status = 'received'
    and new_status in ('revision_required', 'approved')
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_REVIEW_REQUIRED';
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

alter function public.transition_artwork_status(
  uuid,
  uuid,
  public.artwork_status
) owner to postgres;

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

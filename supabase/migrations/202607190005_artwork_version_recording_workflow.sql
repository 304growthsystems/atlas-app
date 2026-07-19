-- Record complete immutable artwork versions and make receipt transitions
-- available only through that authoritative workflow.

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

create function public.record_placement_artwork_version(
  p_org_id uuid,
  p_placement_id uuid,
  p_submission_source text,
  p_notes text,
  p_assets jsonb
)
returns table(
  artwork_package_id uuid,
  artwork_version_id uuid,
  version_number integer,
  current_version_id uuid,
  placement_id uuid,
  artwork_status public.artwork_status,
  asset_count integer
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_role public.organization_role;
  v_actor_membership_id uuid;
  v_opportunity_assigned_membership_id uuid;
  v_is_assigned boolean := false;
  v_placement public.placements;
  v_package public.artwork_packages;
  v_clean_notes text :=
    case when p_notes is null then null else trim(p_notes) end;
  v_asset_count integer;
  v_asset jsonb;
  v_metadata jsonb;
  v_validated_assets jsonb := '[]'::jsonb;
  v_asset_role text;
  v_storage_bucket text;
  v_storage_object_path text;
  v_original_filename text;
  v_mime_type text;
  v_byte_size bigint;
  v_sha256_checksum text;
  v_version_number integer;
  v_artwork_version_id uuid;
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

  if v_actor_role is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if p_submission_source is null
    or p_submission_source not in (
      'staff_entered',
      'advertiser_supplied',
      'designer_created'
    )
  then
    raise exception using
      errcode = '22023',
      message = 'INVALID_ARTWORK_SUBMISSION_SOURCE';
  end if;

  if p_notes is not null
    and length(v_clean_notes) not between 1 and 2000
  then
    raise exception using
      errcode = '22023',
      message = 'INVALID_ARTWORK_NOTES';
  end if;

  if p_assets is null or jsonb_typeof(p_assets) <> 'array' then
    raise exception using
      errcode = '22023',
      message = 'INVALID_ARTWORK_ASSETS';
  end if;

  v_asset_count := jsonb_array_length(p_assets);

  if v_asset_count not between 1 and 50 then
    raise exception using
      errcode = '22023',
      message = 'INVALID_ARTWORK_ASSETS';
  end if;

  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_PLACEMENT';
  end if;

  if v_placement.status = 'canceled' then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_ALREADY_CANCELED';
  end if;

  if v_placement.artwork_status not in ('requested', 'revision_required') then
    raise exception using
      errcode = '55000',
      message = 'INVALID_ARTWORK_VERSION_STATUS';
  end if;

  select opportunity.assigned_membership_id
  into v_opportunity_assigned_membership_id
  from public.opportunities as opportunity
  where opportunity.organization_id = v_placement.organization_id
    and opportunity.id = v_placement.opportunity_id;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_PLACEMENT';
  end if;

  v_is_assigned :=
    v_actor_membership_id = v_placement.assigned_membership_id
    or v_actor_membership_id = v_opportunity_assigned_membership_id;

  if not (
    v_actor_role in (
      'owner',
      'administrator',
      'sales_manager',
      'designer'
    )
    or (
      v_actor_role = 'salesperson'
      and v_is_assigned
    )
  ) then
    raise exception using
      errcode = '42501',
      message = 'ARTWORK_TRANSITION_NOT_AUTHORIZED';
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
      message = 'ARTWORK_PACKAGE_REQUIRED';
  end if;

  if v_asset_count < v_package.required_asset_count then
    raise exception using
      errcode = '22023',
      message = 'INSUFFICIENT_ARTWORK_ASSETS';
  end if;

  for v_asset in
    select submitted_asset.value
    from jsonb_array_elements(p_assets)
      with ordinality as submitted_asset(value, ordinal)
    order by submitted_asset.ordinal
  loop
    if jsonb_typeof(v_asset) <> 'object' then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    if v_asset - array[
      'asset_role',
      'storage_bucket',
      'storage_object_path',
      'original_filename',
      'mime_type',
      'byte_size',
      'sha256_checksum',
      'metadata'
    ] <> '{}'::jsonb then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    if not (
      v_asset ?& array[
        'asset_role',
        'storage_bucket',
        'storage_object_path',
        'original_filename',
        'mime_type',
        'byte_size'
      ]
    ) then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    if jsonb_typeof(v_asset->'asset_role') <> 'string'
      or jsonb_typeof(v_asset->'storage_bucket') <> 'string'
      or jsonb_typeof(v_asset->'storage_object_path') <> 'string'
      or jsonb_typeof(v_asset->'original_filename') <> 'string'
      or jsonb_typeof(v_asset->'mime_type') <> 'string'
      or jsonb_typeof(v_asset->'byte_size') <> 'number'
    then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    v_asset_role := v_asset->>'asset_role';
    v_storage_bucket := v_asset->>'storage_bucket';
    v_storage_object_path := v_asset->>'storage_object_path';
    v_original_filename := v_asset->>'original_filename';
    v_mime_type := v_asset->>'mime_type';

    if v_asset_role !~ '^[a-z][a-z0-9_]{0,79}$' then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    if length(v_storage_bucket) not between 1 and 63
      or v_storage_bucket !~ '^[a-z0-9][a-z0-9_-]{0,62}$'
    then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    if length(trim(v_storage_object_path)) not between 1 and 1024
      or v_storage_object_path ~ '^/'
      or v_storage_object_path ~ '//'
      or v_storage_object_path ~ '(^|/)\.\.(/|$)'
    then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    if length(trim(v_original_filename)) not between 1 and 255
      or position('/' in v_original_filename) <> 0
      or position(E'\\' in v_original_filename) <> 0
    then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    if v_mime_type not in (
      'image/png',
      'image/jpeg',
      'image/webp',
      'image/svg+xml',
      'application/pdf'
    ) then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    if (v_asset->>'byte_size') !~ '^[0-9]+$'
      or (v_asset->>'byte_size')::numeric not between 1 and 104857600
    then
      raise exception using
        errcode = '22023',
        message = 'INVALID_ARTWORK_ASSET';
    end if;

    v_byte_size := (v_asset->>'byte_size')::bigint;

    if v_asset ? 'sha256_checksum'
      and jsonb_typeof(v_asset->'sha256_checksum') <> 'null'
    then
      if jsonb_typeof(v_asset->'sha256_checksum') <> 'string'
        or (v_asset->>'sha256_checksum') !~ '^[0-9a-f]{64}$'
      then
        raise exception using
          errcode = '22023',
          message = 'INVALID_ARTWORK_ASSET';
      end if;

      v_sha256_checksum := v_asset->>'sha256_checksum';
    else
      v_sha256_checksum := null;
    end if;

    if not (v_asset ? 'metadata')
      or jsonb_typeof(v_asset->'metadata') = 'null'
    then
      v_metadata := '{}'::jsonb;
    else
      if jsonb_typeof(v_asset->'metadata') <> 'object'
        or (v_asset->'metadata') - array[
          'width_px',
          'height_px',
          'page_count',
          'color_space'
        ] <> '{}'::jsonb
      then
        raise exception using
          errcode = '22023',
          message = 'INVALID_ARTWORK_ASSET';
      end if;

      v_metadata := v_asset->'metadata';
    end if;

    v_validated_assets := v_validated_assets || jsonb_build_array(
      jsonb_build_object(
        'asset_role', v_asset_role,
        'storage_bucket', v_storage_bucket,
        'storage_object_path', v_storage_object_path,
        'original_filename', v_original_filename,
        'mime_type', v_mime_type,
        'byte_size', v_byte_size,
        'sha256_checksum', v_sha256_checksum,
        'metadata', v_metadata
      )
    );
  end loop;

  if exists (
    select 1
    from jsonb_array_elements(v_validated_assets) as validated_asset(value)
    group by
      validated_asset.value->>'storage_bucket',
      validated_asset.value->>'storage_object_path'
    having count(*) > 1
  ) then
    raise exception using
      errcode = '22023',
      message = 'DUPLICATE_ARTWORK_ASSET';
  end if;

  select coalesce(max(version.version_number), 0) + 1
  into v_version_number
  from public.artwork_versions as version
  where version.organization_id = p_org_id
    and version.artwork_package_id = v_package.id;

  insert into public.artwork_versions(
    organization_id,
    artwork_package_id,
    version_number,
    submission_source,
    submitted_by_membership_id,
    notes
  )
  values (
    p_org_id,
    v_package.id,
    v_version_number,
    p_submission_source,
    v_actor_membership_id,
    v_clean_notes
  )
  returning id into v_artwork_version_id;

  insert into public.artwork_assets(
    organization_id,
    artwork_version_id,
    asset_role,
    storage_bucket,
    storage_object_path,
    original_filename,
    mime_type,
    byte_size,
    sha256_checksum,
    metadata
  )
  select
    p_org_id,
    v_artwork_version_id,
    validated_asset.value->>'asset_role',
    validated_asset.value->>'storage_bucket',
    validated_asset.value->>'storage_object_path',
    validated_asset.value->>'original_filename',
    validated_asset.value->>'mime_type',
    (validated_asset.value->>'byte_size')::bigint,
    validated_asset.value->>'sha256_checksum',
    validated_asset.value->'metadata'
  from jsonb_array_elements(v_validated_assets)
    with ordinality as validated_asset(value, ordinal)
  order by validated_asset.ordinal;

  update public.artwork_packages as package
  set current_version_id = v_artwork_version_id
  where package.organization_id = p_org_id
    and package.id = v_package.id;

  update public.placements as placement
  set artwork_status = 'received'::public.artwork_status
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id;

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
      'new_artwork_status', 'received'::public.artwork_status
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
    'artwork.version_recorded',
    'artwork_version',
    v_artwork_version_id,
    jsonb_build_object(
      'artwork_package_id', v_package.id,
      'placement_id', p_placement_id,
      'version_number', v_version_number,
      'asset_count', v_asset_count,
      'submission_source', p_submission_source,
      'became_current', true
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
    'artwork.receipt_completed',
    'placement',
    p_placement_id,
    jsonb_build_object(
      'artwork_package_id', v_package.id,
      'artwork_version_id', v_artwork_version_id,
      'version_number', v_version_number,
      'old_artwork_status', v_placement.artwork_status,
      'new_artwork_status', 'received'::public.artwork_status
    )
  );

  return query
  select
    v_package.id,
    v_artwork_version_id,
    v_version_number,
    v_artwork_version_id,
    p_placement_id,
    'received'::public.artwork_status,
    v_asset_count;
end
$$;

revoke all on function public.record_placement_artwork_version(
  uuid,
  uuid,
  text,
  text,
  jsonb
) from public, anon, authenticated;

grant execute on function public.record_placement_artwork_version(
  uuid,
  uuid,
  text,
  text,
  jsonb
) to authenticated;

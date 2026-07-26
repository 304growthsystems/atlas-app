-- Remove the browser-operable C1A draft signature if this uncommitted
-- migration is reapplied to a development database.
drop function if exists public.resolve_artwork_asset_access(
  uuid,
  uuid,
  uuid,
  text
);

-- Resolve one immutable artwork asset for short-lived, server-created access.
-- The browser never receives authoritative Storage locators and no Storage
-- read/listing policy is added.

create function public.resolve_artwork_asset_access(
  p_actor_user_id uuid,
  p_org_id uuid,
  p_placement_id uuid,
  p_artwork_asset_id uuid,
  p_access_mode text
)
returns table(
  artwork_asset_id uuid,
  storage_bucket text,
  storage_object_path text,
  original_filename text,
  mime_type text,
  byte_size bigint,
  effective_access_mode text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_role public.organization_role;
  v_actor_membership_id uuid;
  v_placement public.placements;
  v_opportunity_assigned_membership_id uuid;
  v_package public.artwork_packages;
  v_package_count integer;
  v_asset public.artwork_assets;
  v_object_metadata jsonb;
  v_object_byte_size bigint;
  v_object_mime_type text;
  v_effective_access_mode text;
begin
  if p_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_access_mode is null
    or p_access_mode not in ('download', 'inline')
    or p_placement_id is null
    or p_artwork_asset_id is null
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_ASSET_ACCESS_INVALID';
  end if;

  if not exists (
    select 1
    from auth.users as actor
    where actor.id = p_actor_user_id
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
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
    and membership.user_id = p_actor_user_id
    and membership.status = 'active';

  if v_actor_membership_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'PLACEMENT_NOT_FOUND';
  end if;

  select opportunity.assigned_membership_id
  into v_opportunity_assigned_membership_id
  from public.opportunities as opportunity
  where opportunity.organization_id = v_placement.organization_id
    and opportunity.id = v_placement.opportunity_id;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_ASSET_STATE_CONFLICT';
  end if;

  if not (
    v_actor_role in (
      'owner',
      'administrator',
      'sales_manager',
      'designer'
    )
    or (
      v_actor_role = 'salesperson'
      and (
        v_actor_membership_id = v_placement.assigned_membership_id
        or v_actor_membership_id = v_opportunity_assigned_membership_id
      )
    )
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  -- Phase B deliberately exposes canceled placements as read-only history, so
  -- this resolver does not reject canceled placements.
  select package.*
  into v_package
  from public.artwork_packages as package
  where package.organization_id = p_org_id
    and package.placement_id = p_placement_id;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_ASSET_STATE_CONFLICT';
  end if;

  select count(*)
  into v_package_count
  from public.artwork_packages as package
  where package.organization_id = p_org_id
    and package.placement_id = p_placement_id;

  if v_package_count <> 1 then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_ASSET_STATE_CONFLICT';
  end if;

  -- The current-version pointer is intentionally not consulted. Every
  -- immutable version in the one exact package remains historical artwork.
  select asset.*
  into v_asset
  from public.artwork_assets as asset
  join public.artwork_versions as version
    on version.organization_id = asset.organization_id
    and version.id = asset.artwork_version_id
    and version.artwork_package_id = v_package.id
  where asset.id = p_artwork_asset_id
    and asset.organization_id = p_org_id;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_ASSET_NOT_FOUND';
  end if;

  if length(trim(v_asset.storage_bucket)) not between 1 and 63
    or v_asset.storage_bucket
      !~ '^[a-z0-9][a-z0-9_-]{0,62}$'
    or length(trim(v_asset.storage_object_path)) not between 1 and 1024
    or v_asset.storage_object_path ~ '^/'
    or v_asset.storage_object_path ~ '//'
    or v_asset.storage_object_path ~ '(^|/)\.\.(/|$)'
    or length(trim(v_asset.original_filename)) not between 1 and 255
    or v_asset.original_filename ~ '[\\/[:cntrl:]]'
    or v_asset.byte_size not between 1 and 104857600
    or v_asset.mime_type not in (
      'image/png',
      'image/jpeg',
      'image/webp',
      'image/svg+xml',
      'application/pdf'
    )
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_ASSET_STATE_CONFLICT';
  end if;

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
    or jsonb_typeof(v_object_metadata->'size') not in ('number', 'string')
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

  v_object_mime_type := lower(trim(v_object_metadata->>'mimetype'));

  if v_object_byte_size <> v_asset.byte_size
    or v_object_mime_type <> v_asset.mime_type
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_UPLOAD_METADATA_MISMATCH';
  end if;

  v_effective_access_mode :=
    case
      when p_access_mode = 'inline'
        and v_asset.mime_type in (
          'image/png',
          'image/jpeg',
          'image/webp',
          'application/pdf'
        )
      then 'inline'
      else 'download'
    end;

  return query
  select
    v_asset.id,
    v_asset.storage_bucket,
    v_asset.storage_object_path,
    v_asset.original_filename,
    v_asset.mime_type,
    v_asset.byte_size,
    v_effective_access_mode;
end
$$;

comment on function public.resolve_artwork_asset_access(
  uuid,
  uuid,
  uuid,
  uuid,
  text
) is
  'Server-only locator resolution for short-lived immutable artwork access.';

revoke all on function public.resolve_artwork_asset_access(
  uuid,
  uuid,
  uuid,
  uuid,
  text
) from public, anon, authenticated;

grant execute on function public.resolve_artwork_asset_access(
  uuid,
  uuid,
  uuid,
  uuid,
  text
) to service_role;

-- Phase E3 exposes one export-safe authenticated read and one exact,
-- service-only asset resolver. Package evidence remains immutable and private.

create function public.get_campaign_production_package(
  p_org_id uuid,
  p_campaign_id uuid
)
returns table(
  campaign_id uuid,
  campaign_status public.campaign_status,
  package_present boolean,
  created_at timestamptz,
  manifest_version text,
  manifest_json jsonb,
  manifest_sha256_checksum text,
  package_fingerprint_sha256_checksum text,
  asset_count integer,
  total_asset_bytes bigint
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_membership_count integer;
  v_actor_role public.organization_role;
  v_campaign public.campaigns;
  v_package_count integer;
  v_package public.campaign_production_packages;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null or p_campaign_id is null then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;

  select pg_catalog.count(*),
    pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_actor_role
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

  if v_membership_count <> 1 then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;
  if v_actor_role not in ('owner', 'administrator', 'designer') then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED';
  end if;

  select campaign.* into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'CAMPAIGN_NOT_FOUND';
  end if;
  if v_campaign.status not in (
    'ready_for_print', 'sent_to_printer', 'mailed_or_published', 'completed'
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE';
  end if;

  select pg_catalog.count(*) into v_package_count
  from public.campaign_production_packages as package
  join public.campaign_production_releases as release
    on release.organization_id = package.organization_id
    and release.campaign_id = package.campaign_id
    and release.id = package.campaign_production_release_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print'
  where package.organization_id = p_org_id
    and package.campaign_id = p_campaign_id;

  if v_package_count > 1 then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;
  if v_package_count = 0 then
    return query select v_campaign.id, v_campaign.status, false,
      null::timestamptz, null::text, null::jsonb, null::text, null::text,
      null::integer, null::bigint;
    return;
  end if;

  select package.* into strict v_package
  from public.campaign_production_packages as package
  join public.campaign_production_releases as release
    on release.organization_id = package.organization_id
    and release.campaign_id = package.campaign_id
    and release.id = package.campaign_production_release_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print'
  where package.organization_id = p_org_id
    and package.campaign_id = p_campaign_id;

  return query select v_campaign.id, v_campaign.status, true,
    v_package.created_at, v_package.manifest_version, v_package.manifest_json,
    v_package.manifest_sha256_checksum,
    v_package.package_fingerprint_sha256_checksum,
    v_package.asset_count, v_package.total_asset_bytes;
end
$$;

alter function public.get_campaign_production_package(uuid, uuid)
  owner to postgres;
revoke all on function public.get_campaign_production_package(uuid, uuid)
  from public, anon, service_role;
grant execute on function public.get_campaign_production_package(uuid, uuid)
  to authenticated;

create function public.resolve_campaign_production_package_asset_access(
  p_org_id uuid,
  p_campaign_id uuid,
  p_slot_sequence integer,
  p_asset_sequence integer,
  p_actor_user_id uuid
)
returns table(
  package_path text,
  media_type text,
  byte_size bigint,
  sha256_checksum text,
  storage_bucket text,
  storage_path text,
  storage_object_id uuid,
  storage_object_version text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_membership_count integer;
  v_actor_role public.organization_role;
  v_campaign public.campaigns;
  v_release_count integer;
  v_release public.campaign_production_releases;
  v_package_count integer;
  v_package public.campaign_production_packages;
  v_child_count integer;
  v_child public.campaign_production_package_assets;
  v_source_asset public.artwork_assets;
  v_manifest_asset jsonb;
  v_storage_count integer;
  v_storage_object record;
begin
  if p_org_id is null or p_campaign_id is null or p_actor_user_id is null
    or p_slot_sequence is null or p_slot_sequence not between 1 and 500
    or p_asset_sequence is null or p_asset_sequence not between 1 and 50
  then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;

  select pg_catalog.count(*),
    pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_actor_role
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
  if v_membership_count <> 1 then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;
  if v_actor_role not in ('owner', 'administrator', 'designer') then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED';
  end if;

  select campaign.* into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'CAMPAIGN_NOT_FOUND';
  end if;
  if v_campaign.status not in (
    'ready_for_print', 'sent_to_printer', 'mailed_or_published', 'completed'
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE';
  end if;

  select pg_catalog.count(*) into v_release_count
  from public.campaign_production_releases as release
  where release.organization_id = p_org_id
    and release.campaign_id = p_campaign_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print';
  if v_release_count <> 1 then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED';
  end if;
  select release.* into strict v_release
  from public.campaign_production_releases as release
  where release.organization_id = p_org_id
    and release.campaign_id = p_campaign_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print';

  select pg_catalog.count(*) into v_package_count
  from public.campaign_production_packages as package
  where package.organization_id = p_org_id
    and package.campaign_id = p_campaign_id
    and package.campaign_production_release_id = v_release.id;
  if v_package_count = 0 then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED';
  elsif v_package_count <> 1 then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;
  select package.* into strict v_package
  from public.campaign_production_packages as package
  where package.organization_id = p_org_id
    and package.campaign_id = p_campaign_id
    and package.campaign_production_release_id = v_release.id;

  select pg_catalog.count(*) into v_child_count
  from public.campaign_production_package_assets as child
  where child.organization_id = p_org_id
    and child.campaign_production_package_id = v_package.id
    and child.slot_sequence = p_slot_sequence
    and child.asset_sequence = p_asset_sequence;
  if v_child_count = 0 then
    raise exception using errcode = 'P0002',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_ASSET_NOT_FOUND';
  elsif v_child_count <> 1 then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;
  select child.* into strict v_child
  from public.campaign_production_package_assets as child
  where child.organization_id = p_org_id
    and child.campaign_production_package_id = v_package.id
    and child.slot_sequence = p_slot_sequence
    and child.asset_sequence = p_asset_sequence;

  select asset.* into v_source_asset
  from public.artwork_assets as asset
  where asset.organization_id = p_org_id
    and asset.id = v_child.source_artwork_asset_id
    and exists (
      select 1
      from public.artwork_versions as version
      join public.artwork_packages as artwork_package
        on artwork_package.organization_id = version.organization_id
        and artwork_package.id = version.artwork_package_id
      join public.placements as placement
        on placement.organization_id = artwork_package.organization_id
        and placement.id = artwork_package.placement_id
      join public.artwork_print_ready_releases as artwork_release
        on artwork_release.organization_id = placement.organization_id
        and artwork_release.placement_id = placement.id
        and artwork_release.artwork_package_id = artwork_package.id
        and artwork_release.artwork_version_id = version.id
      where version.organization_id = p_org_id
        and version.id = asset.artwork_version_id
        and placement.campaign_id = p_campaign_id
    );
  if not found then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;

  v_manifest_asset := v_package.manifest_json->'slots'
    ->(p_slot_sequence - 1)->'artwork'->(p_asset_sequence - 1);
  if v_manifest_asset is null
    or pg_catalog.jsonb_typeof(v_manifest_asset) <> 'object'
    or v_manifest_asset->>'sequence' is distinct from p_asset_sequence::text
    or v_manifest_asset->>'path' is distinct from v_child.package_path
    or v_manifest_asset->>'sha256' is distinct from v_child.sha256_checksum
    or v_manifest_asset->>'media_type' is distinct from v_source_asset.mime_type
    or v_manifest_asset->>'bytes' is distinct from v_source_asset.byte_size::text
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;

  select pg_catalog.count(*) into v_storage_count
  from storage.objects as object
  where object.bucket_id = v_source_asset.storage_bucket
    and object.name = v_source_asset.storage_object_path;
  if v_storage_count <> 1 then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH';
  end if;
  select object.id, object.version::text as version, object.metadata
  into strict v_storage_object
  from storage.objects as object
  where object.bucket_id = v_source_asset.storage_bucket
    and object.name = v_source_asset.storage_object_path;

  if v_source_asset.mime_type not in (
      'image/png', 'image/jpeg', 'image/webp', 'image/svg+xml', 'application/pdf'
    )
    or v_source_asset.byte_size not between 1 and 104857600
    or v_storage_object.id is distinct from v_child.storage_object_id
    or v_storage_object.version is null
    or v_storage_object.version is distinct from v_child.storage_object_version
    or v_storage_object.metadata is null
    or pg_catalog.jsonb_typeof(v_storage_object.metadata) <> 'object'
    or not (v_storage_object.metadata ?& array['size', 'mimetype'])
    or (v_storage_object.metadata->>'size') !~ '^[0-9]+$'
    or pg_catalog.char_length(v_storage_object.metadata->>'size') > 19
    or (case
      when (v_storage_object.metadata->>'size') ~ '^[0-9]+$'
        and pg_catalog.char_length(v_storage_object.metadata->>'size') <= 19
      then (v_storage_object.metadata->>'size')::numeric
        <> v_source_asset.byte_size::numeric
      else true
    end)
    or pg_catalog.lower(pg_catalog.btrim(
      v_storage_object.metadata->>'mimetype'
    )) <> v_source_asset.mime_type
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH';
  end if;

  return query select v_child.package_path, v_source_asset.mime_type,
    v_source_asset.byte_size, v_child.sha256_checksum,
    v_source_asset.storage_bucket, v_source_asset.storage_object_path,
    v_child.storage_object_id, v_child.storage_object_version;
end
$$;

alter function public.resolve_campaign_production_package_asset_access(
  uuid, uuid, integer, integer, uuid
) owner to postgres;
revoke all on function public.resolve_campaign_production_package_asset_access(
  uuid, uuid, integer, integer, uuid
) from public, anon, authenticated;
grant execute on function public.resolve_campaign_production_package_asset_access(
  uuid, uuid, integer, integer, uuid
) to service_role;

comment on function public.get_campaign_production_package(uuid, uuid) is
  'Authenticated export-safe package read; exposes no package identity, release identity, actor evidence, or Storage locator.';
comment on function public.resolve_campaign_production_package_asset_access(
  uuid, uuid, integer, integer, uuid
) is 'Service-only exact package-child resolver. Revalidates trusted actor, current status, released artwork linkage, and current Storage evidence immediately before download.';

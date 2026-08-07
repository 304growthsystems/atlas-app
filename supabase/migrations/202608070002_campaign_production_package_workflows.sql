-- Trusted Phase E production-package preparation and finalization boundary.
-- Only the two narrow orchestration RPCs are executable by service_role.

create function public.canonicalize_campaign_production_json(p_value jsonb)
returns text
language plpgsql
immutable
strict
security invoker
set search_path = ''
as $$
declare
  v_type text := pg_catalog.jsonb_typeof(p_value);
  v_result text;
begin
  if v_type = 'object' then
    select '{' || coalesce(pg_catalog.string_agg(
      pg_catalog.to_json(item.key)::text || ':' ||
        public.canonicalize_campaign_production_json(item.value),
      ',' order by item.key collate "C"
    ), '') || '}'
    into v_result
    from pg_catalog.jsonb_each(p_value) as item;
    return v_result;
  elsif v_type = 'array' then
    select '[' || coalesce(pg_catalog.string_agg(
      public.canonicalize_campaign_production_json(item.value),
      ',' order by item.ordinality
    ), '') || ']'
    into v_result
    from pg_catalog.jsonb_array_elements(p_value)
      with ordinality as item(value, ordinality);
    return v_result;
  end if;

  return p_value::text;
end
$$;

alter function public.canonicalize_campaign_production_json(jsonb)
  owner to postgres;
revoke all on function public.canonicalize_campaign_production_json(jsonb)
  from public, anon, authenticated, service_role;

create function public.campaign_production_safe_component(
  p_value text,
  p_fallback text
)
returns text
language plpgsql
immutable
strict
security invoker
set search_path = ''
as $$
declare
  v_component text;
begin
  v_component := pg_catalog.lower(pg_catalog.normalize(p_value, 'NFKC'));
  v_component := pg_catalog.regexp_replace(v_component, '[^a-z0-9]+', '-', 'g');
  v_component := pg_catalog.regexp_replace(v_component, '^-+|-+$', '', 'g');
  v_component := pg_catalog.left(v_component, 60);
  v_component := pg_catalog.regexp_replace(v_component, '-+$', '');

  if v_component = '' then
    v_component := p_fallback;
  end if;

  if v_component in (
    'con', 'prn', 'aux', 'nul',
    'com1', 'com2', 'com3', 'com4', 'com5',
    'com6', 'com7', 'com8', 'com9',
    'lpt1', 'lpt2', 'lpt3', 'lpt4', 'lpt5',
    'lpt6', 'lpt7', 'lpt8', 'lpt9'
  ) then
    v_component := 'safe-' || v_component;
  end if;

  return v_component;
end
$$;

alter function public.campaign_production_safe_component(text, text)
  owner to postgres;
revoke all on function public.campaign_production_safe_component(text, text)
  from public, anon, authenticated, service_role;

create function public.campaign_production_package_path(
  p_slot_sequence integer,
  p_slot_identifier text,
  p_asset_sequence integer,
  p_asset_role text,
  p_mime_type text
)
returns text
language plpgsql
immutable
strict
security invoker
set search_path = ''
as $$
declare
  v_extension text;
begin
  v_extension := case p_mime_type
    when 'image/png' then 'png'
    when 'image/jpeg' then 'jpg'
    when 'image/webp' then 'webp'
    when 'image/svg+xml' then 'svg'
    when 'application/pdf' then 'pdf'
    else null
  end;

  if p_slot_sequence not between 1 and 500
    or p_asset_sequence not between 1 and 50
    or v_extension is null
  then
    raise exception using
      errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;

  return 'artwork/slot-' || pg_catalog.lpad(p_slot_sequence::text, 3, '0')
    || '-' || public.campaign_production_safe_component(
      p_slot_identifier, 'slot-' || pg_catalog.lpad(p_slot_sequence::text, 3, '0')
    ) || '/' || pg_catalog.lpad(p_asset_sequence::text, 2, '0')
    || '-' || public.campaign_production_safe_component(
      p_asset_role, 'asset-' || pg_catalog.lpad(p_asset_sequence::text, 2, '0')
    ) || '.' || v_extension;
end
$$;

alter function public.campaign_production_package_path(
  integer, text, integer, text, text
) owner to postgres;
revoke all on function public.campaign_production_package_path(
  integer, text, integer, text, text
) from public, anon, authenticated, service_role;

create function public.build_campaign_production_package_source(
  p_trusted_organization_id uuid,
  p_campaign_id uuid,
  p_require_ready_for_print boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_campaign public.campaigns;
  v_release public.campaign_production_releases;
  v_release_count integer;
  v_slot record;
  v_slot_count integer;
  v_slot_sequence integer := 0;
  v_placement public.placements;
  v_placement_count integer;
  v_opportunity public.opportunities;
  v_advertiser public.advertisers;
  v_package public.artwork_packages;
  v_package_count integer;
  v_version public.artwork_versions;
  v_version_count integer;
  v_review public.artwork_review_decisions;
  v_review_count integer;
  v_print_release public.artwork_print_ready_releases;
  v_print_release_count integer;
  v_asset record;
  v_asset_count integer;
  v_asset_sequence integer;
  v_total_asset_count integer := 0;
  v_slots jsonb := '[]'::jsonb;
  v_assets jsonb;
begin
  if p_trusted_organization_id is null or p_campaign_id is null then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;

  select campaign.* into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_trusted_organization_id
    and campaign.id = p_campaign_id;

  if not found then
    raise exception using errcode = '22023', message = 'CAMPAIGN_NOT_FOUND';
  end if;

  select pg_catalog.count(*) into v_release_count
  from public.campaign_production_releases as release
  where release.organization_id = p_trusted_organization_id
    and release.campaign_id = p_campaign_id;

  if v_release_count = 1 then
    select release.* into v_release
    from public.campaign_production_releases as release
    where release.organization_id = p_trusted_organization_id
      and release.campaign_id = p_campaign_id;
  end if;

  if v_release_count <> 1
    or v_release.id is null
    or v_release.source_status <> 'proofing'
    or v_release.target_status <> 'ready_for_print'
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_RELEASE_REQUIRED';
  end if;

  if p_require_ready_for_print and v_campaign.status <> 'ready_for_print' then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_SOURCE_STATUS_INVALID';
  end if;

  select pg_catalog.count(*) into v_slot_count
  from public.campaign_slots as slot
  where slot.campaign_id = p_campaign_id;

  if v_slot_count < 1 or v_slot_count > 500
    or v_slot_count <> v_campaign.configured_slot_count
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
  end if;

  for v_slot in
    select slot.*
    from public.campaign_slots as slot
    where slot.campaign_id = p_campaign_id
    order by slot.identifier collate "C", slot.id
  loop
    v_slot_sequence := v_slot_sequence + 1;

    if v_slot.organization_id is distinct from p_trusted_organization_id
      or v_slot.status <> 'sold'
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    select pg_catalog.count(*) into v_placement_count
    from public.placements as placement
    where placement.status in ('held', 'reserved', 'confirmed')
      and (
        placement.campaign_slot_id = v_slot.id
        or placement.campaign_id = p_campaign_id
          and placement.campaign_slot_id = v_slot.id
      );

    if v_placement_count = 1 then
      select placement.* into v_placement
      from public.placements as placement
      where placement.status in ('held', 'reserved', 'confirmed')
        and placement.campaign_slot_id = v_slot.id;
    end if;

    if v_placement_count <> 1
      or v_placement.status <> 'confirmed'
      or v_placement.organization_id is distinct from p_trusted_organization_id
      or v_placement.campaign_id is distinct from p_campaign_id
      or v_placement.campaign_slot_id is distinct from v_slot.id
      or v_placement.artwork_status <> 'print_ready'
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    select opportunity.* into v_opportunity
    from public.opportunities as opportunity
    where opportunity.id = v_placement.opportunity_id;
    if not found
      or v_opportunity.organization_id is distinct from p_trusted_organization_id
      or v_opportunity.campaign_id is distinct from p_campaign_id
      or v_opportunity.advertiser_id is distinct from v_placement.advertiser_id
      or v_opportunity.assigned_membership_id
        is distinct from v_placement.assigned_membership_id
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    select advertiser.* into v_advertiser
    from public.advertisers as advertiser
    where advertiser.id = v_placement.advertiser_id;
    if not found
      or v_advertiser.organization_id is distinct from p_trusted_organization_id
      or v_advertiser.name is null
      or v_advertiser.name <> pg_catalog.btrim(v_advertiser.name)
      or pg_catalog.char_length(v_advertiser.name) not between 1 and 160
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    select pg_catalog.count(*) into v_package_count
    from public.artwork_packages as package
    where package.placement_id = v_placement.id;
    if v_package_count = 1 then
      select package.* into v_package
      from public.artwork_packages as package
      where package.placement_id = v_placement.id;
    end if;
    if v_package_count <> 1
      or v_package.organization_id is distinct from p_trusted_organization_id
      or v_package.current_version_id is null
      or v_package.required_asset_count not between 1 and 50
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    select pg_catalog.count(*), pg_catalog.max(version.version_number)
      into v_version_count, v_asset_sequence
    from public.artwork_versions as version
    where version.artwork_package_id = v_package.id;
    select version.* into v_version
    from public.artwork_versions as version
    where version.id = v_package.current_version_id;
    if not found
      or v_version.organization_id is distinct from p_trusted_organization_id
      or v_version.artwork_package_id is distinct from v_package.id
      or v_version.version_number is distinct from v_asset_sequence
      or v_version_count <> v_asset_sequence
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    select pg_catalog.count(*) into v_review_count
    from public.artwork_review_decisions as review
    where review.artwork_version_id = v_version.id;
    if v_review_count = 1 then
      select review.* into v_review
      from public.artwork_review_decisions as review
      where review.artwork_version_id = v_version.id;
    end if;
    if v_review_count <> 1 or v_review.decision <> 'approve'
      or v_review.organization_id is distinct from p_trusted_organization_id
      or v_review.placement_id is distinct from v_placement.id
      or v_review.artwork_package_id is distinct from v_package.id
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    select pg_catalog.count(*) into v_print_release_count
    from public.artwork_print_ready_releases as print_release
    where print_release.placement_id = v_placement.id
      or print_release.artwork_package_id = v_package.id;
    if v_print_release_count = 1 then
      select print_release.* into v_print_release
      from public.artwork_print_ready_releases as print_release
      where print_release.placement_id = v_placement.id
        or print_release.artwork_package_id = v_package.id;
    end if;
    if v_print_release_count <> 1
      or v_print_release.organization_id is distinct from p_trusted_organization_id
      or v_print_release.placement_id is distinct from v_placement.id
      or v_print_release.artwork_package_id is distinct from v_package.id
      or v_print_release.artwork_version_id is distinct from v_version.id
      or v_print_release.approval_review_decision_id is distinct from v_review.id
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    select pg_catalog.count(*) into v_asset_count
    from public.artwork_assets as asset
    where asset.artwork_version_id = v_version.id;
    if v_asset_count < v_package.required_asset_count
      or v_asset_count < 1 or v_asset_count > 50
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
    end if;

    v_assets := '[]'::jsonb;
    v_asset_sequence := 0;
    for v_asset in
      select asset.*, object.id as current_storage_object_id,
        object.version::text as current_storage_object_version,
        object.metadata as current_storage_metadata
      from public.artwork_assets as asset
      left join storage.objects as object
        on object.bucket_id = asset.storage_bucket
        and object.name = asset.storage_object_path
      where asset.artwork_version_id = v_version.id
      order by asset.asset_role collate "C", asset.id
    loop
      v_asset_sequence := v_asset_sequence + 1;
      v_total_asset_count := v_total_asset_count + 1;
      if v_total_asset_count > 25000 then
        raise exception using errcode = '54000',
          message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
      end if;

      if v_asset.organization_id is distinct from p_trusted_organization_id
        or v_asset.asset_role !~ '^[a-z][a-z0-9_]{0,79}$'
        or v_asset.mime_type not in (
          'image/png', 'image/jpeg', 'image/webp',
          'image/svg+xml', 'application/pdf'
        )
        or v_asset.byte_size not between 1 and 104857600
      then
        raise exception using errcode = '55000',
          message = 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH';
      end if;

      if v_asset.current_storage_object_id is null
        or v_asset.current_storage_object_version is null
        or v_asset.current_storage_object_version = ''
        or v_asset.current_storage_object_version
          <> pg_catalog.btrim(v_asset.current_storage_object_version)
        or pg_catalog.char_length(v_asset.current_storage_object_version) > 255
        or v_asset.current_storage_metadata is null
        or pg_catalog.jsonb_typeof(v_asset.current_storage_metadata) <> 'object'
        or not (v_asset.current_storage_metadata ?& array['size', 'mimetype'])
        or (v_asset.current_storage_metadata->>'size') !~ '^[0-9]+$'
        or pg_catalog.char_length(v_asset.current_storage_metadata->>'size') > 19
        or (case
          when (v_asset.current_storage_metadata->>'size') ~ '^[0-9]+$'
            and pg_catalog.char_length(
              v_asset.current_storage_metadata->>'size'
            ) <= 19
          then (v_asset.current_storage_metadata->>'size')::numeric
            <> v_asset.byte_size::numeric
          else true
        end)
        or pg_catalog.lower(pg_catalog.btrim(
          v_asset.current_storage_metadata->>'mimetype'
        )) <> v_asset.mime_type
      then
        raise exception using errcode = '55000',
          message = 'CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH';
      end if;

      v_assets := v_assets || pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'source_artwork_asset_id', v_asset.id,
          'asset_role', v_asset.asset_role,
          'mime_type', v_asset.mime_type,
          'byte_size', v_asset.byte_size::text,
          'storage_bucket', v_asset.storage_bucket,
          'storage_object_path', v_asset.storage_object_path,
          'storage_object_id', v_asset.current_storage_object_id,
          'storage_object_version', v_asset.current_storage_object_version,
          'asset_sequence', v_asset_sequence
        )
      );
    end loop;

    v_slots := v_slots || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'source_campaign_slot_id', v_slot.id,
        'identifier', v_slot.identifier,
        'side_or_section', v_slot.side_or_section,
        'slot_sequence', v_slot_sequence,
        'placement_id', v_placement.id,
        'opportunity_id', v_opportunity.id,
        'advertiser_id', v_advertiser.id,
        'advertiser_name', v_advertiser.name,
        'artwork_package_id', v_package.id,
        'artwork_version_id', v_version.id,
        'review_decision_id', v_review.id,
        'print_ready_release_id', v_print_release.id,
        'assets', v_assets
      )
    );
  end loop;

  return pg_catalog.jsonb_build_object(
    'campaign', pg_catalog.jsonb_build_object(
      'campaign_id', v_campaign.id,
      'name', v_campaign.name,
      'territory', v_campaign.territory,
      'product_type', v_campaign.product_type,
      'publication_date', v_campaign.publication_date::text,
      'print_deadline', v_campaign.print_deadline::text,
      'mailing_quantity', v_campaign.mailing_quantity,
      'slot_count', v_slot_count,
      'production_release_id', v_release.id,
      'released_at', pg_catalog.to_char(
        v_release.released_at at time zone 'UTC',
        'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'
      )
    ),
    'slots', v_slots
  );
end
$$;

alter function public.build_campaign_production_package_source(uuid, uuid, boolean)
  owner to postgres;
revoke all on function public.build_campaign_production_package_source(
  uuid, uuid, boolean
) from public, anon, authenticated, service_role;

create function public.resolve_campaign_production_package_source(
  p_trusted_organization_id uuid,
  p_campaign_id uuid,
  p_operation_id uuid,
  p_trusted_actor_user_id uuid
)
returns table(
  replayed boolean,
  production_package_id uuid,
  created_at timestamptz,
  asset_count integer,
  total_asset_bytes bigint,
  manifest_sha256_checksum text,
  package_fingerprint_sha256_checksum text,
  manifest_json jsonb,
  source_json jsonb
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_membership_count integer;
  v_membership public.organization_memberships;
  v_existing public.campaign_production_packages;
  v_release public.campaign_production_releases;
begin
  if p_trusted_organization_id is null or p_campaign_id is null
    or p_operation_id is null or p_trusted_actor_user_id is null
  then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;

  select pg_catalog.count(*) into v_membership_count
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_trusted_organization_id
    and membership.user_id = p_trusted_actor_user_id
    and membership.status = 'active';

  if v_membership_count = 1 then
    select membership.* into v_membership
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    where membership.organization_id = p_trusted_organization_id
      and membership.user_id = p_trusted_actor_user_id
      and membership.status = 'active'
    for share of membership, organization, profile;
  end if;

  if v_membership_count <> 1 then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;
  if v_membership.role not in ('owner', 'administrator', 'designer') then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED';
  end if;

  select package.* into v_existing
  from public.campaign_production_packages as package
  where package.organization_id = p_trusted_organization_id
    and package.operation_id = p_operation_id;
  if found then
    if v_existing.campaign_id is distinct from p_campaign_id then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT';
    end if;
    return query select true, v_existing.id, v_existing.created_at,
      v_existing.asset_count, v_existing.total_asset_bytes,
      v_existing.manifest_sha256_checksum,
      v_existing.package_fingerprint_sha256_checksum,
      v_existing.manifest_json, null::jsonb;
    return;
  end if;

  select release.* into v_release
  from public.campaign_production_releases as release
  where release.organization_id = p_trusted_organization_id
    and release.campaign_id = p_campaign_id;
  if found and exists (
    select 1 from public.campaign_production_packages as package
    where package.organization_id = p_trusted_organization_id
      and package.campaign_production_release_id = v_release.id
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_ALREADY_EXISTS';
  end if;

  return query select false, null::uuid, null::timestamptz,
    null::integer, null::bigint, null::text, null::text, null::jsonb,
    public.build_campaign_production_package_source(
      p_trusted_organization_id, p_campaign_id, true
    );
end
$$;

alter function public.resolve_campaign_production_package_source(
  uuid, uuid, uuid, uuid
) owner to postgres;
revoke all on function public.resolve_campaign_production_package_source(
  uuid, uuid, uuid, uuid
) from public, anon, authenticated;
grant execute on function public.resolve_campaign_production_package_source(
  uuid, uuid, uuid, uuid
) to service_role;

create function public.finalize_campaign_production_package(
  p_trusted_organization_id uuid,
  p_campaign_id uuid,
  p_operation_id uuid,
  p_trusted_actor_user_id uuid,
  p_manifest_json jsonb,
  p_manifest_sha256_checksum text,
  p_package_fingerprint_sha256_checksum text,
  p_preflight_assets jsonb
)
returns table(
  campaign_id uuid,
  production_package_id uuid,
  created_at timestamptz,
  asset_count integer,
  total_asset_bytes bigint,
  manifest_sha256_checksum text,
  package_fingerprint_sha256_checksum text,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_membership_count integer;
  v_membership public.organization_memberships;
  v_campaign public.campaigns;
  v_existing public.campaign_production_packages;
  v_release public.campaign_production_releases;
  v_source jsonb;
  v_expected_slots jsonb := '[]'::jsonb;
  v_expected_assets jsonb := '[]'::jsonb;
  v_slot jsonb;
  v_source_asset jsonb;
  v_preflight jsonb;
  v_preflight_count integer;
  v_index integer := 0;
  v_total_bytes bigint := 0;
  v_manifest_digest text;
  v_expected_fingerprint text;
  v_package_id uuid := pg_catalog.gen_random_uuid();
  v_created_at timestamptz := pg_catalog.transaction_timestamp();
  v_fingerprint_json jsonb;
begin
  if p_trusted_organization_id is null or p_campaign_id is null
    or p_operation_id is null or p_trusted_actor_user_id is null
    or p_manifest_json is null or p_preflight_assets is null
  then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;

  select pg_catalog.count(*) into v_membership_count
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_trusted_organization_id
    and membership.user_id = p_trusted_actor_user_id
    and membership.status = 'active';
  if v_membership_count = 1 then
    select membership.* into v_membership
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    where membership.organization_id = p_trusted_organization_id
      and membership.user_id = p_trusted_actor_user_id
      and membership.status = 'active'
    for share of membership, organization, profile;
  end if;
  if v_membership_count <> 1 then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;
  if v_membership.role not in ('owner', 'administrator', 'designer') then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'campaign_production_package_operation:'
      || p_trusted_organization_id::text || ':' || p_operation_id::text, 0
  ));

  select campaign.* into v_campaign from public.campaigns as campaign
  where campaign.organization_id = p_trusted_organization_id
    and campaign.id = p_campaign_id for update;
  if not found then
    raise exception using errcode = '22023', message = 'CAMPAIGN_NOT_FOUND';
  end if;

  select package.* into v_existing
  from public.campaign_production_packages as package
  where package.organization_id = p_trusted_organization_id
    and package.operation_id = p_operation_id for update;
  if found then
    if v_existing.campaign_id is distinct from p_campaign_id
      or v_existing.manifest_json is distinct from p_manifest_json
      or v_existing.manifest_sha256_checksum
        is distinct from p_manifest_sha256_checksum
      or v_existing.package_fingerprint_sha256_checksum
        is distinct from p_package_fingerprint_sha256_checksum
    then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT';
    end if;
    return query select v_existing.campaign_id, v_existing.id,
      v_existing.created_at, v_existing.asset_count,
      v_existing.total_asset_bytes, v_existing.manifest_sha256_checksum,
      v_existing.package_fingerprint_sha256_checksum, true;
    return;
  end if;

  select release.* into v_release
  from public.campaign_production_releases as release
  where release.organization_id = p_trusted_organization_id
    and release.campaign_id = p_campaign_id for update;
  if not found then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_RELEASE_REQUIRED';
  end if;
  if exists (
    select 1 from public.campaign_production_packages as package
    where package.organization_id = p_trusted_organization_id
      and package.campaign_production_release_id = v_release.id
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_ALREADY_EXISTS';
  end if;

  -- Accepted global lock order: Campaign was locked above, then each graph
  -- class is locked in deterministic identity order. No Campaign lock follows.
  perform 1 from public.campaign_slots as slot
    where slot.campaign_id = p_campaign_id
    order by slot.identifier collate "C", slot.id for update;
  perform 1 from public.placements as placement
    where placement.campaign_id = p_campaign_id
      or placement.campaign_slot_id in (
        select locked_slot.id from public.campaign_slots as locked_slot
        where locked_slot.campaign_id = p_campaign_id
      ) order by placement.id for update;
  perform 1 from public.opportunities as opportunity
    where opportunity.id in (
      select placement.opportunity_id from public.placements as placement
      where placement.campaign_id = p_campaign_id
    ) order by opportunity.id for update;
  perform 1 from public.advertisers as advertiser
    where advertiser.id in (
      select placement.advertiser_id from public.placements as placement
      where placement.campaign_id = p_campaign_id
    ) order by advertiser.id for update;
  perform 1 from public.artwork_packages as package
    where package.placement_id in (
      select placement.id from public.placements as placement
      where placement.campaign_id = p_campaign_id
    ) order by package.id for update;
  perform 1 from public.artwork_versions as version
    where version.artwork_package_id in (
      select package.id from public.artwork_packages as package
      join public.placements as placement on placement.id = package.placement_id
      where placement.campaign_id = p_campaign_id
    ) order by version.id for update;
  perform 1 from public.artwork_review_decisions as decision
    where decision.placement_id in (
      select placement.id from public.placements as placement
      where placement.campaign_id = p_campaign_id
    ) order by decision.id for update;
  perform 1 from public.artwork_print_ready_releases as print_release
    where print_release.placement_id in (
      select placement.id from public.placements as placement
      where placement.campaign_id = p_campaign_id
    ) order by print_release.id for update;
  perform 1 from public.artwork_assets as asset
    where asset.artwork_version_id in (
      select version.id from public.artwork_versions as version
      join public.artwork_packages as package
        on package.id = version.artwork_package_id
      join public.placements as placement on placement.id = package.placement_id
      where placement.campaign_id = p_campaign_id
    ) order by asset.id for update;
  perform 1 from storage.objects as object
    where (object.bucket_id, object.name) in (
      select asset.storage_bucket, asset.storage_object_path
      from public.artwork_assets as asset
      join public.artwork_versions as version
        on version.id = asset.artwork_version_id
      join public.artwork_packages as package
        on package.id = version.artwork_package_id
      join public.placements as placement on placement.id = package.placement_id
      where placement.campaign_id = p_campaign_id
    ) order by object.id for update;

  if v_campaign.status <> 'ready_for_print' then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_SOURCE_STATUS_INVALID';
  end if;
  v_source := public.build_campaign_production_package_source(
    p_trusted_organization_id, p_campaign_id, true
  );

  if pg_catalog.jsonb_typeof(p_preflight_assets) <> 'array'
    or pg_catalog.jsonb_array_length(p_preflight_assets) < 1
    or pg_catalog.jsonb_array_length(p_preflight_assets) > 25000
  then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;
  v_preflight_count := pg_catalog.jsonb_array_length(p_preflight_assets);

  for v_slot in select value from pg_catalog.jsonb_array_elements(v_source->'slots')
  loop
    declare v_manifest_artwork jsonb := '[]'::jsonb;
    begin
      for v_source_asset in
        select value from pg_catalog.jsonb_array_elements(v_slot->'assets')
      loop
        v_index := v_index + 1;
        v_preflight := p_preflight_assets->(v_index - 1);
        if v_preflight is null
          or pg_catalog.jsonb_typeof(v_preflight) <> 'object'
          or not (v_preflight ?& array[
            'source_artwork_asset_id', 'storage_object_id',
            'storage_object_version', 'slot_sequence', 'asset_sequence',
            'package_path', 'mime_type', 'byte_size', 'sha256_checksum',
            'advertiser_name'
          ])
          or v_preflight - array[
            'source_artwork_asset_id', 'storage_object_id',
            'storage_object_version', 'slot_sequence', 'asset_sequence',
            'package_path', 'mime_type', 'byte_size', 'sha256_checksum',
            'advertiser_name'
          ] <> '{}'::jsonb
          or pg_catalog.jsonb_typeof(
            v_preflight->'source_artwork_asset_id'
          ) <> 'string'
          or pg_catalog.jsonb_typeof(v_preflight->'storage_object_id')
            <> 'string'
          or pg_catalog.jsonb_typeof(v_preflight->'storage_object_version')
            <> 'string'
          or pg_catalog.jsonb_typeof(v_preflight->'slot_sequence')
            <> 'number'
          or pg_catalog.jsonb_typeof(v_preflight->'asset_sequence')
            <> 'number'
          or pg_catalog.jsonb_typeof(v_preflight->'package_path')
            <> 'string'
          or pg_catalog.jsonb_typeof(v_preflight->'mime_type') <> 'string'
          or pg_catalog.jsonb_typeof(v_preflight->'byte_size') <> 'string'
          or pg_catalog.jsonb_typeof(v_preflight->'sha256_checksum')
            <> 'string'
          or pg_catalog.jsonb_typeof(v_preflight->'advertiser_name')
            <> 'string'
          or v_preflight->>'source_artwork_asset_id'
            is distinct from v_source_asset->>'source_artwork_asset_id'
          or v_preflight->>'storage_object_id'
            is distinct from v_source_asset->>'storage_object_id'
          or v_preflight->>'storage_object_version'
            is distinct from v_source_asset->>'storage_object_version'
          or v_preflight->>'slot_sequence'
            is distinct from v_slot->>'slot_sequence'
          or v_preflight->>'asset_sequence'
            is distinct from v_source_asset->>'asset_sequence'
          or v_preflight->>'mime_type'
            is distinct from v_source_asset->>'mime_type'
          or v_preflight->>'byte_size'
            is distinct from v_source_asset->>'byte_size'
          or v_preflight->>'advertiser_name'
            is distinct from v_slot->>'advertiser_name'
        then
          raise exception using errcode = '55000',
            message = case
              when v_preflight->>'storage_object_id'
                  is distinct from v_source_asset->>'storage_object_id'
                or v_preflight->>'storage_object_version'
                  is distinct from v_source_asset->>'storage_object_version'
                or v_preflight->>'mime_type'
                  is distinct from v_source_asset->>'mime_type'
                or v_preflight->>'byte_size'
                  is distinct from v_source_asset->>'byte_size'
              then 'CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH'
              when v_preflight->>'advertiser_name'
                is distinct from v_slot->>'advertiser_name'
              then 'CAMPAIGN_PRODUCTION_PACKAGE_CONCURRENT_STATE_CHANGE'
              else 'CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH'
            end;
        end if;

        if (v_preflight->>'sha256_checksum') !~ '^[0-9a-f]{64}$'
          or v_preflight->>'package_path' is distinct from
            public.campaign_production_package_path(
              (v_slot->>'slot_sequence')::integer,
              v_slot->>'identifier',
              (v_source_asset->>'asset_sequence')::integer,
              v_source_asset->>'asset_role',
              v_source_asset->>'mime_type'
            )
        then
          raise exception using errcode = '22023',
            message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
        end if;

        v_total_bytes := v_total_bytes + (v_source_asset->>'byte_size')::bigint;
        v_expected_assets := v_expected_assets || pg_catalog.jsonb_build_array(
          pg_catalog.jsonb_build_object(
            'path', v_preflight->>'package_path',
            'sha256', v_preflight->>'sha256_checksum',
            'storage_object_id', v_preflight->>'storage_object_id',
            'storage_object_version', v_preflight->>'storage_object_version'
          )
        );
        v_manifest_artwork := v_manifest_artwork || pg_catalog.jsonb_build_array(
          pg_catalog.jsonb_build_object(
            'sequence', (v_source_asset->>'asset_sequence')::integer,
            'role', v_source_asset->>'asset_role',
            'path', v_preflight->>'package_path',
            'media_type', v_source_asset->>'mime_type',
            'bytes', (v_source_asset->>'byte_size')::bigint,
            'sha256', v_preflight->>'sha256_checksum'
          )
        );
      end loop;
      v_expected_slots := v_expected_slots || pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'sequence', (v_slot->>'slot_sequence')::integer,
          'label', v_slot->>'identifier',
          'section', v_slot->>'side_or_section',
          'advertiser_name', v_slot->>'advertiser_name',
          'artwork', v_manifest_artwork
        )
      );
    end;
  end loop;

  if v_index <> v_preflight_count then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;

  if pg_catalog.jsonb_typeof(p_manifest_json) <> 'object'
    or not (p_manifest_json ?& array[
      'schema','campaign','production','release','slots'
    ])
    or p_manifest_json - array['schema','campaign','production','release','slots']
      <> '{}'::jsonb
    or p_manifest_json->>'schema' <> 'atlas.production-manifest.v1'
    or p_manifest_json->'campaign' is distinct from pg_catalog.jsonb_build_object(
      'name', v_source->'campaign'->>'name',
      'territory', v_source->'campaign'->>'territory',
      'product_type', v_source->'campaign'->>'product_type',
      'publication_date', v_source->'campaign'->>'publication_date',
      'print_deadline', v_source->'campaign'->>'print_deadline',
      'mailing_quantity', (v_source->'campaign'->>'mailing_quantity')::integer,
      'slot_count', (v_source->'campaign'->>'slot_count')::integer
    )
    or p_manifest_json->'release' is distinct from pg_catalog.jsonb_build_object(
      'released_at', v_source->'campaign'->>'released_at'
    )
    or p_manifest_json->'slots' is distinct from v_expected_slots
  then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;

  -- Production instructions are canonical strings/integers with exact keys.
  if pg_catalog.jsonb_typeof(p_manifest_json->'production') <> 'object'
    or not ((p_manifest_json->'production') ?& array[
      'finished_width','finished_height','dimension_unit','bleed','safe_margin',
      'printed_sides','color_mode','minimum_resolution_dpi','stock_substrate',
      'finish_coating','output_profile','preferred_print_method','proof_type',
      'quantity_tolerance_percent','notes'
    ])
    or (p_manifest_json->'production') - array[
      'finished_width','finished_height','dimension_unit','bleed','safe_margin',
      'printed_sides','color_mode','minimum_resolution_dpi','stock_substrate',
      'finish_coating','output_profile','preferred_print_method','proof_type',
      'quantity_tolerance_percent','notes'
    ] <> '{}'::jsonb
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'finished_width'
    ) <> 'string'
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'finished_height'
    ) <> 'string'
    or pg_catalog.jsonb_typeof(p_manifest_json->'production'->'bleed')
      <> 'string'
    or pg_catalog.jsonb_typeof(p_manifest_json->'production'->'safe_margin')
      <> 'string'
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'dimension_unit'
    ) <> 'string'
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'printed_sides'
    ) <> 'number'
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'minimum_resolution_dpi'
    ) <> 'number'
    or pg_catalog.jsonb_typeof(p_manifest_json->'production'->'color_mode')
      <> 'string'
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'stock_substrate'
    ) <> 'string'
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'finish_coating'
    ) <> 'string'
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'output_profile'
    ) not in ('string','null')
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'preferred_print_method'
    ) not in ('string','null')
    or pg_catalog.jsonb_typeof(p_manifest_json->'production'->'proof_type')
      not in ('string','null')
    or pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'quantity_tolerance_percent'
    ) not in ('string','null')
    or pg_catalog.jsonb_typeof(p_manifest_json->'production'->'notes')
      not in ('string','null')
    or (p_manifest_json->'production'->>'finished_width')
      !~ '^(0|[1-9][0-9]{0,3})(\.[0-9]{0,2}[1-9])?$'
    or (p_manifest_json->'production'->>'finished_height')
      !~ '^(0|[1-9][0-9]{0,3})(\.[0-9]{0,2}[1-9])?$'
    or (p_manifest_json->'production'->>'bleed')
      !~ '^(0|[1-9][0-9]{0,2})(\.[0-9]{0,2}[1-9])?$'
    or (p_manifest_json->'production'->>'safe_margin')
      !~ '^(0|[1-9][0-9]{0,2})(\.[0-9]{0,2}[1-9])?$'
    or (p_manifest_json->'production'->>'finished_width')::numeric
      not between 0.001 and 1000
    or (p_manifest_json->'production'->>'finished_height')::numeric
      not between 0.001 and 1000
    or (p_manifest_json->'production'->>'bleed')::numeric not between 0 and 100
    or (p_manifest_json->'production'->>'safe_margin')::numeric not between 0 and 100
    or p_manifest_json->'production'->>'dimension_unit' not in ('in','mm')
    or (p_manifest_json->'production'->>'printed_sides') !~ '^[0-9]+$'
    or (p_manifest_json->'production'->>'printed_sides')::integer not between 1 and 16
    or (p_manifest_json->'production'->>'minimum_resolution_dpi') !~ '^[0-9]+$'
    or (p_manifest_json->'production'->>'minimum_resolution_dpi')::integer not between 72 and 2400
    or pg_catalog.char_length(p_manifest_json->'production'->>'color_mode') not between 1 and 60
    or pg_catalog.char_length(p_manifest_json->'production'->>'stock_substrate') not between 1 and 200
    or pg_catalog.char_length(p_manifest_json->'production'->>'finish_coating') not between 1 and 160
    or p_manifest_json->'production'->>'color_mode'
      <> pg_catalog.btrim(p_manifest_json->'production'->>'color_mode')
    or p_manifest_json->'production'->>'stock_substrate'
      <> pg_catalog.btrim(p_manifest_json->'production'->>'stock_substrate')
    or p_manifest_json->'production'->>'finish_coating'
      <> pg_catalog.btrim(p_manifest_json->'production'->>'finish_coating')
    or (case when pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'output_profile'
    ) = 'string' then
      pg_catalog.char_length(p_manifest_json->'production'->>'output_profile')
        not between 1 and 160
      or p_manifest_json->'production'->>'output_profile'
        <> pg_catalog.btrim(p_manifest_json->'production'->>'output_profile')
      else false end)
    or (case when pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'preferred_print_method'
    ) = 'string' then
      pg_catalog.char_length(
        p_manifest_json->'production'->>'preferred_print_method'
      ) not between 1 and 100
      or p_manifest_json->'production'->>'preferred_print_method'
        <> pg_catalog.btrim(
          p_manifest_json->'production'->>'preferred_print_method'
        )
      else false end)
    or (case when pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'proof_type'
    ) = 'string' then
      pg_catalog.char_length(p_manifest_json->'production'->>'proof_type')
        not between 1 and 100
      or p_manifest_json->'production'->>'proof_type'
        <> pg_catalog.btrim(p_manifest_json->'production'->>'proof_type')
      else false end)
    or (case when pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'quantity_tolerance_percent'
    ) = 'string' then
      (p_manifest_json->'production'->>'quantity_tolerance_percent')
        !~ '^(0|[1-9][0-9]{0,2})(\.[0-9]{0,2}[1-9])?$'
      or (p_manifest_json->'production'->>'quantity_tolerance_percent')::numeric
        not between 0 and 100
      else false end)
    or (case when pg_catalog.jsonb_typeof(
      p_manifest_json->'production'->'notes'
    ) = 'string' then
      pg_catalog.char_length(p_manifest_json->'production'->>'notes')
        not between 1 and 1000
      or p_manifest_json->'production'->>'notes'
        <> pg_catalog.btrim(p_manifest_json->'production'->>'notes')
      else false end)
    or pg_catalog.concat_ws('',
      p_manifest_json->'production'->>'color_mode',
      p_manifest_json->'production'->>'stock_substrate',
      p_manifest_json->'production'->>'finish_coating',
      p_manifest_json->'production'->>'output_profile',
      p_manifest_json->'production'->>'preferred_print_method',
      p_manifest_json->'production'->>'proof_type',
      p_manifest_json->'production'->>'notes'
    ) ~ '[<>[:cntrl:]]'
  then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_SPECIFICATIONS_INVALID';
  end if;

  v_manifest_digest := pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(
      public.canonicalize_campaign_production_json(p_manifest_json), 'UTF8'
    ), 'sha256'
  ), 'hex');
  if p_manifest_sha256_checksum is distinct from v_manifest_digest then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;

  v_fingerprint_json := pg_catalog.jsonb_build_object(
    'manifest_sha256', v_manifest_digest,
    'assets', v_expected_assets
  );
  v_expected_fingerprint := pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(
      public.canonicalize_campaign_production_json(v_fingerprint_json), 'UTF8'
    ), 'sha256'
  ), 'hex');
  if p_package_fingerprint_sha256_checksum
    is distinct from v_expected_fingerprint
  then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;

  insert into public.campaign_production_packages(
    id, organization_id, campaign_id, campaign_production_release_id,
    operation_id, package_version, manifest_version, manifest_json,
    manifest_sha256_checksum, package_fingerprint_sha256_checksum,
    asset_count, total_asset_bytes, created_at, creating_membership_id
  ) values (
    v_package_id, p_trusted_organization_id, p_campaign_id, v_release.id,
    p_operation_id, 1, 'atlas.production-manifest.v1', p_manifest_json,
    v_manifest_digest, v_expected_fingerprint, v_index, v_total_bytes,
    v_created_at, v_membership.id
  );

  v_index := 0;
  for v_preflight in select value
    from pg_catalog.jsonb_array_elements(p_preflight_assets)
  loop
    v_index := v_index + 1;
    insert into public.campaign_production_package_assets(
      organization_id, campaign_production_package_id,
      source_artwork_asset_id, storage_object_id, storage_object_version,
      slot_sequence, asset_sequence, package_path, sha256_checksum
    ) values (
      p_trusted_organization_id, v_package_id,
      (v_preflight->>'source_artwork_asset_id')::uuid,
      (v_preflight->>'storage_object_id')::uuid,
      v_preflight->>'storage_object_version',
      (v_preflight->>'slot_sequence')::integer,
      (v_preflight->>'asset_sequence')::integer,
      v_preflight->>'package_path', v_preflight->>'sha256_checksum'
    );
  end loop;

  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (
    p_trusted_organization_id, p_trusted_actor_user_id,
    'campaign.production_package_created', 'campaign', p_campaign_id,
    pg_catalog.jsonb_build_object(
      'production_package_id', v_package_id,
      'asset_count', v_index,
      'total_asset_bytes', v_total_bytes,
      'manifest_version', 'atlas.production-manifest.v1',
      'manifest_sha256_checksum', v_manifest_digest,
      'package_fingerprint_sha256_checksum', v_expected_fingerprint
    )
  );

  return query select p_campaign_id, v_package_id, v_created_at,
    v_index, v_total_bytes, v_manifest_digest, v_expected_fingerprint, false;
end
$$;

alter function public.finalize_campaign_production_package(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) owner to postgres;
revoke all on function public.finalize_campaign_production_package(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) from public, anon, authenticated;
grant execute on function public.finalize_campaign_production_package(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) to service_role;

comment on function public.resolve_campaign_production_package_source(
  uuid, uuid, uuid, uuid
) is 'Service-only read boundary. Resolves exact trusted actor context, cheap operation replay, and the private released production source graph.';
comment on function public.finalize_campaign_production_package(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) is 'Service-only atomic boundary. Re-locks and revalidates the hashed source graph, canonical manifest digest, content fingerprint, evidence inserts, and first-success audit.';

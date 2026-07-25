-- Reserve opaque private-storage paths for artwork assets, authorize only the
-- reservation creator to upload to the exact path, and finalize from trusted
-- storage metadata without creating immutable artwork records.

alter table public.artwork_packages
  add constraint artwork_packages_organization_id_placement_id_key
  unique (organization_id, id, placement_id);

create table public.artwork_asset_intakes (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  placement_id uuid not null,
  artwork_package_id uuid not null,
  created_by_membership_id uuid not null,
  status text not null default 'reserved'
    check (status in ('reserved', 'uploaded', 'consumed')),
  asset_role text not null
    check (asset_role ~ '^[a-z][a-z0-9_]{0,79}$'),
  original_filename text not null
    check (
      length(trim(original_filename)) between 1 and 255
      and position('/' in original_filename) = 0
      and position(E'\\' in original_filename) = 0
    ),
  expected_mime_type text not null
    check (expected_mime_type in (
      'image/png',
      'image/jpeg',
      'image/webp',
      'image/svg+xml',
      'application/pdf'
    )),
  expected_byte_size bigint not null
    check (expected_byte_size between 1 and 104857600),
  metadata jsonb not null default '{}'::jsonb
    check (
      jsonb_typeof(metadata) = 'object'
      and metadata - array[
        'width_px',
        'height_px',
        'page_count',
        'color_space'
      ] = '{}'::jsonb
      and case
        when metadata ? 'width_px' then
          jsonb_typeof(metadata->'width_px') = 'number'
          and (metadata->>'width_px')::numeric =
            trunc((metadata->>'width_px')::numeric)
          and (metadata->>'width_px')::numeric between 1 and 100000
        else true
      end
      and case
        when metadata ? 'height_px' then
          jsonb_typeof(metadata->'height_px') = 'number'
          and (metadata->>'height_px')::numeric =
            trunc((metadata->>'height_px')::numeric)
          and (metadata->>'height_px')::numeric between 1 and 100000
        else true
      end
      and case
        when metadata ? 'page_count' then
          jsonb_typeof(metadata->'page_count') = 'number'
          and (metadata->>'page_count')::numeric =
            trunc((metadata->>'page_count')::numeric)
          and (metadata->>'page_count')::numeric between 1 and 10000
        else true
      end
      and case
        when metadata ? 'color_space' then
          jsonb_typeof(metadata->'color_space') = 'string'
          and length(
            btrim(
              metadata->>'color_space',
              chr(9) || chr(10) || chr(11) || chr(12) || chr(13)
                || chr(32) || chr(160) || chr(5760)
                || chr(8192) || chr(8193) || chr(8194) || chr(8195)
                || chr(8196) || chr(8197) || chr(8198) || chr(8199)
                || chr(8200) || chr(8201) || chr(8202)
                || chr(8232) || chr(8233) || chr(8239)
                || chr(8287) || chr(12288) || chr(65279)
            )
          ) between 1 and 64
        else true
      end
    ),
  storage_bucket text not null default 'artwork-assets'
    check (storage_bucket = 'artwork-assets'),
  storage_object_path text not null,
  uploaded_mime_type text
    check (
      uploaded_mime_type is null
      or uploaded_mime_type in (
        'image/png',
        'image/jpeg',
        'image/webp',
        'image/svg+xml',
        'application/pdf'
      )
    ),
  uploaded_byte_size bigint
    check (
      uploaded_byte_size is null
      or uploaded_byte_size between 1 and 104857600
    ),
  created_at timestamptz not null default now(),
  uploaded_at timestamptz,
  constraint artwork_asset_intakes_organization_placement_fk
    foreign key (organization_id, placement_id)
    references public.placements(organization_id, id),
  constraint artwork_asset_intakes_organization_package_placement_fk
    foreign key (organization_id, artwork_package_id, placement_id)
    references public.artwork_packages(organization_id, id, placement_id),
  constraint artwork_asset_intakes_organization_creator_fk
    foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint artwork_asset_intakes_organization_id_key
    unique (organization_id, id),
  constraint artwork_asset_intakes_storage_object_key
    unique (storage_bucket, storage_object_path),
  constraint artwork_asset_intakes_server_path_check
    check (
      storage_object_path =
        'organizations/' || organization_id::text
        || '/artwork-intakes/' || id::text
    ),
  constraint artwork_asset_intakes_upload_state_check
    check (
      (
        status = 'reserved'
        and uploaded_mime_type is null
        and uploaded_byte_size is null
        and uploaded_at is null
      )
      or (
        status in ('uploaded', 'consumed')
        and uploaded_mime_type is not null
        and uploaded_byte_size is not null
        and uploaded_at is not null
        and uploaded_mime_type = expected_mime_type
        and uploaded_byte_size = expected_byte_size
      )
    )
);

create index artwork_asset_intakes_creator_status_idx
  on public.artwork_asset_intakes(
    organization_id,
    created_by_membership_id,
    status
  );

alter table public.artwork_asset_intakes enable row level security;

revoke all on public.artwork_asset_intakes
  from public, anon, authenticated;

grant select, insert, update, delete on public.artwork_asset_intakes
  to service_role;

insert into storage.buckets(
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'artwork-assets',
  'artwork-assets',
  false,
  104857600,
  array[
    'image/png',
    'image/jpeg',
    'image/webp',
    'image/svg+xml',
    'application/pdf'
  ]::text[]
);

create function public.reserve_artwork_asset_intake(
  p_org_id uuid,
  p_placement_id uuid,
  p_asset_role text,
  p_original_filename text,
  p_expected_mime_type text,
  p_expected_byte_size bigint,
  p_metadata jsonb
)
returns table(
  intake_id uuid,
  storage_bucket text,
  storage_object_path text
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
  v_package_count integer;
  v_metadata jsonb;
  v_metadata_number numeric;
  v_clean_color_space text;
  v_color_space_length integer;
  v_intake_id uuid := gen_random_uuid();
  v_storage_bucket constant text := 'artwork-assets';
  v_storage_object_path text;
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

  if p_asset_role is null
    or p_asset_role !~ '^[a-z][a-z0-9_]{0,79}$'
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_INVALID';
  end if;

  if p_original_filename is null
    or length(trim(p_original_filename)) not between 1 and 255
    or position('/' in p_original_filename) <> 0
    or position(E'\\' in p_original_filename) <> 0
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_INVALID';
  end if;

  if p_expected_mime_type is null
    or p_expected_mime_type not in (
      'image/png',
      'image/jpeg',
      'image/webp',
      'image/svg+xml',
      'application/pdf'
    )
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_INVALID';
  end if;

  if p_expected_byte_size is null
    or p_expected_byte_size not between 1 and 104857600
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_INVALID';
  end if;

  if p_metadata is null then
    v_metadata := '{}'::jsonb;
  else
    if jsonb_typeof(p_metadata) <> 'object'
      or p_metadata - array[
        'width_px',
        'height_px',
        'page_count',
        'color_space'
      ] <> '{}'::jsonb
    then
      raise exception using
        errcode = '22023',
        message = 'ARTWORK_INTAKE_INVALID';
    end if;

    v_metadata := p_metadata;

    if v_metadata ? 'width_px' then
      if jsonb_typeof(v_metadata->'width_px') <> 'number' then
        raise exception using
          errcode = '22023',
          message = 'ARTWORK_INTAKE_INVALID';
      end if;

      v_metadata_number := (v_metadata->>'width_px')::numeric;

      if v_metadata_number <> trunc(v_metadata_number)
        or v_metadata_number not between 1 and 100000
      then
        raise exception using
          errcode = '22023',
          message = 'ARTWORK_INTAKE_INVALID';
      end if;
    end if;

    if v_metadata ? 'height_px' then
      if jsonb_typeof(v_metadata->'height_px') <> 'number' then
        raise exception using
          errcode = '22023',
          message = 'ARTWORK_INTAKE_INVALID';
      end if;

      v_metadata_number := (v_metadata->>'height_px')::numeric;

      if v_metadata_number <> trunc(v_metadata_number)
        or v_metadata_number not between 1 and 100000
      then
        raise exception using
          errcode = '22023',
          message = 'ARTWORK_INTAKE_INVALID';
      end if;
    end if;

    if v_metadata ? 'page_count' then
      if jsonb_typeof(v_metadata->'page_count') <> 'number' then
        raise exception using
          errcode = '22023',
          message = 'ARTWORK_INTAKE_INVALID';
      end if;

      v_metadata_number := (v_metadata->>'page_count')::numeric;

      if v_metadata_number <> trunc(v_metadata_number)
        or v_metadata_number not between 1 and 10000
      then
        raise exception using
          errcode = '22023',
          message = 'ARTWORK_INTAKE_INVALID';
      end if;
    end if;

    if v_metadata ? 'color_space' then
      if jsonb_typeof(v_metadata->'color_space') <> 'string' then
        raise exception using
          errcode = '22023',
          message = 'ARTWORK_INTAKE_INVALID';
      end if;

      v_clean_color_space := btrim(
        v_metadata->>'color_space',
        chr(9) || chr(10) || chr(11) || chr(12) || chr(13)
          || chr(32) || chr(160) || chr(5760)
          || chr(8192) || chr(8193) || chr(8194) || chr(8195)
          || chr(8196) || chr(8197) || chr(8198) || chr(8199)
          || chr(8200) || chr(8201) || chr(8202)
          || chr(8232) || chr(8233) || chr(8239)
          || chr(8287) || chr(12288) || chr(65279)
      );

      select coalesce(
        sum(
          case
            when color_character.value = '' then 0
            when ascii(color_character.value) > 65535 then 2
            else 1
          end
        ),
        0
      )::integer
      into v_color_space_length
      from regexp_split_to_table(
        v_clean_color_space,
        ''
      ) as color_character(value);

      if v_color_space_length not between 1 and 64 then
        raise exception using
          errcode = '22023',
          message = 'ARTWORK_INTAKE_INVALID';
      end if;

      v_metadata := jsonb_set(
        v_metadata,
        '{color_space}',
        to_jsonb(v_clean_color_space)
      );
    end if;
  end if;

  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
  for update;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'PLACEMENT_NOT_FOUND';
  end if;

  if v_placement.status = 'canceled' then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CANCELED';
  end if;

  if v_placement.artwork_status not in ('requested', 'revision_required') then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
  end if;

  select opportunity.assigned_membership_id
  into v_opportunity_assigned_membership_id
  from public.opportunities as opportunity
  where opportunity.organization_id = v_placement.organization_id
    and opportunity.id = v_placement.opportunity_id;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'PLACEMENT_NOT_FOUND';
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
      message = 'NOT_AUTHORIZED';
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
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
  end if;

  select count(*)
  into v_package_count
  from public.artwork_packages as package
  where package.organization_id = p_org_id
    and package.placement_id = p_placement_id;

  if v_package_count <> 1 then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
  end if;

  if v_placement.artwork_status = 'requested' then
    if v_package.current_version_id is not null
      or exists (
        select 1
        from public.artwork_versions as version
        where version.organization_id = p_org_id
          and version.artwork_package_id = v_package.id
      )
    then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_VERSION_STATE_CONFLICT';
    end if;
  elsif v_package.current_version_id is null
    or not exists (
      select 1
      from public.artwork_versions as version
      where version.id = v_package.current_version_id
        and version.organization_id = p_org_id
        and version.artwork_package_id = v_package.id
    )
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
  end if;

  v_storage_object_path :=
    'organizations/' || p_org_id::text
    || '/artwork-intakes/' || v_intake_id::text;

  insert into public.artwork_asset_intakes(
    id,
    organization_id,
    placement_id,
    artwork_package_id,
    created_by_membership_id,
    status,
    asset_role,
    original_filename,
    expected_mime_type,
    expected_byte_size,
    metadata,
    storage_bucket,
    storage_object_path
  )
  values (
    v_intake_id,
    p_org_id,
    p_placement_id,
    v_package.id,
    v_actor_membership_id,
    'reserved',
    p_asset_role,
    p_original_filename,
    p_expected_mime_type,
    p_expected_byte_size,
    v_metadata,
    v_storage_bucket,
    v_storage_object_path
  );

  return query
  select
    v_intake_id,
    v_storage_bucket,
    v_storage_object_path;
end
$$;

revoke all on function public.reserve_artwork_asset_intake(
  uuid,
  uuid,
  text,
  text,
  text,
  bigint,
  jsonb
) from public, anon, authenticated;

grant execute on function public.reserve_artwork_asset_intake(
  uuid,
  uuid,
  text,
  text,
  text,
  bigint,
  jsonb
) to authenticated;

create function public.can_insert_reserved_artwork_asset(
  p_bucket_id text,
  p_object_name text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    auth.uid() is not null
    and p_bucket_id = 'artwork-assets'
    and exists (
      select 1
      from public.artwork_asset_intakes as intake
      join public.organization_memberships as membership
        on membership.organization_id = intake.organization_id
        and membership.id = intake.created_by_membership_id
        and membership.user_id = auth.uid()
        and membership.status = 'active'
      join public.profiles as profile
        on profile.id = membership.user_id
        and profile.status = 'active'
        and profile.active_organization_id = intake.organization_id
      join public.organizations as organization
        on organization.id = intake.organization_id
        and organization.status = 'active'
      join public.placements as placement
        on placement.organization_id = intake.organization_id
        and placement.id = intake.placement_id
        and placement.status <> 'canceled'
        and placement.artwork_status in ('requested', 'revision_required')
      join public.opportunities as opportunity
        on opportunity.organization_id = intake.organization_id
        and opportunity.id = placement.opportunity_id
      join public.artwork_packages as package
        on package.organization_id = intake.organization_id
        and package.id = intake.artwork_package_id
        and package.placement_id = intake.placement_id
      where intake.storage_bucket = p_bucket_id
        and intake.storage_object_path = p_object_name
        and intake.status = 'reserved'
        and intake.uploaded_at is null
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
        and (
          (
            placement.artwork_status = 'requested'
            and package.current_version_id is null
            and not exists (
              select 1
              from public.artwork_versions as version
              where version.organization_id = intake.organization_id
                and version.artwork_package_id = intake.artwork_package_id
            )
          )
          or (
            placement.artwork_status = 'revision_required'
            and package.current_version_id is not null
            and exists (
              select 1
              from public.artwork_versions as version
              where version.organization_id = intake.organization_id
                and version.artwork_package_id = intake.artwork_package_id
                and version.id = package.current_version_id
            )
          )
        )
    );
$$;

revoke all on function public.can_insert_reserved_artwork_asset(text, text)
  from public, anon, authenticated;

grant execute on function public.can_insert_reserved_artwork_asset(text, text)
  to authenticated;

create policy artwork_asset_intakes_exact_insert
on storage.objects
for insert
to authenticated
with check (
  public.can_insert_reserved_artwork_asset(bucket_id, name)
);

create function public.finalize_artwork_asset_intake(
  p_org_id uuid,
  p_intake_id uuid
)
returns table(
  intake_id uuid,
  status text,
  uploaded_byte_size bigint,
  uploaded_mime_type text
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
  v_intake public.artwork_asset_intakes;
  v_placement public.placements;
  v_package public.artwork_packages;
  v_object_metadata jsonb;
  v_uploaded_byte_size bigint;
  v_uploaded_mime_type text;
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

  select intake.*
  into v_intake
  from public.artwork_asset_intakes as intake
  where intake.organization_id = p_org_id
    and intake.id = p_intake_id
  for update;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_NOT_FOUND';
  end if;

  if v_intake.created_by_membership_id <> v_actor_membership_id then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if v_intake.status <> 'reserved'
    or v_intake.uploaded_at is not null
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = v_intake.placement_id
  for update;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_NOT_FOUND';
  end if;

  if v_placement.status = 'canceled' then
    raise exception using
      errcode = '55000',
      message = 'PLACEMENT_CANCELED';
  end if;

  if v_placement.artwork_status not in ('requested', 'revision_required') then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  select opportunity.assigned_membership_id
  into v_opportunity_assigned_membership_id
  from public.opportunities as opportunity
  where opportunity.organization_id = v_placement.organization_id
    and opportunity.id = v_placement.opportunity_id
  for share;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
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
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select package.*
  into v_package
  from public.artwork_packages as package
  where package.organization_id = p_org_id
    and package.id = v_intake.artwork_package_id
    and package.placement_id = v_intake.placement_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  if v_placement.artwork_status = 'requested' then
    if v_package.current_version_id is not null
      or exists (
        select 1
        from public.artwork_versions as version
        where version.organization_id = p_org_id
          and version.artwork_package_id = v_package.id
      )
    then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_INTAKE_STATE_CONFLICT';
    end if;
  elsif v_package.current_version_id is null
    or not exists (
      select 1
      from public.artwork_versions as version
      where version.id = v_package.current_version_id
        and version.organization_id = p_org_id
        and version.artwork_package_id = v_package.id
    )
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  select object.metadata
  into v_object_metadata
  from storage.objects as object
  where object.bucket_id = v_intake.storage_bucket
    and object.name = v_intake.storage_object_path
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
    v_uploaded_byte_size := (v_object_metadata->>'size')::bigint;
  exception
    when numeric_value_out_of_range then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_UPLOAD_METADATA_MISMATCH';
  end;

  v_uploaded_mime_type := lower(trim(v_object_metadata->>'mimetype'));

  if v_uploaded_byte_size <> v_intake.expected_byte_size
    or v_uploaded_mime_type <> v_intake.expected_mime_type
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_UPLOAD_METADATA_MISMATCH';
  end if;

  update public.artwork_asset_intakes as intake
  set
    status = 'uploaded',
    uploaded_byte_size = v_uploaded_byte_size,
    uploaded_mime_type = v_uploaded_mime_type,
    uploaded_at = now()
  where intake.organization_id = p_org_id
    and intake.id = p_intake_id;

  return query
  select
    v_intake.id,
    'uploaded'::text,
    v_uploaded_byte_size,
    v_uploaded_mime_type;
end
$$;

revoke all on function public.finalize_artwork_asset_intake(uuid, uuid)
  from public, anon, authenticated;

grant execute on function public.finalize_artwork_asset_intake(uuid, uuid)
  to authenticated;

-- Atomically turn finalized, trusted artwork intakes into one immutable
-- artwork version. The accepted version-recording RPC remains the sole writer
-- of versions, assets, package pointers, placement receipt state, and audits.

alter table public.artwork_asset_intakes
  add column consumed_by_version_id uuid,
  add column consumed_at timestamptz;

-- Earlier passes exposed no consumption workflow, so a legacy row using the
-- placeholder consumed status has no authoritative version relationship.
-- Preserve such a finalized upload by returning it to the retryable uploaded
-- state before the stronger lifecycle constraint is installed.
update public.artwork_asset_intakes
set status = 'uploaded'
where status = 'consumed';

alter table public.artwork_asset_intakes
  drop constraint artwork_asset_intakes_upload_state_check;

alter table public.artwork_asset_intakes
  add constraint artwork_asset_intakes_upload_state_check
    check (
      (
        status = 'reserved'
        and uploaded_mime_type is null
        and uploaded_byte_size is null
        and uploaded_at is null
        and abandoned_at is null
        and consumed_by_version_id is null
        and consumed_at is null
      )
      or (
        status = 'uploaded'
        and uploaded_mime_type is not null
        and uploaded_byte_size is not null
        and uploaded_at is not null
        and abandoned_at is null
        and consumed_by_version_id is null
        and consumed_at is null
        and uploaded_mime_type = expected_mime_type
        and uploaded_byte_size = expected_byte_size
      )
      or (
        status = 'abandoned'
        and uploaded_mime_type is null
        and uploaded_byte_size is null
        and uploaded_at is null
        and abandoned_at is not null
        and consumed_by_version_id is null
        and consumed_at is null
      )
      or (
        status = 'consumed'
        and uploaded_mime_type is not null
        and uploaded_byte_size is not null
        and uploaded_at is not null
        and abandoned_at is null
        and consumed_by_version_id is not null
        and consumed_at is not null
        and uploaded_mime_type = expected_mime_type
        and uploaded_byte_size = expected_byte_size
      )
    );

alter table public.artwork_asset_intakes
  add constraint artwork_asset_intakes_consumed_version_fk
  foreign key (
    organization_id,
    consumed_by_version_id,
    artwork_package_id
  )
  references public.artwork_versions(
    organization_id,
    id,
    artwork_package_id
  );

create index artwork_asset_intakes_consumed_version_idx
  on public.artwork_asset_intakes(
    organization_id,
    consumed_by_version_id
  )
  where consumed_by_version_id is not null;

-- Replace B5C2A finalization so it shares the accepted workflow lock order.
-- The first intake read supplies candidate relationship IDs only. It takes no
-- lock, is not authorization evidence, and produces no caller-visible result.
create or replace function public.finalize_artwork_asset_intake(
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
  v_candidate_organization_id uuid;
  v_candidate_placement_id uuid;
  v_candidate_package_id uuid;
  v_opportunity_assigned_membership_id uuid;
  v_is_assigned boolean := false;
  v_placement public.placements;
  v_package public.artwork_packages;
  v_intake public.artwork_asset_intakes;
  v_object_metadata jsonb;
  v_uploaded_byte_size bigint;
  v_uploaded_mime_type text;
  v_updated_count integer;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  -- Preserve the existing early active-membership rejection, but repeat this
  -- lookup after the workflow rows are locked before treating it as authority.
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

  -- Nonlocking candidate lookup. These values only identify which authoritative
  -- rows to lock; every field and relationship is checked again afterward.
  select
    intake.organization_id,
    intake.placement_id,
    intake.artwork_package_id
  into
    v_candidate_organization_id,
    v_candidate_placement_id,
    v_candidate_package_id
  from public.artwork_asset_intakes as intake
  where intake.id = p_intake_id;

  if not found
    or v_candidate_organization_id <> p_org_id
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_NOT_FOUND';
  end if;

  -- Authoritative lock order begins here: placement, package, intake, Storage.
  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = v_candidate_organization_id
    and placement.id = v_candidate_placement_id
  for update;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_NOT_FOUND';
  end if;

  select package.*
  into v_package
  from public.artwork_packages as package
  where package.organization_id = v_candidate_organization_id
    and package.id = v_candidate_package_id
    and package.placement_id = v_candidate_placement_id
  for update;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  select intake.*
  into v_intake
  from public.artwork_asset_intakes as intake
  where intake.id = p_intake_id
  for update;

  if not found then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_NOT_FOUND';
  end if;

  -- The candidate read was deliberately non-authoritative. Reject any race
  -- that changed tenant or workflow relationships before this intake lock.
  if v_intake.organization_id <> p_org_id
    or v_intake.organization_id <> v_candidate_organization_id
    or v_intake.placement_id <> v_candidate_placement_id
    or v_intake.artwork_package_id <> v_candidate_package_id
    or v_placement.organization_id <> v_intake.organization_id
    or v_placement.id <> v_intake.placement_id
    or v_package.organization_id <> v_intake.organization_id
    or v_package.id <> v_intake.artwork_package_id
    or v_package.placement_id <> v_intake.placement_id
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  -- Reauthorize independently after the authoritative workflow locks. The
  -- preliminary membership lookup above is not relied upon for this decision.
  v_actor_role := null;
  v_actor_membership_id := null;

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

  if v_actor_membership_id is null
    or v_intake.created_by_membership_id <> v_actor_membership_id
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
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

  -- Preserve the exact-creator retry contract. Context and authorization were
  -- revalidated above, while replay still performs no Storage read or mutation.
  if v_intake.status = 'uploaded' then
    return query
    select
      v_intake.id,
      'uploaded'::text,
      v_intake.uploaded_byte_size,
      v_intake.uploaded_mime_type;
    return;
  end if;

  if v_intake.status <> 'reserved'
    or v_intake.uploaded_at is not null
    or v_intake.expires_at <= now()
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
    and intake.id = p_intake_id
    and intake.placement_id = v_candidate_placement_id
    and intake.artwork_package_id = v_candidate_package_id
    and intake.status = 'reserved'
    and intake.uploaded_at is null
    and intake.expires_at > now();

  get diagnostics v_updated_count = row_count;

  if v_updated_count <> 1 then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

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

create function public.consume_artwork_asset_intakes_into_version(
  p_org_id uuid,
  p_placement_id uuid,
  p_intake_ids uuid[],
  p_submission_source text,
  p_notes text
)
returns table(
  version_id uuid,
  version_number integer,
  consumed_intake_count integer,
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
  v_opportunity_assigned_membership_id uuid;
  v_is_assigned boolean := false;
  v_placement public.placements;
  v_package public.artwork_packages;
  v_package_count integer;
  v_intake public.artwork_asset_intakes;
  v_input_count integer;
  v_locked_count integer;
  v_state_match_count integer;
  v_distinct_consumed_versions integer;
  v_existing_version_id uuid;
  v_existing_version_number integer;
  v_existing_asset_count integer;
  v_matching_asset_count integer;
  v_clean_notes text :=
    case when p_notes is null then null else trim(p_notes) end;
  v_assets jsonb;
  v_object_metadata jsonb;
  v_object_byte_size bigint;
  v_object_mime_type text;
  v_created_version_id uuid;
  v_created_version_number integer;
  v_created_artwork_status text;
  v_consumed_at timestamptz := now();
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

  if p_intake_ids is null then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_INVALID';
  end if;

  v_input_count := cardinality(p_intake_ids);

  if v_input_count not between 1 and 50
    or array_position(p_intake_ids, null) is not null
    or (
      select count(*) <> count(distinct submitted.intake_id)
      from unnest(p_intake_ids) as submitted(intake_id)
    )
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_INVALID';
  end if;

  if p_submission_source is null
    or p_submission_source not in (
      'staff_entered',
      'advertiser_supplied',
      'designer_created'
    )
    or (
      p_notes is not null
      and length(v_clean_notes) not between 1 and 2000
    )
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_INVALID';
  end if;

  -- This placement row is the serialization boundary for all consumption
  -- attempts, including attempts using disjoint intake sets.
  select placement.*
  into v_placement
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'PLACEMENT_NOT_FOUND';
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
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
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

  if v_placement.status = 'canceled' then
    raise exception using errcode = '55000', message = 'PLACEMENT_CANCELED';
  end if;

  -- Lock the one package after the placement and before any intake.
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

  -- Filter by the complete tenant/placement/package identity before locking.
  -- A missing, foreign, or misplaced ID therefore has the same safe result.
  perform intake.id
  from public.artwork_asset_intakes as intake
  where intake.organization_id = p_org_id
    and intake.placement_id = p_placement_id
    and intake.artwork_package_id = v_package.id
    and intake.id = any(p_intake_ids)
  order by intake.id
  for update;

  get diagnostics v_locked_count = row_count;

  if v_locked_count <> v_input_count then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_NOT_FOUND';
  end if;

  -- A received placement is eligible only for an exact, read-only replay.
  if v_placement.artwork_status = 'received' then
    select
      count(*) filter (
        where intake.status = 'consumed'
          and intake.uploaded_mime_type is not null
          and intake.uploaded_byte_size is not null
          and intake.uploaded_at is not null
          and intake.abandoned_at is null
          and intake.consumed_by_version_id is not null
          and intake.consumed_at is not null
      ),
      count(distinct intake.consumed_by_version_id),
      (array_agg(intake.consumed_by_version_id order by intake.id))[1]
    into
      v_state_match_count,
      v_distinct_consumed_versions,
      v_existing_version_id
    from public.artwork_asset_intakes as intake
    where intake.organization_id = p_org_id
      and intake.placement_id = p_placement_id
      and intake.artwork_package_id = v_package.id
      and intake.id = any(p_intake_ids);

    if v_state_match_count <> v_input_count
      or v_distinct_consumed_versions <> 1
      or v_package.current_version_id is distinct from v_existing_version_id
    then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_VERSION_STATE_CONFLICT';
    end if;

    select version.version_number
    into v_existing_version_number
    from public.artwork_versions as version
    where version.organization_id = p_org_id
      and version.artwork_package_id = v_package.id
      and version.id = v_existing_version_id
      and version.submission_source = p_submission_source
      and version.notes is not distinct from v_clean_notes;

    if not found then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_VERSION_STATE_CONFLICT';
    end if;

    select count(*)
    into v_existing_asset_count
    from public.artwork_assets as asset
    where asset.organization_id = p_org_id
      and asset.artwork_version_id = v_existing_version_id;

    select count(*)
    into v_matching_asset_count
    from public.artwork_asset_intakes as intake
    where intake.organization_id = p_org_id
      and intake.placement_id = p_placement_id
      and intake.artwork_package_id = v_package.id
      and intake.id = any(p_intake_ids)
      and exists (
        select 1
        from public.artwork_assets as asset
        where asset.organization_id = intake.organization_id
          and asset.artwork_version_id = v_existing_version_id
          and asset.asset_role = intake.asset_role
          and asset.storage_bucket = intake.storage_bucket
          and asset.storage_object_path = intake.storage_object_path
          and asset.original_filename = intake.original_filename
          and asset.mime_type = intake.uploaded_mime_type
          and asset.byte_size = intake.uploaded_byte_size
          and asset.metadata = intake.metadata
          and asset.sha256_checksum is null
      );

    if v_existing_asset_count <> v_input_count
      or v_matching_asset_count <> v_input_count
    then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_VERSION_STATE_CONFLICT';
    end if;

    return query
    select
      v_existing_version_id,
      v_existing_version_number,
      v_input_count,
      'received'::text,
      true;
    return;
  end if;

  if v_placement.artwork_status not in ('requested', 'revision_required') then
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
      where version.organization_id = p_org_id
        and version.artwork_package_id = v_package.id
        and version.id = v_package.current_version_id
    )
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
  end if;

  select count(*)
  into v_state_match_count
  from public.artwork_asset_intakes as intake
  where intake.organization_id = p_org_id
    and intake.placement_id = p_placement_id
    and intake.artwork_package_id = v_package.id
    and intake.id = any(p_intake_ids)
    and intake.status = 'uploaded'
    and intake.uploaded_mime_type is not null
    and intake.uploaded_byte_size is not null
    and intake.uploaded_at is not null
    and intake.abandoned_at is null
    and intake.consumed_by_version_id is null
    and intake.consumed_at is null;

  if v_state_match_count <> v_input_count then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  if v_input_count < v_package.required_asset_count then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_INVALID';
  end if;

  -- Storage rows are locked only after all selected intake rows, and in the
  -- same deterministic intake UUID order used above.
  for v_intake in
    select intake.*
    from public.artwork_asset_intakes as intake
    where intake.organization_id = p_org_id
      and intake.placement_id = p_placement_id
      and intake.artwork_package_id = v_package.id
      and intake.id = any(p_intake_ids)
    order by intake.id
  loop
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
      v_object_byte_size := (v_object_metadata->>'size')::bigint;
    exception
      when numeric_value_out_of_range then
        raise exception using
          errcode = '55000',
          message = 'ARTWORK_UPLOAD_METADATA_MISMATCH';
    end;

    v_object_mime_type := lower(trim(v_object_metadata->>'mimetype'));

    if v_object_byte_size <> v_intake.uploaded_byte_size
      or v_object_mime_type <> v_intake.uploaded_mime_type
    then
      raise exception using
        errcode = '55000',
        message = 'ARTWORK_UPLOAD_METADATA_MISMATCH';
    end if;
  end loop;

  -- Build the accepted asset JSON solely from finalized server-trusted intake
  -- columns. Ordinality preserves the caller's intake order through recording.
  select jsonb_agg(
    jsonb_build_object(
      'asset_role', intake.asset_role,
      'storage_bucket', intake.storage_bucket,
      'storage_object_path', intake.storage_object_path,
      'original_filename', intake.original_filename,
      'mime_type', intake.uploaded_mime_type,
      'byte_size', intake.uploaded_byte_size,
      'sha256_checksum', null,
      'metadata', intake.metadata
    )
    order by submitted.ordinality
  )
  into v_assets
  from unnest(p_intake_ids)
    with ordinality as submitted(intake_id, ordinality)
  join public.artwork_asset_intakes as intake
    on intake.organization_id = p_org_id
    and intake.placement_id = p_placement_id
    and intake.artwork_package_id = v_package.id
    and intake.id = submitted.intake_id;

  select
    recorded.artwork_version_id,
    recorded.version_number,
    recorded.artwork_status::text
  into
    v_created_version_id,
    v_created_version_number,
    v_created_artwork_status
  from public.record_placement_artwork_version(
    p_org_id,
    p_placement_id,
    p_submission_source,
    v_clean_notes,
    v_assets
  ) as recorded;

  if v_created_version_id is null then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_STATE_CONFLICT';
  end if;

  update public.artwork_asset_intakes as intake
  set
    status = 'consumed',
    consumed_by_version_id = v_created_version_id,
    consumed_at = v_consumed_at
  where intake.organization_id = p_org_id
    and intake.placement_id = p_placement_id
    and intake.artwork_package_id = v_package.id
    and intake.id = any(p_intake_ids)
    and intake.status = 'uploaded'
    and intake.consumed_by_version_id is null
    and intake.consumed_at is null;

  get diagnostics v_locked_count = row_count;

  if v_locked_count <> v_input_count then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  return query
  select
    v_created_version_id,
    v_created_version_number,
    v_input_count,
    v_created_artwork_status,
    false;
end
$$;

-- Migration functions are owned by the database owner. SECURITY DEFINER is
-- deliberate: the owner bypasses RLS only inside this fully qualified,
-- authenticated, fixed-SQL workflow; direct authenticated table writes remain
-- revoked.
revoke all on function public.consume_artwork_asset_intakes_into_version(
  uuid,
  uuid,
  uuid[],
  text,
  text
) from public, anon, authenticated;

grant execute on function public.consume_artwork_asset_intakes_into_version(
  uuid,
  uuid,
  uuid[],
  text,
  text
) to authenticated;

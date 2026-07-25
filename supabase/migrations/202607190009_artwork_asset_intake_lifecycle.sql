-- Harden trusted artwork asset intakes with expiration, abandonment, and a
-- bounded number of active reservations. This migration intentionally leaves
-- private Storage read/update/delete access unchanged.

alter table public.artwork_asset_intakes
  add column expires_at timestamptz,
  add column abandoned_at timestamptz;

update public.artwork_asset_intakes
set expires_at = created_at + interval '24 hours'
where expires_at is null;

alter table public.artwork_asset_intakes
  alter column expires_at set default (now() + interval '24 hours'),
  alter column expires_at set not null;

alter table public.artwork_asset_intakes
  drop constraint if exists artwork_asset_intakes_status_check,
  drop constraint artwork_asset_intakes_upload_state_check;

alter table public.artwork_asset_intakes
  add constraint artwork_asset_intakes_status_check
    check (status in ('reserved', 'uploaded', 'abandoned', 'consumed')),
  add constraint artwork_asset_intakes_upload_state_check
    check (
      (
        status = 'reserved'
        and uploaded_mime_type is null
        and uploaded_byte_size is null
        and uploaded_at is null
        and abandoned_at is null
      )
      or (
        status in ('uploaded', 'consumed')
        and uploaded_mime_type is not null
        and uploaded_byte_size is not null
        and uploaded_at is not null
        and abandoned_at is null
        and uploaded_mime_type = expected_mime_type
        and uploaded_byte_size = expected_byte_size
      )
      or (
        status = 'abandoned'
        and uploaded_mime_type is null
        and uploaded_byte_size is null
        and uploaded_at is null
        and abandoned_at is not null
      )
    );

create index artwork_asset_intakes_active_reservation_idx
  on public.artwork_asset_intakes(
    organization_id,
    placement_id,
    created_by_membership_id,
    expires_at
  )
  where status = 'reserved';

-- Retain the accepted B5C1 implementation behind a non-browser-callable
-- implementation name. The public wrapper takes the placement lock before
-- checking the cap, then delegates all accepted validation and authorization.
alter function public.reserve_artwork_asset_intake(
  uuid,
  uuid,
  text,
  text,
  text,
  bigint,
  jsonb
) rename to reserve_artwork_asset_intake_b5c1;

revoke all on function public.reserve_artwork_asset_intake_b5c1(
  uuid,
  uuid,
  text,
  text,
  text,
  bigint,
  jsonb
) from public, anon, authenticated;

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
  v_actor_membership_id uuid;
  v_locked_placement_id uuid;
  v_active_reservation_count integer;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.id
  into v_actor_membership_id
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

  select placement.id
  into v_locked_placement_id
  from public.placements as placement
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'PLACEMENT_NOT_FOUND';
  end if;

  select count(*)
  into v_active_reservation_count
  from public.artwork_asset_intakes as intake
  where intake.organization_id = p_org_id
    and intake.placement_id = v_locked_placement_id
    and intake.created_by_membership_id = v_actor_membership_id
    and intake.status = 'reserved'
    and intake.expires_at > now();

  if v_active_reservation_count >= 50 then
    raise exception using
      errcode = '54000',
      message = 'ARTWORK_INTAKE_LIMIT_REACHED';
  end if;

  return query
  select result.intake_id, result.storage_bucket, result.storage_object_path
  from public.reserve_artwork_asset_intake_b5c1(
    p_org_id,
    p_placement_id,
    p_asset_role,
    p_original_filename,
    p_expected_mime_type,
    p_expected_byte_size,
    p_metadata
  ) as result;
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

create or replace function public.can_insert_reserved_artwork_asset(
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
        and intake.expires_at > now()
        and intake.uploaded_mime_type is null
        and intake.uploaded_byte_size is null
        and intake.uploaded_at is null
        and intake.abandoned_at is null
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

-- Wrap B5C1 finalization so expiry is checked under the intake row lock before
-- trusted Storage metadata can be copied into the intake.
alter function public.finalize_artwork_asset_intake(uuid, uuid)
  rename to finalize_artwork_asset_intake_b5c1;

revoke all on function public.finalize_artwork_asset_intake_b5c1(uuid, uuid)
  from public, anon, authenticated;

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
  v_actor_membership_id uuid;
  v_status text;
  v_expires_at timestamptz;
  v_created_by_membership_id uuid;
  v_uploaded_byte_size bigint;
  v_uploaded_mime_type text;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.id
  into v_actor_membership_id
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

  select
    intake.status,
    intake.expires_at,
    intake.created_by_membership_id,
    intake.uploaded_byte_size,
    intake.uploaded_mime_type
  into
    v_status,
    v_expires_at,
    v_created_by_membership_id,
    v_uploaded_byte_size,
    v_uploaded_mime_type
  from public.artwork_asset_intakes as intake
  where intake.organization_id = p_org_id
    and intake.id = p_intake_id
  for update;

  if found
    and v_created_by_membership_id <> v_actor_membership_id
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  -- A Server Action response can be lost after the first finalization commits.
  -- Let the same active creator verify that exact completed result without
  -- repeating the Storage read or mutating the intake again.
  if found and v_status = 'uploaded' then
    return query
    select
      p_intake_id,
      'uploaded'::text,
      v_uploaded_byte_size,
      v_uploaded_mime_type;
    return;
  end if;

  if found
    and (
      v_status <> 'reserved'
      or v_expires_at <= now()
    )
  then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  return query
  select
    result.intake_id,
    result.status,
    result.uploaded_byte_size,
    result.uploaded_mime_type
  from public.finalize_artwork_asset_intake_b5c1(
    p_org_id,
    p_intake_id
  ) as result;
end
$$;

revoke all on function public.finalize_artwork_asset_intake(uuid, uuid)
  from public, anon, authenticated;

grant execute on function public.finalize_artwork_asset_intake(uuid, uuid)
  to authenticated;

create function public.abandon_artwork_asset_intake(
  p_org_id uuid,
  p_intake_id uuid
)
returns table(
  intake_id uuid,
  status text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_membership_id uuid;
  v_intake public.artwork_asset_intakes;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.id
  into v_actor_membership_id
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

  if v_intake.status <> 'reserved' then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_INTAKE_STATE_CONFLICT';
  end if;

  update public.artwork_asset_intakes as intake
  set
    status = 'abandoned',
    abandoned_at = now()
  where intake.organization_id = p_org_id
    and intake.id = p_intake_id;

  return query
  select v_intake.id, 'abandoned'::text;
end
$$;

revoke all on function public.abandon_artwork_asset_intake(uuid, uuid)
  from public, anon, authenticated;

grant execute on function public.abandon_artwork_asset_intake(uuid, uuid)
  to authenticated;

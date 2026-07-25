-- Expose a narrow, read-only recovery projection for trusted artwork asset
-- intakes. The function owner deliberately performs the exact storage.objects
-- existence check under SECURITY DEFINER; authenticated callers receive only a
-- boolean and retain no direct Storage SELECT privilege.

create function public.get_artwork_asset_intake_recovery(
  p_org_id uuid,
  p_placement_ids uuid[]
)
returns table(
  intake_id uuid,
  placement_id uuid,
  intake_status text,
  asset_role text,
  original_filename text,
  expected_mime_type text,
  expected_byte_size bigint,
  created_at timestamptz,
  expires_at timestamptz,
  uploaded_at timestamptz,
  created_by_current_membership boolean,
  storage_object_present boolean,
  can_retry_finalize boolean,
  can_abandon boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_membership_id uuid;
  v_actor_role public.organization_role;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.id, membership.role
  into v_actor_membership_id, v_actor_role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = p_org_id
  where membership.organization_id = p_org_id
    and membership.user_id = v_actor_user_id
    and membership.status = 'active';

  if v_actor_membership_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if p_placement_ids is null
    or cardinality(p_placement_ids) > 500
    or array_position(p_placement_ids, null) is not null
  then
    raise exception using
      errcode = '22023',
      message = 'ARTWORK_INTAKE_RECOVERY_INVALID';
  end if;

  if cardinality(p_placement_ids) = 0 then
    return;
  end if;

  return query
  with requested_placements as (
    select distinct requested.placement_id
    from unnest(p_placement_ids) as requested(placement_id)
  ),
  authorized_intakes as (
    select
      intake.*,
      placement.status as placement_status,
      placement.artwork_status,
      package.current_version_id,
      (
        v_actor_role in (
          'owner',
          'administrator',
          'sales_manager',
          'designer'
        )
        or (
          v_actor_role = 'salesperson'
          and (
            v_actor_membership_id = placement.assigned_membership_id
            or v_actor_membership_id = opportunity.assigned_membership_id
          )
        )
      ) as placement_is_authorized,
      exists (
        select 1
        from storage.objects as storage_object
        where storage_object.bucket_id = intake.storage_bucket
          and storage_object.name = intake.storage_object_path
      ) as exact_object_present,
      (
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
      ) as package_is_consistent
    from requested_placements as requested
    join public.placements as placement
      on placement.organization_id = p_org_id
      and placement.id = requested.placement_id
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    join public.artwork_asset_intakes as intake
      on intake.organization_id = placement.organization_id
      and intake.placement_id = placement.id
    join public.artwork_packages as package
      on package.organization_id = intake.organization_id
      and package.id = intake.artwork_package_id
      and package.placement_id = intake.placement_id
    where (
      (
        intake.status = 'uploaded'
        and (
          v_actor_role in (
            'owner',
            'administrator',
            'sales_manager',
            'designer'
          )
          or (
            v_actor_role = 'salesperson'
            and (
              v_actor_membership_id = placement.assigned_membership_id
              or v_actor_membership_id = opportunity.assigned_membership_id
            )
          )
        )
      )
      or (
        intake.status = 'reserved'
        and intake.created_by_membership_id = v_actor_membership_id
      )
    )
  )
  select
    intake.id,
    intake.placement_id,
    intake.status,
    intake.asset_role,
    intake.original_filename,
    intake.expected_mime_type,
    intake.expected_byte_size,
    intake.created_at,
    intake.expires_at,
    intake.uploaded_at,
    intake.created_by_membership_id = v_actor_membership_id,
    intake.exact_object_present,
    (
      intake.status = 'reserved'
      and intake.created_by_membership_id = v_actor_membership_id
      and intake.placement_is_authorized
      and intake.expires_at > now()
      and intake.exact_object_present
      and intake.placement_status <> 'canceled'
      and intake.artwork_status in ('requested', 'revision_required')
      and intake.package_is_consistent
    ),
    (
      intake.status = 'reserved'
      and intake.created_by_membership_id = v_actor_membership_id
    )
  from authorized_intakes as intake
  order by intake.created_at desc, intake.id;
end
$$;

revoke all on function public.get_artwork_asset_intake_recovery(uuid, uuid[])
  from public, anon, authenticated;

grant execute on function public.get_artwork_asset_intake_recovery(uuid, uuid[])
  to authenticated;

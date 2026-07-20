create function public.get_organization_member_display_names(
  p_org_id uuid,
  p_membership_ids uuid[]
)
returns table(
  membership_id uuid,
  display_name text,
  membership_status public.record_status
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if p_org_id is null
    or p_membership_ids is null
    or array_position(p_membership_ids, null) is not null
    or cardinality(p_membership_ids) > 500
  then
    raise exception using
      errcode = '22023',
      message = 'INVALID_MEMBER_DISPLAY_REQUEST';
  end if;

  if v_user_id is null then
    raise exception using
      errcode = '28000',
      message = 'AUTH_REQUIRED';
  end if;

  if not exists(
    select 1
    from public.profiles as caller_profile
    join public.organizations as organization
      on organization.id = p_org_id
      and organization.status = 'active'
    join public.organization_memberships as caller_membership
      on caller_membership.organization_id = organization.id
      and caller_membership.user_id = caller_profile.id
      and caller_membership.status = 'active'
    where caller_profile.id = v_user_id
      and caller_profile.status = 'active'
      and caller_profile.active_organization_id = organization.id
  ) then
    raise exception using
      errcode = '42501',
      message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    membership.id,
    nullif(btrim(profile.display_name), ''),
    membership.status
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id
  join (
    select distinct requested_membership_id
    from unnest(p_membership_ids) as requested(requested_membership_id)
  ) as requested
    on requested.requested_membership_id = membership.id
  where membership.organization_id = p_org_id
  order by membership.id;
end;
$$;

revoke all on function public.get_organization_member_display_names(uuid, uuid[])
from public;

revoke all on function public.get_organization_member_display_names(uuid, uuid[])
from anon;

grant execute on function public.get_organization_member_display_names(uuid, uuid[])
to authenticated;

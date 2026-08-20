-- Membership rows contain authority and identity linkage. Application roles receive only
-- narrow self-context projections; direct table reads remain unavailable.

create function public.organization_choice_key(
  p_user_id uuid,
  p_organization_id uuid
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select 'org1_' || pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'atlas.organization-choice.v1',
          p_user_id::text,
          p_organization_id::text
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$$;

alter function public.organization_choice_key(uuid, uuid) owner to postgres;
revoke all on function public.organization_choice_key(uuid, uuid)
from public, anon, authenticated, service_role;

create function public.get_my_organization_choices()
returns table(
  organization_key text,
  organization_name text,
  membership_role public.organization_role
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    public.organization_choice_key(membership.user_id, organization.id),
    organization.name,
    membership.role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  left join public.profiles as profile
    on profile.id = membership.user_id
  where membership.user_id = auth.uid()
    and membership.status = 'active'
    and auth.uid() is not null
    and (profile.id is null or profile.status = 'active')
  order by pg_catalog.lower(organization.name), organization.id
$$;

alter function public.get_my_organization_choices() owner to postgres;
revoke all on function public.get_my_organization_choices()
from public, anon, service_role;
grant execute on function public.get_my_organization_choices() to authenticated;

create function public.get_current_membership_context()
returns table(
  membership_id uuid,
  organization_id uuid,
  organization_name text,
  membership_role public.organization_role,
  membership_status public.record_status
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    membership.id,
    organization.id,
    organization.name,
    membership.role,
    membership.status
  from public.profiles as profile
  join public.organizations as organization
    on organization.id = profile.active_organization_id
    and organization.status = 'active'
  join public.organization_memberships as membership
    on membership.organization_id = organization.id
    and membership.user_id = profile.id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager',
      'salesperson', 'designer', 'finance'
    )
  where profile.id = auth.uid()
    and profile.status = 'active'
    and auth.uid() is not null
$$;

alter function public.get_current_membership_context() owner to postgres;
revoke all on function public.get_current_membership_context()
from public, anon, service_role;
grant execute on function public.get_current_membership_context() to authenticated;

create function public.set_active_organization_by_key(p_organization_key text)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_membership_id uuid;
  v_organization_id uuid;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_organization_key is null
    or p_organization_key !~ '^org1_[0-9a-f]{64}$'
  then
    raise exception using errcode = '22023', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  insert into public.profiles(
    id, display_name, normalized_email, active_organization_id
  )
  select
    actor.id,
    pg_catalog.left(
      case
        when pg_catalog.btrim(actor.raw_user_meta_data->>'display_name') <> ''
          then pg_catalog.btrim(actor.raw_user_meta_data->>'display_name')
        else pg_catalog.split_part(actor.email, '@', 1)
      end,
      160
    ),
    pg_catalog.lower(actor.email),
    null
  from auth.users as actor
  where actor.id = v_user_id
  on conflict (id) do nothing;

  perform 1
  from public.profiles as profile
  where profile.id = v_user_id
    and profile.status = 'active'
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  select membership.id, organization.id
  into v_membership_id, v_organization_id
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  where membership.user_id = v_user_id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager',
      'salesperson', 'designer', 'finance'
    )
    and public.organization_choice_key(v_user_id, organization.id)
      = p_organization_key
  limit 1;

  if v_membership_id is null or v_organization_id is null then
    raise exception using errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  perform 1
  from public.organizations as organization
  where organization.id = v_organization_id
    and organization.status = 'active'
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  perform 1
  from public.organization_memberships as membership
  where membership.id = v_membership_id
    and membership.organization_id = v_organization_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager',
      'salesperson', 'designer', 'finance'
    )
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  update public.profiles
  set active_organization_id = v_organization_id
  where id = v_user_id
    and status = 'active';
  if not found then
    raise exception using errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;
  return true;
end
$$;

alter function public.set_active_organization_by_key(text) owner to postgres;
revoke all on function public.set_active_organization_by_key(text)
from public, anon, service_role;
grant execute on function public.set_active_organization_by_key(text)
to authenticated;

create or replace function public.get_organization_member_display_names(
  p_org_id uuid,
  p_membership_ids uuid[]
)
returns table(
  membership_id uuid,
  display_name text,
  membership_status public.record_status
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  if p_org_id is null
    or p_membership_ids is null
    or pg_catalog.array_position(p_membership_ids, null) is not null
    or pg_catalog.cardinality(p_membership_ids) > 500
  then
    raise exception using
      errcode = '22023', message = 'INVALID_MEMBER_DISPLAY_REQUEST';
  end if;

  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson', 'designer'
  ) then
    return;
  end if;

  return query
  with visible_placements as (
    select placement.*
    from public.placements as placement
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where placement.organization_id = p_org_id
      and (
        v_actor.actor_role in (
          'owner', 'administrator', 'sales_manager', 'designer'
        )
        or (
          v_actor.actor_role = 'salesperson'
          and v_actor.actor_membership_id in (
            placement.assigned_membership_id,
            opportunity.assigned_membership_id
          )
        )
      )
  ), eligible_memberships as (
    select v_actor.actor_membership_id as membership_id
    union
    select placement.assigned_membership_id
    from visible_placements as placement
    union
    select opportunity.assigned_membership_id
    from public.opportunities as opportunity
    where opportunity.organization_id = p_org_id
      and exists (
        select 1 from visible_placements as placement
        where placement.opportunity_id = opportunity.id
      )
    union
    select artwork_package.requested_by_membership_id
    from public.artwork_packages as artwork_package
    where artwork_package.organization_id = p_org_id
      and exists (
        select 1 from visible_placements as placement
        where placement.id = artwork_package.placement_id
      )
    union
    select artwork_version.submitted_by_membership_id
    from public.artwork_versions as artwork_version
    join public.artwork_packages as artwork_package
      on artwork_package.organization_id = artwork_version.organization_id
      and artwork_package.id = artwork_version.artwork_package_id
    where artwork_version.organization_id = p_org_id
      and exists (
        select 1 from visible_placements as placement
        where placement.id = artwork_package.placement_id
      )
  )
  select
    membership.id,
    nullif(pg_catalog.btrim(profile.display_name), ''),
    membership.status
  from public.organization_memberships as membership
  join public.profiles as profile on profile.id = membership.user_id
  join (
    select distinct requested_membership_id
    from pg_catalog.unnest(p_membership_ids)
      as requested(requested_membership_id)
  ) as requested on requested.requested_membership_id = membership.id
  where membership.organization_id = p_org_id
    and (
      v_actor.actor_role in ('owner', 'administrator')
      or (
        v_actor.actor_role = 'sales_manager'
        and membership.role in ('sales_manager', 'salesperson')
      )
      or (
        v_actor.actor_role in ('salesperson', 'designer')
        and membership.id in (
          select eligible.membership_id
          from eligible_memberships as eligible
          where eligible.membership_id is not null
        )
      )
    )
  order by membership.id;
end
$$;

alter function public.get_organization_member_display_names(uuid, uuid[])
owner to postgres;

revoke execute on function public.set_active_organization(uuid)
from authenticated;
revoke all on table public.organization_memberships
from public, anon, authenticated, service_role;
drop policy if exists memberships_select_internal
on public.organization_memberships;

comment on function public.get_my_organization_choices() is
  'Returns only the caller own active Organization choices through opaque browser keys.';
comment on function public.get_current_membership_context() is
  'Returns only the caller authoritative active selected internal Membership context.';

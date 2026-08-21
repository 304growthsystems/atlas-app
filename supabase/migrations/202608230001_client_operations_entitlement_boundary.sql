-- Private platform entitlement for the Client Operations workspace.

create table public.organization_client_operations_entitlements (
  organization_id uuid primary key
    references public.organizations(id) on delete cascade,
  enabled boolean not null
);

alter table public.organization_client_operations_entitlements enable row level security;
revoke all on public.organization_client_operations_entitlements
from public, anon, authenticated, service_role;

comment on table public.organization_client_operations_entitlements is
  'Private platform authority for the Client Operations workspace. Absence and false both deny access.';

insert into public.organization_client_operations_entitlements(
  organization_id, enabled
)
select organization.id, true
from public.organizations as organization
on conflict (organization_id) do nothing;

create function public.initialize_client_operations_entitlement()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.organization_client_operations_entitlements(
    organization_id, enabled
  ) values (
    new.id, true
  );
  return new;
end
$$;

alter function public.initialize_client_operations_entitlement()
  owner to postgres;
revoke all on function public.initialize_client_operations_entitlement()
from public, anon, authenticated, service_role;

create trigger initialize_client_operations_entitlement
after insert on public.organizations
for each row execute function public.initialize_client_operations_entitlement();

create function public.get_selected_organization_module_access(p_org_id uuid)
returns table(client_operations_enabled boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.resolve_task_reader_context(p_org_id);

  return query
  select coalesce(entitlement.enabled, false)
  from public.organizations as organization
  left join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = organization.id
  where organization.id = p_org_id
    and organization.status = 'active';
end
$$;

alter function public.get_selected_organization_module_access(uuid)
  owner to postgres;
revoke all on function public.get_selected_organization_module_access(uuid)
from public, anon, authenticated, service_role;
grant execute on function public.get_selected_organization_module_access(uuid)
to authenticated;

create or replace function public.resolve_client_actor_context(p_org_id uuid)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;

  return query
  select v_user_id, membership.id, membership.role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = membership.organization_id
    and entitlement.enabled
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
  for share of membership, organization, profile, entitlement;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create or replace function public.resolve_client_service_actor_context(p_org_id uuid)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
  end if;

  return query
  select v_user_id, membership.id, membership.role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = membership.organization_id
    and entitlement.enabled
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
  for share of membership, organization, profile, entitlement;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

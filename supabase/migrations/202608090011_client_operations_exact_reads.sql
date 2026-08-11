-- G4A: narrow exact-entity read models for Client Operations navigation.

create function public.get_client(
  p_org_id uuid,
  p_client_id uuid
)
returns table(
  client_id uuid,
  name text,
  status text,
  primary_account_owner_display_name text,
  has_account_owner boolean,
  is_advertiser boolean,
  advertiser_status text,
  created_at timestamptz,
  updated_at timestamptz,
  can_edit boolean,
  can_assign_owner boolean,
  can_archive boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if p_client_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    client.id,
    client.name,
    client.status::text,
    case when owner_membership.id is null then null
      else nullif(pg_catalog.btrim(owner_profile.display_name), '') end,
    client.primary_account_owner_membership_id is not null,
    advertiser.id is not null,
    advertiser.status::text,
    client.created_at,
    client.updated_at,
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator')
      and client.status = 'active'
  from public.clients as client
  left join public.organization_memberships as owner_membership
    on owner_membership.organization_id = client.organization_id
    and owner_membership.id = client.primary_account_owner_membership_id
  left join public.profiles as owner_profile
    on owner_profile.id = owner_membership.user_id
  left join public.advertisers as advertiser
    on advertiser.organization_id = client.organization_id
    and advertiser.id = client.id
  where client.organization_id = p_org_id
    and client.id = p_client_id
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id = v_actor.actor_membership_id
      )
    );
end
$$;

create function public.get_client_service(
  p_org_id uuid,
  p_client_id uuid,
  p_client_service_id uuid
)
returns table(
  client_service_id uuid,
  service_definition_id uuid,
  service_code text,
  service_name text,
  status text,
  started_on date,
  ended_on date,
  primary_owner_display_name text,
  has_primary_owner boolean,
  primary_owner_inactive boolean,
  created_at timestamptz,
  updated_at timestamptz,
  can_assign_owner boolean,
  can_activate boolean,
  can_pause boolean,
  can_resume boolean,
  can_end boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor
  from public.resolve_client_service_actor_context(p_org_id);
  if p_client_id is null or p_client_service_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    client_service.id,
    definition.id,
    definition.code,
    definition.name,
    client_service.status,
    client_service.started_on,
    client_service.ended_on,
    owner_profile.display_name,
    client_service.primary_owner_membership_id is not null,
    client_service.primary_owner_membership_id is not null and (
      owner_membership.id is null
      or owner_membership.status <> 'active'
      or owner_membership.role not in ('owner', 'administrator')
      or owner_profile.id is null
      or owner_profile.status <> 'active'
    ),
    client_service.created_at,
    client_service.updated_at,
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status <> 'ended'
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status = 'draft'
      and client.status = 'active'
      and definition.status = 'active'
      and public.client_service_owner_permitted(
        p_org_id, client_service.primary_owner_membership_id
      )
      and exists (
        select 1 from pg_catalog.pg_timezone_names as timezone_name
        join public.organizations as organization
          on organization.id = p_org_id
          and organization.timezone = timezone_name.name
      ),
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status = 'active',
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status = 'paused'
      and client.status = 'active'
      and definition.status = 'active'
      and public.client_service_owner_permitted(
        p_org_id, client_service.primary_owner_membership_id
      ),
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status <> 'ended'
  from public.client_services as client_service
  join public.clients as client
    on client.organization_id = client_service.organization_id
    and client.id = client_service.client_id
  join public.service_definitions as definition
    on definition.organization_id = client_service.organization_id
    and definition.id = client_service.service_definition_id
  left join public.organization_memberships as owner_membership
    on owner_membership.organization_id = client_service.organization_id
    and owner_membership.id = client_service.primary_owner_membership_id
  left join public.profiles as owner_profile
    on owner_profile.id = owner_membership.user_id
  where client_service.organization_id = p_org_id
    and client_service.client_id = p_client_id
    and client_service.id = p_client_service_id
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'finance'
        and client_service.status in ('active', 'paused', 'ended')
      )
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id
          = v_actor.actor_membership_id
        and client_service.status in ('active', 'paused', 'ended')
      )
    );
end
$$;

create function public.get_service_obligation(
  p_org_id uuid,
  p_client_service_id uuid,
  p_service_obligation_id uuid
)
returns table(
  service_obligation_id uuid,
  code text,
  title text,
  description text,
  status text,
  schedule_type text,
  anchor_on date,
  next_due_on date,
  created_at timestamptz,
  updated_at timestamptz,
  can_edit boolean,
  can_activate boolean,
  can_retire boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_local_today date;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);
  if p_client_service_id is null or p_service_obligation_id is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  if v_actor.actor_role in ('finance', 'designer', 'advertiser') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_local_today := public.client_service_effective_date(p_org_id, v_instant);

  return query
  select
    obligation.id,
    obligation.code,
    obligation.title,
    obligation.description,
    obligation.status,
    obligation.schedule_type,
    obligation.anchor_on,
    case
      when obligation.status = 'retired' then null
      when obligation.schedule_type = 'one_time' then obligation.anchor_on
      else public.next_service_obligation_due_on(
        obligation.schedule_type, obligation.anchor_on, v_local_today
      )
    end,
    obligation.created_at,
    obligation.updated_at,
    (
      v_actor.actor_role in ('owner', 'administrator')
      and obligation.status in ('draft', 'active')
      and client_service.status <> 'ended'
    ) or (
      v_actor.actor_role = 'sales_manager'
      and obligation.status = 'draft'
      and client_service.status <> 'ended'
    ),
    v_actor.actor_role in ('owner', 'administrator')
      and obligation.status = 'draft'
      and client_service.status = 'active'
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator')
      and obligation.status in ('draft', 'active')
  from public.service_obligations as obligation
  join public.client_services as client_service
    on client_service.organization_id = obligation.organization_id
    and client_service.id = obligation.client_service_id
  join public.clients as client
    on client.organization_id = client_service.organization_id
    and client.id = client_service.client_id
  where obligation.organization_id = p_org_id
    and obligation.client_service_id = p_client_service_id
    and obligation.id = p_service_obligation_id
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id
          = v_actor.actor_membership_id
        and obligation.status = 'active'
      )
    );
end
$$;

alter function public.get_client(uuid, uuid) owner to postgres;
alter function public.get_client_service(uuid, uuid, uuid) owner to postgres;
alter function public.get_service_obligation(uuid, uuid, uuid) owner to postgres;

revoke all on function
  public.get_client(uuid, uuid),
  public.get_client_service(uuid, uuid, uuid),
  public.get_service_obligation(uuid, uuid, uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_client(uuid, uuid),
  public.get_client_service(uuid, uuid, uuid),
  public.get_service_obligation(uuid, uuid, uuid)
to authenticated;

-- Controlled Pilot First-Use Readiness V1 derives a bounded setup summary
-- from authoritative Organization configuration and operational records.

create function public.get_selected_organization_first_use_readiness(
  p_org_id uuid
)
returns table(
  setup_state text,
  projection text,
  timezone_state text,
  has_active_service boolean,
  has_active_client boolean,
  has_active_client_service boolean,
  has_active_obligation boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_timezone_state text;
  v_has_active_service boolean;
  v_has_active_client boolean;
  v_has_active_client_service boolean;
  v_has_active_obligation boolean;
  v_operational boolean;
  v_detailed boolean;
begin
  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  with readiness_facts as materialized (
    select
      case
        when not exists (
          select 1
          from pg_catalog.pg_timezone_names as accepted
          where accepted.name = organization.timezone
        ) then 'invalid'::text
        when not organization.timezone_confirmed then 'unconfirmed'::text
        else 'confirmed'::text
      end as timezone_state,
      exists (
        select 1
        from public.service_definitions as definition
        where definition.organization_id = organization.id
          and definition.status = 'active'
      ) as has_active_service,
      exists (
        select 1
        from public.clients as client
        where client.organization_id = organization.id
          and client.status = 'active'
      ) as has_active_client,
      exists (
        select 1
        from public.client_services as client_service
        join public.clients as client
          on client.organization_id = client_service.organization_id
          and client.id = client_service.client_id
          and client.status = 'active'
        join public.service_definitions as definition
          on definition.organization_id = client_service.organization_id
          and definition.id = client_service.service_definition_id
          and definition.status = 'active'
        where client_service.organization_id = organization.id
          and client_service.status = 'active'
      ) as has_active_client_service,
      exists (
        select 1
        from public.service_obligations as obligation
        join public.client_services as client_service
          on client_service.organization_id = obligation.organization_id
          and client_service.id = obligation.client_service_id
          and client_service.status = 'active'
        join public.clients as client
          on client.organization_id = client_service.organization_id
          and client.id = client_service.client_id
          and client.status = 'active'
        join public.service_definitions as definition
          on definition.organization_id = client_service.organization_id
          and definition.id = client_service.service_definition_id
          and definition.status = 'active'
        where obligation.organization_id = organization.id
          and obligation.status = 'active'
      ) as has_active_obligation
    from public.organizations as organization
    where organization.id = p_org_id
      and organization.status = 'active'
  )
  select
    facts.timezone_state,
    facts.has_active_service,
    facts.has_active_client,
    facts.has_active_client_service,
    facts.has_active_obligation
  into strict
    v_timezone_state,
    v_has_active_service,
    v_has_active_client,
    v_has_active_client_service,
    v_has_active_obligation
  from readiness_facts as facts;

  v_detailed := v_actor.actor_role in ('owner', 'administrator');
  v_operational :=
    v_timezone_state = 'confirmed'
    and v_has_active_service
    and v_has_active_client
    and v_has_active_client_service
    and v_has_active_obligation;

  if v_actor.actor_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson',
    'designer', 'finance'
  )
    or v_timezone_state not in ('confirmed', 'unconfirmed', 'invalid')
    or v_has_active_service is null
    or v_has_active_client is null
    or v_has_active_client_service is null
    or v_has_active_obligation is null
    or v_operational is null
  then
    raise exception using
      errcode = '55000', message = 'FIRST_USE_READINESS_INVARIANT';
  end if;

  return query
  select
    case
      when v_operational then 'operational'::text
      when v_detailed then 'action_required'::text
      else 'administrator_required'::text
    end,
    case when v_detailed then 'detailed'::text else 'coarse'::text end,
    case when v_detailed then v_timezone_state else null::text end,
    case when v_detailed then v_has_active_service else null::boolean end,
    case when v_detailed then v_has_active_client else null::boolean end,
    case when v_detailed then v_has_active_client_service else null::boolean end,
    case when v_detailed then v_has_active_obligation else null::boolean end;
end
$$;

alter function public.get_selected_organization_first_use_readiness(uuid)
  owner to postgres;
revoke all on function
  public.get_selected_organization_first_use_readiness(uuid)
from public, anon, authenticated, service_role;
grant execute on function
  public.get_selected_organization_first_use_readiness(uuid)
to authenticated;

comment on function public.get_selected_organization_first_use_readiness(uuid) is
  'Selected-Organization first-use readiness projection with detailed Owner/Administrator facts and identifier-free coarse internal-role state.';

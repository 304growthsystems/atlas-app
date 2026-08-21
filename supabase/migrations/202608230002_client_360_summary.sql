-- Role-projected Client 360 summary derived from authoritative current state.

create function public.get_client_360_summary(
  p_org_id uuid,
  p_client_id uuid
)
returns table(
  projection text,
  has_primary_contact boolean,
  has_primary_location boolean,
  current_service_count integer,
  active_service_count integer,
  active_obligation_count integer,
  open_occurrence_count integer
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor
  from public.resolve_client_actor_context(p_org_id);

  if p_client_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    case when v_actor.actor_role = 'finance'
      then 'commercial' else 'operational' end,
    case when v_actor.actor_role = 'finance' then null
      else exists (
        select 1
        from public.client_contact_purposes as purpose
        join public.advertiser_contacts as contact
          on contact.organization_id = purpose.organization_id
          and contact.client_id = purpose.client_id
          and contact.id = purpose.contact_id
          and contact.status = 'active'
        where purpose.organization_id = client.organization_id
          and purpose.client_id = client.id
          and purpose.purpose = 'primary'
      ) end,
    case when v_actor.actor_role = 'finance' then null
      else exists (
        select 1
        from public.client_location_purposes as purpose
        join public.advertiser_locations as location
          on location.organization_id = purpose.organization_id
          and location.client_id = purpose.client_id
          and location.id = purpose.location_id
          and location.status = 'active'
        where purpose.organization_id = client.organization_id
          and purpose.client_id = client.id
          and purpose.purpose = 'primary'
      ) end,
    (
      select pg_catalog.count(*)::integer
      from public.client_services as client_service
      where client_service.organization_id = client.organization_id
        and client_service.client_id = client.id
        and client_service.status in ('draft', 'active', 'paused')
    ),
    (
      select pg_catalog.count(*)::integer
      from public.client_services as client_service
      where client_service.organization_id = client.organization_id
        and client_service.client_id = client.id
        and client_service.status = 'active'
    ),
    case when v_actor.actor_role = 'finance' then null
      else (
        select pg_catalog.count(*)::integer
        from public.client_services as client_service
        join public.service_obligations as obligation
          on obligation.organization_id = client_service.organization_id
          and obligation.client_service_id = client_service.id
          and obligation.status = 'active'
        where client_service.organization_id = client.organization_id
          and client_service.client_id = client.id
          and client_service.status = 'active'
      ) end,
    case when v_actor.actor_role = 'finance' then null
      else (
        select pg_catalog.count(*)::integer
        from public.client_services as client_service
        join public.service_obligations as obligation
          on obligation.organization_id = client_service.organization_id
          and obligation.client_service_id = client_service.id
          and obligation.status = 'active'
        join public.service_obligation_occurrences as occurrence
          on occurrence.organization_id = obligation.organization_id
          and occurrence.service_obligation_id = obligation.id
          and occurrence.client_service_id = client_service.id
          and occurrence.status = 'open'
        where client_service.organization_id = client.organization_id
          and client_service.client_id = client.id
          and client_service.status = 'active'
      ) end
  from public.clients as client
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

alter function public.get_client_360_summary(uuid, uuid) owner to postgres;
revoke all on function public.get_client_360_summary(uuid, uuid)
from public, anon, authenticated, service_role;
grant execute on function public.get_client_360_summary(uuid, uuid)
to authenticated;

comment on function public.get_client_360_summary(uuid, uuid) is
  'Identifier-free selected-Organization Client summary. Open Occurrences are materialized records, not a complete-health claim.';

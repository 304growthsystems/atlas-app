-- Separate always-available Client Core from optional Service Delivery.

comment on table public.organization_client_operations_entitlements is
  'Private platform authority for Service Delivery. Absence and false both deny Service Catalog, Client Services, obligations, occurrences, and service-linked Tasks.';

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
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
  for share of membership, organization, profile;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.has_selected_service_delivery_access(p_org_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1
    from public.profiles as profile
    join public.organization_memberships as membership
      on membership.user_id = profile.id
      and membership.organization_id = profile.active_organization_id
      and membership.status = 'active'
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.organization_client_operations_entitlements as entitlement
      on entitlement.organization_id = organization.id
      and entitlement.enabled
    where profile.id = auth.uid()
      and profile.status = 'active'
      and profile.active_organization_id = p_org_id
      and membership.role <> 'advertiser'
  );
$$;

alter function public.has_selected_service_delivery_access(uuid) owner to postgres;
revoke all on function public.has_selected_service_delivery_access(uuid)
from public, anon, authenticated, service_role;

drop function public.get_client_360_summary(uuid, uuid);
create function public.get_client_360_summary(
  p_org_id uuid,
  p_client_id uuid
)
returns table(
  projection text,
  service_delivery_enabled boolean,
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
  v_service_delivery_enabled boolean;
begin
  select * into v_actor
  from public.resolve_client_actor_context(p_org_id);

  if p_client_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  v_service_delivery_enabled :=
    public.has_selected_service_delivery_access(p_org_id);

  return query
  select
    case when v_actor.actor_role = 'finance'
      then 'commercial' else 'operational' end,
    v_service_delivery_enabled,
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
    case when not v_service_delivery_enabled then null else (
      select pg_catalog.count(*)::integer
      from public.client_services as client_service
      where client_service.organization_id = client.organization_id
        and client_service.client_id = client.id
        and client_service.status in ('draft', 'active', 'paused')
    ) end,
    case when not v_service_delivery_enabled then null else (
      select pg_catalog.count(*)::integer
      from public.client_services as client_service
      where client_service.organization_id = client.organization_id
        and client_service.client_id = client.id
        and client_service.status = 'active'
    ) end,
    case when not v_service_delivery_enabled or v_actor.actor_role = 'finance'
      then null else (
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
    case when not v_service_delivery_enabled or v_actor.actor_role = 'finance'
      then null else (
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
  'Identifier-free Client Core summary with nullable Service Delivery facts when that optional module is unavailable.';

create function public.is_service_delivery_task_relation(p_relation_type text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(p_relation_type in (
    'client_service', 'service_obligation', 'service_obligation_occurrence'
  ), false);
$$;

alter function public.is_service_delivery_task_relation(text) owner to postgres;
revoke all on function public.is_service_delivery_task_relation(text)
from public, anon, authenticated, service_role;

do $task_helpers$
declare
  function_record record;
  function_definition text;
  guarded_source text;
  denial_statement text;
  relation_argument text;
begin
  for function_record in
    select procedure.oid, procedure.proname, procedure.prosrc
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.prosecdef
      and procedure.proname in (
        'task_existing_access_permitted', 'task_relation_permitted',
        'task_read_relation_permitted', 'task_phase_g_assignee_permitted',
        'task_relation_options_phase_f', 'task_read_related_label',
        'task_history_relation_display'
      )
  loop
    denial_statement := case
      when function_record.proname = 'task_relation_options_phase_f' then 'return;'
      when function_record.proname in (
        'task_read_related_label', 'task_history_relation_display'
      ) then 'return null;'
      else 'return false;'
    end;
    relation_argument := case
      when function_record.proname in (
        'task_relation_options_phase_f', 'task_history_relation_display'
      ) then 'p_relation_type'
      else 'p_related_entity_type'
    end;
    guarded_source := pg_catalog.regexp_replace(
      function_record.prosrc,
      '\mbegin\M',
      pg_catalog.format(
        E'begin\n  if public.is_service_delivery_task_relation(%I)\n    and not public.has_selected_service_delivery_access(p_org_id) then\n    %s\n  end if;',
        relation_argument,
        denial_statement
      )
    );
    function_definition := pg_catalog.replace(
      pg_catalog.pg_get_functiondef(function_record.oid),
      function_record.prosrc,
      guarded_source
    );
    execute function_definition;
  end loop;
end
$task_helpers$;

do $task_rows$
declare
  function_record record;
  function_definition text;
  guarded_source text;
begin
  for function_record in
    select procedure.oid, procedure.prosrc
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.prosecdef
      and procedure.prosrc like '%where task.organization_id = p_org_id%'
  loop
    guarded_source := pg_catalog.replace(
      function_record.prosrc,
      'where task.organization_id = p_org_id',
      E'where task.organization_id = p_org_id\n    and (\n      not public.is_service_delivery_task_relation(task.related_entity_type)\n      or public.has_selected_service_delivery_access(p_org_id)\n    )'
    );
    function_definition := pg_catalog.replace(
      pg_catalog.pg_get_functiondef(function_record.oid),
      function_record.prosrc,
      guarded_source
    );
    execute function_definition;
  end loop;
end
$task_rows$;

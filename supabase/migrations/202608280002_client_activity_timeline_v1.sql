-- Client Activity Timeline V1 derives a bounded, role-projected view from
-- existing immutable evidence. It does not create a duplicate activity log.

create function public.client_activity_opaque_key(
  p_actor_user_id uuid,
  p_organization_id uuid,
  p_source_kind text,
  p_source_id uuid
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select 'act1_' || pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'atlas.client-activity.v1', p_actor_user_id, p_organization_id,
          p_source_kind, p_source_id
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$$;

create function public.client_activity_actor_category(
  p_organization_id uuid,
  p_actor_membership_id uuid
)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_actor_membership_id is null then 'atlas'
    when exists (
      select 1
      from public.managed_service_operator_assignments as assignment
      where assignment.client_organization_id = p_organization_id
        and assignment.execution_membership_id = p_actor_membership_id
    ) then 'provider'
    else 'client'
  end
$$;

create function public.get_client_activity_timeline(
  p_org_id uuid,
  p_client_id uuid,
  p_window_days integer default 30,
  p_limit integer default 50
)
returns table(
  activity_key text,
  activity_kind text,
  summary_text text,
  context_label text,
  actor_category text,
  occurred_at timestamptz,
  destination_kind text,
  destination_key text,
  organization_timezone text,
  window_days integer,
  evaluated_activity_count integer,
  is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_assignment_id uuid;
  v_is_managed boolean;
  v_service_enabled boolean := false;
  v_requests_enabled boolean := false;
  v_timezone text;
  v_timezone_complete boolean := false;
  v_window_start timestamptz;
  v_window_end timestamptz;
  v_local_today date;
begin
  if p_org_id is null
    or p_client_id is null
    or p_window_days not in (30, 90)
    or p_limit is null
    or p_limit not between 1 and 50
  then
    raise exception using
      errcode = '22023', message = 'CLIENT_ACTIVITY_INVALID_INPUT';
  end if;

  select * into v_actor
  from public.resolve_client_actor_context(p_org_id);

  v_assignment_id := nullif(
    pg_catalog.current_setting('atlas.managed_service_assignment_id', true), ''
  )::uuid;
  v_is_managed := v_assignment_id is not null;

  if not v_is_managed then
    if v_actor.actor_role not in ('owner', 'administrator') then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
    select exists (
      select 1
      from public.organization_client_operations_entitlements as entitlement
      where entitlement.organization_id = p_org_id
        and entitlement.enabled
    ) into v_service_enabled;
    v_requests_enabled := true;
  else
    select
      exists (
        select 1
        from public.organization_client_operations_entitlements as entitlement
        where entitlement.organization_id = p_org_id
          and entitlement.enabled
      )
        and 'service_delivery' = any(assignment.scopes)
        and 'service_delivery' = any(relationship.scopes),
      'client_requests' = any(assignment.scopes)
        and 'client_requests' = any(relationship.scopes)
    into v_service_enabled, v_requests_enabled
    from public.managed_service_operator_assignments as assignment
    join public.managed_service_relationships as relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
    where assignment.id = v_assignment_id
      and assignment.client_organization_id = p_org_id
      and assignment.operator_user_id = v_actor.actor_user_id
      and assignment.execution_membership_id = v_actor.actor_membership_id
      and assignment.status = 'active'
      and 'client_core' = any(assignment.scopes)
      and 'client_core' = any(relationship.scopes)
      and assignment.scopes <@ relationship.scopes
    for share of assignment, relationship;
    if not found then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
  end if;

  if not exists (
    select 1 from public.clients as client
    where client.organization_id = p_org_id and client.id = p_client_id
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select organization.timezone,
    organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names as timezone_name
      where timezone_name.name = organization.timezone
    )
  into v_timezone, v_timezone_complete
  from public.organizations as organization
  where organization.id = p_org_id;

  if v_timezone_complete then
    v_local_today := pg_catalog.timezone(
      v_timezone, pg_catalog.statement_timestamp()
    )::date;
    v_window_start := pg_catalog.timezone(
      v_timezone, (v_local_today - (p_window_days - 1))::timestamp
    );
    v_window_end := pg_catalog.timezone(
      v_timezone, (v_local_today + 1)::timestamp
    );
  end if;

  return query
  with candidates as materialized (
    select event.id as internal_id, 'client'::text as source_kind,
      case event.event_type
        when 'created' then 'client_created'
        when 'identity_updated' then 'client_identity_updated'
        when 'account_owner_changed' then 'client_owner_changed'
        when 'archived' then 'client_archived'
        else 'client_restored'
      end::text as kind,
      case event.event_type
        when 'created' then 'Client record created.'
        when 'identity_updated' then 'Client details updated.'
        when 'account_owner_changed' then 'Client account owner changed.'
        when 'archived' then 'Client record archived.'
        else 'Client record restored.'
      end::text as summary,
      coalesce(public.command_center_safe_label(client.name), 'Client') as context,
      event.actor_membership_id, event.created_at as event_at,
      null::text as target_kind, null::text as target_key
    from public.client_events as event
    join public.clients as client
      on client.organization_id = event.organization_id
      and client.id = event.client_id
    where v_timezone_complete
      and event.organization_id = p_org_id
      and event.client_id = p_client_id
      and event.created_at >= v_window_start
      and event.created_at < v_window_end

    union all

    select event.id, 'contact',
      case event.event_type
        when 'created' then 'contact_created'
        when 'archived' then 'contact_archived'
        else 'contact_updated'
      end,
      case event.event_type
        when 'created' then 'Client contact added.'
        when 'archived' then 'Client contact archived.'
        else 'Client contact updated.'
      end,
      'Client contact', event.actor_membership_id, event.created_at,
      null::text, null::text
    from public.client_contact_events as event
    where v_timezone_complete
      and event.organization_id = p_org_id
      and event.client_id = p_client_id
      and event.created_at >= v_window_start
      and event.created_at < v_window_end

    union all

    select event.id, 'location',
      case event.event_type
        when 'created' then 'location_created'
        when 'archived' then 'location_archived'
        else 'location_updated'
      end,
      case event.event_type
        when 'created' then 'Client location added.'
        when 'archived' then 'Client location archived.'
        else 'Client location updated.'
      end,
      'Client location', event.actor_membership_id, event.created_at,
      null::text, null::text
    from public.client_location_events as event
    where v_timezone_complete
      and event.organization_id = p_org_id
      and event.client_id = p_client_id
      and event.created_at >= v_window_start
      and event.created_at < v_window_end

    union all

    select event.id, 'client_service',
      case event.event_type
        when 'created' then 'client_service_assigned'
        when 'owner_changed' then 'client_service_owner_changed'
        when 'activated' then 'client_service_activated'
        when 'paused' then 'client_service_paused'
        when 'resumed' then 'client_service_resumed'
        else 'client_service_ended'
      end,
      case event.event_type
        when 'created' then 'Service assigned to Client.'
        when 'owner_changed' then 'Service owner changed.'
        when 'activated' then 'Client Service activated.'
        when 'paused' then 'Client Service paused.'
        when 'resumed' then 'Client Service resumed.'
        else 'Client Service ended.'
      end,
      coalesce(public.command_center_safe_label(definition.name), 'Client Service'),
      event.actor_membership_id, event.created_at, null::text, null::text
    from public.client_service_events as event
    join public.client_services as client_service
      on client_service.organization_id = event.organization_id
      and client_service.id = event.client_service_id
    join public.service_definitions as definition
      on definition.organization_id = client_service.organization_id
      and definition.id = client_service.service_definition_id
    where v_timezone_complete and v_service_enabled
      and event.organization_id = p_org_id
      and client_service.client_id = p_client_id
      and event.created_at >= v_window_start
      and event.created_at < v_window_end

    union all

    select occurrence.id, 'service_occurrence',
      'service_occurrence_materialized', 'Service work scheduled.',
      coalesce(
        public.command_center_safe_label(occurrence.obligation_title_snapshot),
        'Service work'
      ),
      null::uuid, occurrence.created_at, null::text, null::text
    from public.service_obligation_occurrences as occurrence
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    where v_timezone_complete and v_service_enabled
      and occurrence.organization_id = p_org_id
      and client_service.client_id = p_client_id
      and occurrence.created_at >= v_window_start
      and occurrence.created_at < v_window_end

    union all

    select evidence.id, 'service_resolution',
      case evidence.resolution_type
        when 'manual_completion' then 'service_occurrence_completed'
        else 'service_occurrence_waived'
      end,
      case evidence.resolution_type
        when 'manual_completion' then 'Service work completed.'
        else 'Service work waived.'
      end,
      coalesce(
        public.command_center_safe_label(occurrence.obligation_title_snapshot),
        'Service work'
      ),
      evidence.actor_membership_id, evidence.created_at, null::text, null::text
    from public.service_occurrence_resolution_evidence as evidence
    join public.service_obligation_occurrences as occurrence
      on occurrence.organization_id = evidence.organization_id
      and occurrence.id = evidence.occurrence_id
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    where v_timezone_complete and v_service_enabled
      and evidence.organization_id = p_org_id
      and client_service.client_id = p_client_id
      and evidence.created_at >= v_window_start
      and evidence.created_at < v_window_end

    union all

    select event.id, 'client_request',
      case event.event_type
        when 'requested' then 'client_request_created'
        when 'response_received' then 'client_request_response_received'
        when 'resolved' then 'client_request_resolved'
        else 'client_request_canceled'
      end,
      case event.event_type
        when 'requested' then 'Client Request created.'
        when 'response_received' then 'Client response received.'
        when 'resolved' then 'Client Request resolved.'
        else 'Client Request canceled.'
      end,
      case when visible.allowed then coalesce(
        public.command_center_safe_label(request.title), 'Client Request'
      ) else 'Restricted request' end,
      event.actor_membership_id, event.occurred_at, 'client_request',
      public.client_request_key(v_actor.actor_user_id, request.id, p_org_id)
    from public.client_request_events as event
    join public.client_requests as request
      on request.organization_id = event.organization_id
      and request.id = event.client_request_id
    cross join lateral (
      select public.client_request_can_see_detail(
        request.sensitivity, v_actor.actor_role, v_is_managed,
        v_actor.actor_membership_id, v_assignment_id,
        request.created_by_membership_id,
        request.responsible_owner_membership_id,
        request.managed_assignment_id
      ) as allowed
    ) as visible
    where v_timezone_complete and v_requests_enabled
      and event.organization_id = p_org_id
      and request.client_id = p_client_id
      and event.occurred_at >= v_window_start
      and event.occurred_at < v_window_end
  ), projected as materialized (
    select public.client_activity_opaque_key(
        v_actor.actor_user_id, p_org_id, candidate.source_kind,
        candidate.internal_id
      ) as safe_key,
      candidate.kind, candidate.summary, candidate.context,
      public.client_activity_actor_category(
        p_org_id, candidate.actor_membership_id
      ) as safe_actor,
      candidate.event_at, candidate.target_kind, candidate.target_key
    from candidates as candidate
  ), counts as (
    select pg_catalog.count(*)::integer as activity_count from projected
  ), limited as (
    select projected.*, counts.activity_count
    from projected cross join counts
    order by projected.event_at desc, projected.safe_key
    limit p_limit
  ), result_rows as (
    select limited.safe_key, limited.kind, limited.summary, limited.context,
      limited.safe_actor, limited.event_at, limited.target_kind,
      limited.target_key, v_timezone, p_window_days,
      limited.activity_count, limited.activity_count > p_limit,
      v_timezone_complete and limited.activity_count <= p_limit
    from limited
    union all
    select null::text, null::text, null::text, null::text, null::text,
      null::timestamptz, null::text, null::text,
      case when v_timezone_complete then v_timezone else null end,
      p_window_days, counts.activity_count, false, v_timezone_complete
    from counts
    where not exists (select 1 from limited)
  )
  select * from result_rows
  order by event_at desc nulls last, safe_key nulls last;
end
$$;

alter function public.client_activity_opaque_key(uuid, uuid, text, uuid)
  owner to postgres;
alter function public.client_activity_actor_category(uuid, uuid)
  owner to postgres;
alter function public.get_client_activity_timeline(uuid, uuid, integer, integer)
  owner to postgres;

revoke all on function
  public.client_activity_opaque_key(uuid, uuid, text, uuid),
  public.client_activity_actor_category(uuid, uuid)
from public, anon, authenticated, service_role;
revoke all on function public.get_client_activity_timeline(
  uuid, uuid, integer, integer
) from public, anon, service_role;
grant execute on function public.get_client_activity_timeline(
  uuid, uuid, integer, integer
) to authenticated;

comment on function public.get_client_activity_timeline(
  uuid, uuid, integer, integer
) is
  'Bounded Client-local activity projection over accepted immutable evidence; omits raw identifiers, payloads, operation evidence, unsupported domains, and unauthorized source families.';

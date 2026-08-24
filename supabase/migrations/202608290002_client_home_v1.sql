-- Client Home V1 is a direct Client Owner/Administrator projection. It exposes
-- bounded, plain-language evidence and never reuses provider-facing read models.

create function public.client_home_safe_label(
  p_value text, p_fallback text, p_maximum integer default 160
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select case
    when p_value is not null
      and p_value = pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'))
      and pg_catalog.char_length(p_value) between 1 and p_maximum
      and p_value !~ '[<>[:cntrl:]]'
      and p_value !~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
      and p_value !~* '(organization_id|membership_id|relationship_id|assignment_id|operation_id|storage/)'
      and p_value !~* '(password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)[[:space:]]*[:=]'
    then p_value else p_fallback end
$$;

create function public.resolve_client_home_actor(p_org_id uuid)
returns table(actor_user_id uuid, actor_membership_id uuid)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_HOME_INVALID_INPUT';
  end if;

  return query
  select profile.id, membership.id
  from public.profiles as profile
  join public.organization_memberships as membership
    on membership.user_id = profile.id
    and membership.organization_id = profile.active_organization_id
    and membership.status = 'active'
    and membership.role in ('owner', 'administrator')
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_organization_id = p_org_id
    and profile.active_managed_service_assignment_id is null
  for share of profile, membership, organization;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.get_client_home(p_org_id uuid, p_limit integer default 40)
returns table(
  section_code text,
  reason_code text,
  client_name text,
  service_name text,
  headline_text text,
  detail_text text,
  relevant_on date,
  operator_summary_text text,
  operator_priorities_text text,
  organization_timezone text,
  evaluated_source_count integer,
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
  v_timezone text;
  v_timezone_confirmed boolean;
  v_local_today date;
  v_count integer;
begin
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception using errcode = '22023', message = 'CLIENT_HOME_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_client_home_actor(p_org_id);
  select organization.timezone, organization.timezone_confirmed
  into v_timezone, v_timezone_confirmed
  from public.organizations as organization
  where organization.id = p_org_id;

  if v_timezone_confirmed and v_timezone is not null then
    begin
      v_local_today := pg_catalog.statement_timestamp() at time zone v_timezone;
    exception when invalid_parameter_value then
      v_local_today := null;
    end;
  end if;

  drop table if exists pg_temp.client_home_candidates;
  create temporary table client_home_candidates on commit drop as
  with authorized_service as (
    select distinct relationship.client_organization_id
    from public.managed_service_relationships as relationship
    join public.managed_service_operator_assignments as assignment
      on assignment.relationship_id = relationship.id
      and assignment.provider_organization_id = relationship.provider_organization_id
      and assignment.client_organization_id = relationship.client_organization_id
      and assignment.status = 'active'
      and 'service_delivery' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations as provider
      on provider.id = relationship.provider_organization_id and provider.status = 'active'
    join public.organization_memberships as provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = relationship.provider_organization_id
      and provider_membership.user_id = assignment.operator_user_id
      and provider_membership.status = 'active'
    join public.organization_memberships as execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = relationship.client_organization_id
      and execution_membership.user_id = assignment.operator_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    where relationship.client_organization_id = p_org_id
      and relationship.status = 'active'
      and 'service_delivery' = any(relationship.scopes)
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role
      )
  ), authorized_requests as (
    select distinct relationship.client_organization_id
    from public.managed_service_relationships as relationship
    join public.managed_service_operator_assignments as assignment
      on assignment.relationship_id = relationship.id
      and assignment.provider_organization_id = relationship.provider_organization_id
      and assignment.client_organization_id = relationship.client_organization_id
      and assignment.status = 'active'
      and 'client_requests' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations as provider
      on provider.id = relationship.provider_organization_id and provider.status = 'active'
    join public.organization_memberships as provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = relationship.provider_organization_id
      and provider_membership.user_id = assignment.operator_user_id
      and provider_membership.status = 'active'
    join public.organization_memberships as execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = relationship.client_organization_id
      and execution_membership.user_id = assignment.operator_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    where relationship.client_organization_id = p_org_id
      and relationship.status = 'active'
      and 'client_requests' = any(relationship.scopes)
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role
      )
  ), candidates as (
    select 1 as section_rank, request.requested_at as sort_at,
      request.id as stable_id, 'needs_attention'::text as section_code,
      'client_request_waiting'::text as reason_code,
      public.client_home_safe_label(client.name, 'Your business') as client_name,
      null::text as service_name,
      case when request.sensitivity = 'restricted'
        then 'A private Client Request needs your attention.'
        else public.client_home_safe_label(
          request.title, 'A Client Request needs your attention.', 200
        ) end as headline_text,
      'Please respond through the agreed Client Request channel.'::text as detail_text,
      request.due_on as relevant_on, null::text as operator_summary_text,
      null::text as operator_priorities_text
    from public.client_requests as request
    join public.clients as client on client.organization_id = request.organization_id
      and client.id = request.client_id
    where request.organization_id = p_org_id and request.state = 'requested'

    union all
    select 2, occurrence.scheduled_on::timestamptz, occurrence.id,
      'provider_work', 'scheduled_service',
      public.client_home_safe_label(client.name, 'Your business'),
      public.client_home_safe_label(definition.name, 'Client Service'),
      'A scheduled Service commitment is coming up.',
      'The 304 team has an active Service Delivery assignment for this work.',
      occurrence.scheduled_on, null, null
    from public.service_obligation_occurrences as occurrence
    join public.client_services as service
      on service.organization_id = occurrence.organization_id
      and service.id = occurrence.client_service_id
    join public.clients as client on client.organization_id = service.organization_id
      and client.id = service.client_id
    join public.service_definitions as definition
      on definition.organization_id = service.organization_id
      and definition.id = service.service_definition_id
    where occurrence.organization_id = p_org_id and occurrence.status = 'open'
      and v_local_today is not null
      and occurrence.scheduled_on between v_local_today and v_local_today + 30
      and exists (select 1 from authorized_service)

    union all
    select 2, request.received_at, request.id, 'provider_work', 'response_under_review',
      public.client_home_safe_label(client.name, 'Your business'), null,
      'Your response is ready for 304 review.',
      'The 304 team has an active Client Request assignment for this work.',
      null, null, null
    from public.client_requests as request
    join public.clients as client on client.organization_id = request.organization_id
      and client.id = request.client_id
    where request.organization_id = p_org_id and request.state = 'received'
      and exists (select 1 from authorized_requests)

    union all
    select 3, occurrence.satisfied_at, occurrence.id,
      'recently_completed', 'service_completed',
      public.client_home_safe_label(client.name, 'Your business'),
      public.client_home_safe_label(definition.name, 'Client Service'),
      'A scheduled Service commitment was completed.',
      'Completion is backed by accepted Service Delivery evidence.',
      (occurrence.satisfied_at at time zone v_timezone)::date, null, null
    from public.service_obligation_occurrences as occurrence
    join public.service_occurrence_resolution_evidence as evidence
      on evidence.organization_id = occurrence.organization_id
      and evidence.occurrence_id = occurrence.id
      and evidence.resolution_type = 'manual_completion'
    join public.client_services as service
      on service.organization_id = occurrence.organization_id
      and service.id = occurrence.client_service_id
    join public.clients as client on client.organization_id = service.organization_id
      and client.id = service.client_id
    join public.service_definitions as definition
      on definition.organization_id = service.organization_id
      and definition.id = service.service_definition_id
    where occurrence.organization_id = p_org_id and occurrence.status = 'satisfied'
      and v_local_today is not null
      and (occurrence.satisfied_at at time zone v_timezone)::date >= v_local_today - 6

    union all
    select 3, request.resolved_at, request.id,
      'recently_completed', 'request_completed',
      public.client_home_safe_label(client.name, 'Your business'), null,
      'A Client Request was completed.',
      'The accepted Client Request record is resolved.',
      (request.resolved_at at time zone v_timezone)::date, null, null
    from public.client_requests as request
    join public.clients as client on client.organization_id = request.organization_id
      and client.id = request.client_id
    where request.organization_id = p_org_id and request.state = 'resolved'
      and v_local_today is not null and request.resolved_at is not null
      and (request.resolved_at at time zone v_timezone)::date >= v_local_today - 6

    union all
    select 0, latest.finalized_at, latest.id,
      'latest_report', 'finalized_service_report',
      public.client_home_safe_label(latest.client_name, 'Your business'),
      public.client_home_safe_label(latest.service_name, 'Client Service'),
      'Your latest finalized Service report is ready.',
      'This is an immutable finalized report snapshot.', latest.window_end,
      latest.operator_summary_text, latest.operator_priorities_text
    from (
      select snapshot.*
      from public.client_service_report_snapshots as snapshot
      join public.client_service_reports as report
        on report.organization_id = snapshot.organization_id
        and report.id = snapshot.report_id
        and report.revision = snapshot.report_revision
      where snapshot.organization_id = p_org_id
      order by snapshot.finalized_at desc, snapshot.id desc
      limit 1
    ) as latest
  )
  select * from candidates;

  select pg_catalog.count(*)::integer into v_count from client_home_candidates;
  return query
  select candidate.section_code, candidate.reason_code,
    candidate.client_name, candidate.service_name, candidate.headline_text,
    candidate.detail_text, candidate.relevant_on,
    candidate.operator_summary_text, candidate.operator_priorities_text,
    case when v_local_today is null then null else v_timezone end,
    v_count, v_count > p_limit,
    v_local_today is not null and v_count <= p_limit
  from client_home_candidates as candidate
  order by candidate.section_rank, candidate.sort_at desc nulls last,
    candidate.stable_id desc
  limit p_limit;

  if v_count = 0 then
    return query select null::text, null::text, null::text, null::text,
      null::text, null::text, null::date, null::text, null::text,
      case when v_local_today is null then null else v_timezone end,
      0, false, v_local_today is not null;
  end if;
end
$$;

alter function public.client_home_safe_label(text, text, integer) owner to postgres;
alter function public.resolve_client_home_actor(uuid) owner to postgres;
alter function public.get_client_home(uuid, integer) owner to postgres;

revoke all on function public.client_home_safe_label(text, text, integer),
  public.resolve_client_home_actor(uuid) from public, anon, authenticated, service_role;
revoke all on function public.get_client_home(uuid, integer)
  from public, anon, service_role;
grant execute on function public.get_client_home(uuid, integer) to authenticated;

comment on function public.get_client_home(uuid, integer) is
  'Bounded direct Client Owner/Administrator home projection with finalized-only reports and explicit completeness.';

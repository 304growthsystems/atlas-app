drop function public.get_client_home(uuid, integer);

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
  destination_kind text,
  destination_key text,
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
      'Please respond in Atlas so 304 can continue.'::text as detail_text,
      request.due_on as relevant_on, null::text as operator_summary_text,
      null::text as operator_priorities_text,
      'client_request'::text as destination_kind,
      public.client_request_key(v_actor.actor_user_id, request.id, p_org_id)
        as destination_key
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
      occurrence.scheduled_on, null, null, null, null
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
      '304 owns the next review step. You can still open the Request history.',
      null, null, null, 'client_request',
      public.client_request_key(v_actor.actor_user_id, request.id, p_org_id)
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
      (occurrence.satisfied_at at time zone v_timezone)::date, null, null, null, null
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
      (request.resolved_at at time zone v_timezone)::date, null, null,
      'client_request',
      public.client_request_key(v_actor.actor_user_id, request.id, p_org_id)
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
      latest.operator_summary_text, latest.operator_priorities_text,
      'service_report',
      public.client_service_report_snapshot_key(
        v_actor.actor_user_id, latest.id, p_org_id
      )
    from (
      select snapshot.*
      from public.client_service_report_snapshots as snapshot
      join public.client_service_reports as report
        on report.organization_id = snapshot.organization_id
        and report.id = snapshot.report_id
        and report.revision = snapshot.report_revision
      where snapshot.organization_id = p_org_id
        and exists (
          select 1 from public.organization_client_operations_entitlements as entitlement
          where entitlement.organization_id = p_org_id and entitlement.enabled
        )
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
    candidate.destination_kind, candidate.destination_key,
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
      null::text, null::text,
      case when v_local_today is null then null else v_timezone end,
      0, false, v_local_today is not null;
  end if;
end
$$;

alter function public.get_client_home(uuid, integer) owner to postgres;
revoke all on function public.get_client_home(uuid, integer)
from public, anon, service_role;
grant execute on function public.get_client_home(uuid, integer) to authenticated;

comment on function public.get_client_home(uuid, integer) is
  'Returns direct Client Home evidence with actor-bound Request and finalized-report destinations.';

create function public.get_finalized_client_service_report_focus(
  p_org_id uuid, p_snapshot_key text
)
returns table(
  report_key text, report_snapshot_key text, supersedes_snapshot_key text,
  client_service_key text, report_revision bigint, is_current boolean,
  window_start date, window_end date, organization_timezone text,
  client_name text, service_code text, service_name text, service_status text,
  playbook_version integer, playbook_applied_on date,
  request_lineage_available boolean,
  expected_occurrence_count integer, satisfied_occurrence_count integer,
  waived_occurrence_count integer, open_occurrence_count integer,
  overdue_occurrence_count integer, on_time_satisfied_count integer,
  standard_request_count integer, requested_request_count integer,
  received_request_count integer, resolved_request_count integer,
  canceled_request_count integer, priority_code text, summary_text text,
  operator_summary_text text, operator_priorities_text text,
  finalized_at timestamptz, evaluated_report_count integer,
  is_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  if p_snapshot_key is null or p_snapshot_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into v_actor
  from public.resolve_client_service_reporting_actor(p_org_id, false);

  return query
  select public.client_service_report_key(
      v_actor.actor_user_id, report.id, p_org_id
    ),
    p_snapshot_key,
    case when snapshot.supersedes_snapshot_id is null then null else
      public.client_service_report_snapshot_key(
        v_actor.actor_user_id, snapshot.supersedes_snapshot_id, p_org_id
      ) end,
    public.client_service_reporting_key(
      v_actor.actor_user_id, snapshot.client_service_id, p_org_id
    ),
    snapshot.report_revision, snapshot.report_revision = report.revision,
    snapshot.window_start, snapshot.window_end, snapshot.organization_timezone,
    snapshot.client_name, snapshot.service_code, snapshot.service_name,
    snapshot.service_status, snapshot.playbook_version,
    snapshot.playbook_applied_on, snapshot.request_lineage_available,
    snapshot.expected_occurrence_count, snapshot.satisfied_occurrence_count,
    snapshot.waived_occurrence_count, snapshot.open_occurrence_count,
    snapshot.overdue_occurrence_count, snapshot.on_time_satisfied_count,
    snapshot.standard_request_count, snapshot.requested_request_count,
    snapshot.received_request_count, snapshot.resolved_request_count,
    snapshot.canceled_request_count, snapshot.priority_code,
    snapshot.summary_text, snapshot.operator_summary_text,
    snapshot.operator_priorities_text, snapshot.finalized_at,
    1, false, true
  from public.client_service_report_snapshots as snapshot
  join public.client_service_reports as report
    on report.organization_id = snapshot.organization_id
    and report.id = snapshot.report_id
  where snapshot.organization_id = p_org_id
    and public.client_service_report_snapshot_key(
      v_actor.actor_user_id, snapshot.id, p_org_id
    ) = p_snapshot_key;
end
$$;

alter function public.get_finalized_client_service_report_focus(uuid, text)
owner to postgres;
revoke all on function public.get_finalized_client_service_report_focus(uuid, text)
from public, anon, service_role;
grant execute on function public.get_finalized_client_service_report_focus(uuid, text)
to authenticated;

comment on function public.get_finalized_client_service_report_focus(uuid, text) is
  'Resolves one immutable finalized report snapshot through a current-actor opaque key.';

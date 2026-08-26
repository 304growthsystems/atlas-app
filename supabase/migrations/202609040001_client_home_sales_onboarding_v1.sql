-- Client Home Sales and Onboarding V1 extends the direct Client projection with
-- bounded aggregates and exact Won-sale lineage. It never exposes provider-private
-- Sales records, commercial values, or internal identifiers.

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
  evaluation_complete boolean,
  sales_evaluation_state text,
  onboarding_evaluation_state text,
  request_evaluation_state text,
  delivery_evaluation_state text,
  report_evaluation_state text
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_timezone text;
  v_local_today date;
  v_count integer;
  v_sales_applicable boolean;
  v_service_applicable boolean;
  v_request_provider_applicable boolean;
  v_report_applicable boolean;
  v_sales_state text;
  v_onboarding_state text;
  v_request_state text;
  v_delivery_state text;
  v_report_state text;
begin
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception using errcode = '22023', message = 'CLIENT_HOME_INVALID_INPUT';
  end if;

  select * into v_actor from public.resolve_client_home_actor(p_org_id);
  select organization.timezone,
    case when organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names as timezone_name
      where timezone_name.name = organization.timezone
    ) then pg_catalog.timezone(
      organization.timezone, pg_catalog.statement_timestamp()
    )::date end
  into v_timezone, v_local_today
  from public.organizations as organization
  where organization.id = p_org_id;

  select exists (
    select 1
    from public.managed_service_relationships as relationship
    join public.managed_service_operator_assignments as assignment
      on assignment.relationship_id = relationship.id
      and assignment.provider_organization_id = relationship.provider_organization_id
      and assignment.client_organization_id = relationship.client_organization_id
      and assignment.status = 'active'
      and 'sales' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations as provider
      on provider.id = relationship.provider_organization_id
      and provider.status = 'active'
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
      and 'sales' = any(relationship.scopes)
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role
      )
  ), exists (
    select 1
    from public.managed_service_relationships as relationship
    join public.managed_service_operator_assignments as assignment
      on assignment.relationship_id = relationship.id
      and assignment.provider_organization_id = relationship.provider_organization_id
      and assignment.client_organization_id = relationship.client_organization_id
      and assignment.status = 'active'
      and 'service_delivery' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations as provider
      on provider.id = relationship.provider_organization_id
      and provider.status = 'active'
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
  ), exists (
    select 1
    from public.managed_service_relationships as relationship
    join public.managed_service_operator_assignments as assignment
      on assignment.relationship_id = relationship.id
      and assignment.provider_organization_id = relationship.provider_organization_id
      and assignment.client_organization_id = relationship.client_organization_id
      and assignment.status = 'active'
      and 'client_requests' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations as provider
      on provider.id = relationship.provider_organization_id
      and provider.status = 'active'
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
  ), exists (
    select 1
    from public.organization_client_operations_entitlements as entitlement
    where entitlement.organization_id = p_org_id and entitlement.enabled
  )
  into v_sales_applicable, v_service_applicable,
    v_request_provider_applicable, v_report_applicable;

  v_sales_state := case
    when not v_sales_applicable then 'non_applicable'
    when v_local_today is null then 'unavailable'
    else 'complete' end;
  v_onboarding_state := case
    when not v_sales_applicable and not v_service_applicable then 'non_applicable'
    when v_local_today is null then 'unavailable'
    when not v_sales_applicable or not v_service_applicable then 'incomplete'
    else 'complete' end;
  v_request_state := case when v_local_today is null then 'unavailable' else 'complete' end;
  v_delivery_state := case
    when not v_service_applicable then 'non_applicable'
    when v_local_today is null then 'unavailable'
    else 'complete' end;
  v_report_state := case when v_report_applicable then 'complete' else 'non_applicable' end;

  drop table if exists pg_temp.client_home_candidates;
  create temporary table client_home_candidates on commit drop as
  with sales_counts as (
    select
      pg_catalog.count(*) filter (
        where pg_catalog.timezone(v_timezone, lead.created_at)::date
          >= v_local_today - 29
      )::integer as new_leads,
      pg_catalog.count(*) filter (
        where lead.stage in ('follow_up', 'qualified')
      )::integer as followed_leads,
      pg_catalog.max(lead.created_at) as latest_lead_at
    from public.managed_leads as lead
    where v_sales_state = 'complete' and lead.organization_id = p_org_id
  ), opportunity_counts as (
    select
      pg_catalog.count(*) filter (
        where opportunity.stage in ('new', 'qualified', 'proposal', 'decision')
      )::integer as open_opportunities,
      pg_catalog.max(opportunity.updated_at) filter (
        where opportunity.stage in ('new', 'qualified', 'proposal', 'decision')
      ) as latest_opportunity_at
    from public.general_sales_opportunities as opportunity
    where v_sales_state = 'complete' and opportunity.organization_id = p_org_id
  ), terminal_opportunity_counts as (
    select
      pg_catalog.count(distinct event.opportunity_id) filter (
        where event.resulting_stage = 'won'
      )::integer as won_opportunities,
      pg_catalog.count(distinct event.opportunity_id) filter (
        where event.resulting_stage = 'lost'
      )::integer as lost_opportunities,
      pg_catalog.max(event.occurred_at) as latest_terminal_at
    from public.general_sales_opportunity_events as event
    where v_sales_state = 'complete' and event.organization_id = p_org_id
      and event.resulting_stage in ('won', 'lost')
      and pg_catalog.timezone(v_timezone, event.occurred_at)::date
        >= v_local_today - 29
  ), candidates as (
    select 1 as section_rank, request.requested_at as sort_at,
      request.id::text as stable_key, 'needs_attention'::text as section_code,
      'client_request_waiting'::text as reason_code,
      public.client_home_safe_label(client.name, 'Your business') as client_name,
      null::text as service_name,
      case when request.sensitivity = 'restricted'
        then 'A private Client Request needs your attention.'
        else public.client_home_safe_label(
          request.title, 'A Client Request needs your attention.', 200
        ) end as headline_text,
      case when request.source_system = 'atlas.playbook'
        then 'Complete this onboarding Request in Atlas so 304 can continue setting up your Service.'
        else 'Please respond in Atlas so 304 can continue.' end as detail_text,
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
    select 2, occurrence.scheduled_on::timestamptz, occurrence.id::text,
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
      and v_delivery_state = 'complete'
      and occurrence.scheduled_on between v_local_today and v_local_today + 30

    union all
    select 2, request.received_at, request.id::text,
      'provider_work', 'response_under_review',
      public.client_home_safe_label(client.name, 'Your business'), null,
      'Your response is ready for 304 review.',
      '304 owns the next review step. You can still open the Request history.',
      null, null, null, 'client_request',
      public.client_request_key(v_actor.actor_user_id, request.id, p_org_id)
    from public.client_requests as request
    join public.clients as client on client.organization_id = request.organization_id
      and client.id = request.client_id
    where request.organization_id = p_org_id and request.state = 'received'
      and v_request_provider_applicable

    union all
    select 3, sales.latest_lead_at, 'new_leads', 'new_business',
      'new_lead_received', public.client_home_safe_label(
        (select organization.name from public.organizations as organization
          where organization.id = p_org_id), 'Your organization'
      ), null, 'New Lead activity',
      pg_catalog.format('304 received %s new %s in the last 30 days.',
        sales.new_leads, case when sales.new_leads = 1 then 'Lead' else 'Leads' end),
      null, null, null, null, null
    from sales_counts as sales where sales.new_leads > 0

    union all
    select 3, sales.latest_lead_at, 'followed_leads', 'new_business',
      'lead_follow_up', public.client_home_safe_label(
        (select organization.name from public.organizations as organization
          where organization.id = p_org_id), 'Your organization'
      ), null, 'Lead follow-up is underway',
      pg_catalog.format('304 is following up with %s new %s.',
        sales.followed_leads, case when sales.followed_leads = 1 then 'Lead' else 'Leads' end),
      null, null, null, null, null
    from sales_counts as sales where sales.followed_leads > 0

    union all
    select 3, opportunity.latest_opportunity_at, 'open_opportunities', 'new_business',
      'open_opportunity', public.client_home_safe_label(
        (select organization.name from public.organizations as organization
          where organization.id = p_org_id), 'Your organization'
      ), null, 'New business opportunities are open',
      pg_catalog.format('%s General %s currently in progress.',
        opportunity.open_opportunities,
        case when opportunity.open_opportunities = 1 then 'Opportunity is' else 'Opportunities are' end),
      null, null, null, null, null
    from opportunity_counts as opportunity where opportunity.open_opportunities > 0

    union all
    select 3, terminal.latest_terminal_at, 'won_opportunities', 'new_business',
      'won_opportunity', public.client_home_safe_label(
        (select organization.name from public.organizations as organization
          where organization.id = p_org_id), 'Your organization'
      ), null, 'New business was recently won',
      pg_catalog.format('%s %s reached WON in the last 30 days.',
        terminal.won_opportunities,
        case when terminal.won_opportunities = 1 then 'Opportunity' else 'Opportunities' end),
      null, null, null, null, null
    from terminal_opportunity_counts as terminal where terminal.won_opportunities > 0

    union all
    select 3, terminal.latest_terminal_at, 'lost_opportunities', 'new_business',
      'lost_opportunity', public.client_home_safe_label(
        (select organization.name from public.organizations as organization
          where organization.id = p_org_id), 'Your organization'
      ), null, 'A recent opportunity did not move forward',
      pg_catalog.format('%s %s reached LOST in the last 30 days.',
        terminal.lost_opportunities,
        case when terminal.lost_opportunities = 1 then 'Opportunity' else 'Opportunities' end),
      null, null, null, null, null
    from terminal_opportunity_counts as terminal where terminal.lost_opportunities > 0

    union all
    select 4, linkage.created_at, linkage.id::text, 'new_services',
      'onboarding_awaiting_setup',
      public.client_home_safe_label(client.name, 'Your business'), null,
      'A new Service sale is awaiting setup.',
      '304 is confirming which Services should be prepared.',
      (linkage.created_at at time zone v_timezone)::date, null, null, null, null
    from public.general_sales_won_client_linkages as linkage
    join public.clients as client on client.organization_id = linkage.organization_id
      and client.id = linkage.client_id
    left join public.won_sale_onboarding_decisions as decision
      on decision.organization_id = linkage.organization_id
      and decision.opportunity_id = linkage.opportunity_id
    where linkage.organization_id = p_org_id and decision.id is null
      and v_onboarding_state = 'complete'

    union all
    select 4, selected.confirmed_at, selected.decision_id::text || selected.service_definition_id::text,
      'new_services', 'service_setup',
      public.client_home_safe_label(client.name, 'Your business'),
      public.client_home_safe_label(selected.service_name_snapshot, 'New Service'),
      'Sold Service confirmed', '304 is preparing your new Service.',
      (selected.confirmed_at at time zone v_timezone)::date, null, null, null, null
    from public.won_sale_onboarding_decision_services as selected
    join public.clients as client on client.organization_id = selected.organization_id
      and client.id = selected.client_id
    left join public.won_sale_service_handoffs as handoff
      on handoff.organization_id = selected.organization_id
      and handoff.decision_id = selected.decision_id
      and handoff.service_definition_id = selected.service_definition_id
    left join public.won_sale_existing_service_links as existing_link
      on existing_link.organization_id = selected.organization_id
      and existing_link.decision_id = selected.decision_id
      and existing_link.service_definition_id = selected.service_definition_id
    where selected.organization_id = p_org_id and handoff.id is null
      and existing_link.id is null and v_onboarding_state = 'complete'

    union all
    select 4, coalesce(handoff.completed_at, existing_link.linked_at),
      selected.decision_id::text || selected.service_definition_id::text,
      'new_services', 'service_activated',
      public.client_home_safe_label(client.name, 'Your business'),
      public.client_home_safe_label(selected.service_name_snapshot, 'New Service'),
      public.client_home_safe_label(
        selected.service_name_snapshot || ' is now active.', 'Your new Service is now active.', 220
      ), case when exists (
        select 1 from public.service_obligation_occurrences as occurrence
        where occurrence.organization_id = selected.organization_id
          and occurrence.client_service_id = coalesce(
            handoff.client_service_id, existing_link.client_service_id
          )
      ) then 'First delivery work has begun.'
      else '304 completed the accepted Service setup.' end,
      (coalesce(handoff.completed_at, existing_link.linked_at) at time zone v_timezone)::date,
      null, null, null, null
    from public.won_sale_onboarding_decision_services as selected
    join public.clients as client on client.organization_id = selected.organization_id
      and client.id = selected.client_id
    left join public.won_sale_service_handoffs as handoff
      on handoff.organization_id = selected.organization_id
      and handoff.decision_id = selected.decision_id
      and handoff.service_definition_id = selected.service_definition_id
    left join public.won_sale_existing_service_links as existing_link
      on existing_link.organization_id = selected.organization_id
      and existing_link.decision_id = selected.decision_id
      and existing_link.service_definition_id = selected.service_definition_id
    where selected.organization_id = p_org_id
      and (handoff.id is not null or existing_link.id is not null)
      and v_onboarding_state = 'complete'

    union all
    select 5, occurrence.satisfied_at, occurrence.id::text,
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
    select 5, request.resolved_at, request.id::text,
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
    select 6, latest.finalized_at, latest.id::text,
      'latest_report', 'finalized_service_report',
      public.client_home_safe_label(latest.client_name, 'Your business'),
      public.client_home_safe_label(latest.service_name, 'Client Service'),
      'Your latest finalized Service report is ready.',
      'This is an immutable finalized report snapshot.', latest.window_end,
      latest.operator_summary_text, latest.operator_priorities_text,
      'service_report', public.client_service_report_snapshot_key(
        v_actor.actor_user_id, latest.id, p_org_id
      )
    from (
      select snapshot.*
      from public.client_service_report_snapshots as snapshot
      join public.client_service_reports as report
        on report.organization_id = snapshot.organization_id
        and report.id = snapshot.report_id
        and report.revision = snapshot.report_revision
      where snapshot.organization_id = p_org_id and v_report_applicable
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
    v_count <= p_limit and v_sales_state in ('complete', 'non_applicable')
      and v_onboarding_state in ('complete', 'non_applicable')
      and v_request_state = 'complete'
      and v_delivery_state in ('complete', 'non_applicable')
      and v_report_state in ('complete', 'non_applicable'),
    case when v_count > p_limit and v_sales_state = 'complete'
      then 'truncated' else v_sales_state end,
    case when v_count > p_limit and v_onboarding_state = 'complete'
      then 'truncated' else v_onboarding_state end,
    case when v_count > p_limit and v_request_state = 'complete'
      then 'truncated' else v_request_state end,
    case when v_count > p_limit and v_delivery_state = 'complete'
      then 'truncated' else v_delivery_state end,
    case when v_count > p_limit and v_report_state = 'complete'
      then 'truncated' else v_report_state end
  from client_home_candidates as candidate
  order by candidate.section_rank, candidate.sort_at desc nulls last,
    candidate.stable_key desc
  limit p_limit;

  if v_count = 0 then
    return query select null::text, null::text, null::text, null::text,
      null::text, null::text, null::date, null::text, null::text,
      null::text, null::text,
      case when v_local_today is null then null else v_timezone end,
      0, false,
      v_sales_state in ('complete', 'non_applicable')
        and v_onboarding_state in ('complete', 'non_applicable')
        and v_request_state = 'complete'
        and v_delivery_state in ('complete', 'non_applicable')
        and v_report_state in ('complete', 'non_applicable'),
      v_sales_state, v_onboarding_state, v_request_state,
      v_delivery_state, v_report_state;
  end if;
end
$$;

alter function public.get_client_home(uuid, integer) owner to postgres;
revoke all on function public.get_client_home(uuid, integer)
from public, anon, service_role;
grant execute on function public.get_client_home(uuid, integer) to authenticated;

comment on function public.get_client_home(uuid, integer) is
  'Returns direct Client Home delivery, Sales, onboarding, Request, and finalized-report evidence with explicit source completeness and actor-bound destinations.';

-- Client Service Report Sales Evidence V1 adds bounded, Client-linked Sales and
-- Won-Sale onboarding evidence to immutable report snapshots. It deliberately
-- excludes prices, revenue, ROI, attribution, provider actor lineage, notes,
-- duplicate-candidate details, and every raw identifier from public DTOs.

alter table public.client_service_report_snapshots
  add column sales_source_applicable boolean not null default false,
  add column sales_source_complete boolean not null default true,
  add column lead_received_count integer,
  add column first_contact_completed_count integer,
  add column awaiting_first_contact_count integer,
  add column overdue_first_contact_count integer,
  add column follow_up_completed_count integer,
  add column overdue_follow_up_count integer,
  add column lead_qualified_count integer,
  add column lead_disqualified_count integer,
  add column lead_converted_count integer,
  add column opportunity_created_count integer,
  add column opportunity_open_count integer,
  add column opportunity_won_count integer,
  add column opportunity_lost_count integer,
  add column opportunity_overdue_next_action_count integer,
  add column opportunity_stage_distribution jsonb,
  add column onboarding_source_applicable boolean not null default false,
  add column onboarding_source_complete boolean not null default true,
  add column onboarding_decision_required_count integer,
  add column no_onboarding_decision_count integer,
  add column sold_service_confirmed_count integer,
  add column service_handoff_pending_count integer,
  add column service_handoff_completed_count integer,
  add column existing_service_linked_count integer;

alter table public.client_service_report_snapshots
  add constraint client_service_report_snapshots_sales_evidence_check check (
    (not sales_source_applicable and sales_source_complete
      and lead_received_count is null
      and first_contact_completed_count is null
      and awaiting_first_contact_count is null
      and overdue_first_contact_count is null
      and follow_up_completed_count is null
      and overdue_follow_up_count is null
      and lead_qualified_count is null
      and lead_disqualified_count is null
      and lead_converted_count is null
      and opportunity_created_count is null
      and opportunity_open_count is null
      and opportunity_won_count is null
      and opportunity_lost_count is null
      and opportunity_overdue_next_action_count is null
      and opportunity_stage_distribution is null)
    or (sales_source_applicable and not sales_source_complete
      and lead_received_count is null
      and first_contact_completed_count is null
      and awaiting_first_contact_count is null
      and overdue_first_contact_count is null
      and follow_up_completed_count is null
      and overdue_follow_up_count is null
      and lead_qualified_count is null
      and lead_disqualified_count is null
      and lead_converted_count is null
      and opportunity_created_count is null
      and opportunity_open_count is null
      and opportunity_won_count is null
      and opportunity_lost_count is null
      and opportunity_overdue_next_action_count is null
      and opportunity_stage_distribution is null)
    or (sales_source_applicable and sales_source_complete
      and lead_received_count >= 0
      and first_contact_completed_count >= 0
      and awaiting_first_contact_count >= 0
      and overdue_first_contact_count >= 0
      and follow_up_completed_count >= 0
      and overdue_follow_up_count >= 0
      and lead_qualified_count >= 0
      and lead_disqualified_count >= 0
      and lead_converted_count >= 0
      and opportunity_created_count >= 0
      and opportunity_open_count >= 0
      and opportunity_won_count >= 0
      and opportunity_lost_count >= 0
      and opportunity_overdue_next_action_count >= 0
      and pg_catalog.jsonb_typeof(opportunity_stage_distribution) = 'object'
      and opportunity_stage_distribution ?& array[
        'new', 'qualified', 'proposal', 'decision', 'won', 'lost'
      ]
      and opportunity_stage_distribution - array[
        'new', 'qualified', 'proposal', 'decision', 'won', 'lost'
      ] = '{}'::jsonb
      and pg_catalog.octet_length(opportunity_stage_distribution::text) <= 512
      and (opportunity_stage_distribution->>'new') ~ '^[0-9]+$'
      and (opportunity_stage_distribution->>'qualified') ~ '^[0-9]+$'
      and (opportunity_stage_distribution->>'proposal') ~ '^[0-9]+$'
      and (opportunity_stage_distribution->>'decision') ~ '^[0-9]+$'
      and (opportunity_stage_distribution->>'won') ~ '^[0-9]+$'
      and (opportunity_stage_distribution->>'lost') ~ '^[0-9]+$'
      and first_contact_completed_count + awaiting_first_contact_count
        = lead_received_count
      and overdue_first_contact_count <= awaiting_first_contact_count
      and overdue_follow_up_count <= lead_received_count
      and lead_qualified_count <= lead_received_count
      and lead_disqualified_count <= lead_received_count
      and lead_converted_count <= lead_received_count
      and opportunity_overdue_next_action_count <= opportunity_open_count
      and (opportunity_stage_distribution->>'new')::numeric
        + (opportunity_stage_distribution->>'qualified')::numeric
        + (opportunity_stage_distribution->>'proposal')::numeric
        + (opportunity_stage_distribution->>'decision')::numeric
        = opportunity_open_count
      and (opportunity_stage_distribution->>'won')::numeric
        = opportunity_won_count
      and (opportunity_stage_distribution->>'lost')::numeric
        = opportunity_lost_count
      and (opportunity_stage_distribution->>'new')::numeric
        + (opportunity_stage_distribution->>'qualified')::numeric
        + (opportunity_stage_distribution->>'proposal')::numeric
        + (opportunity_stage_distribution->>'decision')::numeric
        + (opportunity_stage_distribution->>'won')::numeric
        + (opportunity_stage_distribution->>'lost')::numeric
        = opportunity_created_count)
  ),
  add constraint client_service_report_snapshots_sales_applicability_check check (
    sales_source_applicable or sales_source_complete
  ),
  add constraint client_service_report_snapshots_onboarding_evidence_check check (
    (not onboarding_source_applicable and onboarding_source_complete
      and onboarding_decision_required_count is null
      and no_onboarding_decision_count is null
      and sold_service_confirmed_count is null
      and service_handoff_pending_count is null
      and service_handoff_completed_count is null
      and existing_service_linked_count is null)
    or (onboarding_source_applicable and not onboarding_source_complete
      and onboarding_decision_required_count is null
      and no_onboarding_decision_count is null
      and sold_service_confirmed_count is null
      and service_handoff_pending_count is null
      and service_handoff_completed_count is null
      and existing_service_linked_count is null)
    or (onboarding_source_applicable and onboarding_source_complete
      and onboarding_decision_required_count >= 0
      and no_onboarding_decision_count >= 0
      and sold_service_confirmed_count >= 0
      and service_handoff_pending_count >= 0
      and service_handoff_completed_count >= 0
      and existing_service_linked_count >= 0
      and service_handoff_pending_count + service_handoff_completed_count
        + existing_service_linked_count = sold_service_confirmed_count)
  ),
  add constraint client_service_report_snapshots_onboarding_applicability_check check (
    onboarding_source_applicable or onboarding_source_complete
  );

create index managed_lead_attempts_report_window_idx
  on public.managed_lead_contact_attempts(
    organization_id, managed_lead_id, attempted_at, id
  );
create index general_sales_opportunities_client_report_window_idx
  on public.general_sales_opportunities(
    organization_id, client_id, created_at, id
  ) where client_id is not null;
create index general_sales_won_linkages_client_report_window_idx
  on public.general_sales_won_client_linkages(
    organization_id, client_id, created_at, opportunity_id
  );

-- Preserve the accepted V1 Service/Request evaluator unchanged and wrap it.
alter function public.client_service_report_preview_internal(
  uuid, uuid, text, date, date, integer
) rename to client_service_report_preview_core_v1;

create function public.resolve_client_service_report_evidence_actor(
  p_org_id uuid, p_provider_required boolean default false
)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role,
  is_provider boolean,
  managed_assignment_id uuid,
  sales_source_applicable boolean,
  onboarding_source_applicable boolean,
  onboarding_source_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_user_id uuid := auth.uid();
  v_managed record;
  v_delivery_complete boolean;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;

  return query
  select profile.id, membership.id, membership.role, false, null::uuid,
    false, false, false
  from public.profiles as profile
  join public.organization_memberships as membership
    on membership.user_id = profile.id
    and membership.organization_id = profile.active_organization_id
    and membership.status = 'active'
    and membership.role in ('owner', 'administrator')
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = organization.id and entitlement.enabled
  where profile.id = v_user_id and profile.status = 'active'
    and profile.active_organization_id = p_org_id
    and profile.active_managed_service_assignment_id is null
  for share of profile, membership, organization, entitlement;
  if found then
    if p_provider_required then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
    return;
  end if;

  select * into v_managed
  from public.resolve_active_managed_service_context(p_org_id, 'reporting');
  if v_managed.effective_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson'
  )
    or not v_managed.assignment_scopes @> array[
      'reporting', 'client_core', 'client_requests'
    ]::public.managed_service_scope[]
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select 'service_delivery' = any(v_managed.assignment_scopes)
    and exists (
      select 1
      from public.organization_client_operations_entitlements as entitlement
      where entitlement.organization_id = p_org_id and entitlement.enabled
      for share of entitlement
    )
  into v_delivery_complete;

  return query select
    v_managed.actor_user_id,
    v_managed.execution_membership_id,
    v_managed.effective_role,
    true,
    v_managed.assignment_id,
    'sales' = any(v_managed.assignment_scopes),
    true,
    v_delivery_complete;
end
$$;

create or replace function public.get_client_service_reporting_options(
  p_org_id uuid, p_limit integer default 100
)
returns table(
  client_service_key text, client_name text, service_code text,
  service_name text, service_status text, current_report_revision bigint,
  evaluated_service_count integer, is_truncated boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_count integer;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;
  select * into v_actor
  from public.resolve_client_service_report_evidence_actor(p_org_id, true);
  select pg_catalog.count(*)::integer into v_count
  from public.client_services
  where organization_id = p_org_id and status <> 'draft';
  return query
  select public.client_service_reporting_key(
      v_actor.actor_user_id, service.id, p_org_id
    ),
    coalesce(public.command_center_safe_label(client.name), 'Client'),
    definition.code,
    coalesce(public.command_center_safe_label(definition.name), 'Client Service'),
    service.status, coalesce(report.revision, 0), v_count, v_count > p_limit
  from public.client_services as service
  join public.clients as client
    on client.organization_id = service.organization_id
    and client.id = service.client_id
  join public.service_definitions as definition
    on definition.organization_id = service.organization_id
    and definition.id = service.service_definition_id
  left join public.client_service_reports as report
    on report.organization_id = service.organization_id
    and report.client_service_id = service.id
  where service.organization_id = p_org_id and service.status <> 'draft'
  order by pg_catalog.lower(client.name) collate pg_catalog."C",
    pg_catalog.lower(definition.name) collate pg_catalog."C", service.id
  limit p_limit;
end
$$;

create function public.client_service_report_preview_internal(
  p_org_id uuid, p_actor_user_id uuid, p_client_service_key text,
  p_window_start date, p_window_end date, p_source_limit integer
)
returns table(
  client_service_id uuid, report_revision bigint,
  client_name text, service_code text, service_name text, service_status text,
  organization_timezone text, local_today date,
  playbook_version integer, playbook_applied_on date,
  request_lineage_available boolean,
  expected_occurrence_count integer, materialized_occurrence_count integer,
  missing_occurrence_count integer, unexpected_occurrence_count integer,
  satisfied_occurrence_count integer, waived_occurrence_count integer,
  open_occurrence_count integer, overdue_occurrence_count integer,
  on_time_satisfied_count integer,
  standard_request_count integer, requested_request_count integer,
  received_request_count integer, resolved_request_count integer,
  canceled_request_count integer,
  sales_source_applicable boolean, sales_source_complete boolean,
  lead_received_count integer, first_contact_completed_count integer,
  awaiting_first_contact_count integer, overdue_first_contact_count integer,
  follow_up_completed_count integer, overdue_follow_up_count integer,
  lead_qualified_count integer, lead_disqualified_count integer,
  lead_converted_count integer, opportunity_created_count integer,
  opportunity_open_count integer, opportunity_won_count integer,
  opportunity_lost_count integer,
  opportunity_overdue_next_action_count integer,
  opportunity_stage_distribution jsonb,
  onboarding_source_applicable boolean, onboarding_source_complete boolean,
  onboarding_decision_required_count integer,
  no_onboarding_decision_count integer,
  sold_service_confirmed_count integer,
  service_handoff_pending_count integer,
  service_handoff_completed_count integer,
  existing_service_linked_count integer,
  priority_code text, summary_text text, evaluated_source_count integer,
  is_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record;
  v_core record;
  v_client_id uuid;
  v_metrics record;
  v_sales_rows integer := 0;
  v_onboarding_rows integer := 0;
  v_sales_truncated boolean := false;
  v_onboarding_truncated boolean := false;
  v_total_truncated boolean := false;
  v_sales_complete boolean := false;
  v_onboarding_complete boolean := false;
  v_complete boolean := false;
begin
  select * into v_actor
  from public.resolve_client_service_report_evidence_actor(p_org_id, true);
  if v_actor.actor_user_id <> p_actor_user_id then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select * into v_core
  from public.client_service_report_preview_core_v1(
    p_org_id, p_actor_user_id, p_client_service_key,
    p_window_start, p_window_end, p_source_limit
  );
  select service.client_id into v_client_id
  from public.client_services as service
  where service.organization_id = p_org_id
    and service.id = v_core.client_service_id;
  if v_client_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if v_core.organization_timezone is not null then
    with attributed_leads as materialized (
      select lead.id, lead.created_at, lead.stage, lead.next_follow_up_on
      from public.managed_leads as lead
      where v_actor.sales_source_applicable
        and lead.organization_id = p_org_id
        and pg_catalog.timezone(
          v_core.organization_timezone, lead.created_at
        )::date between p_window_start and p_window_end
        and exists (
          select 1
          from public.general_sales_opportunities as opportunity
          join public.general_sales_won_client_linkages as linkage
            on linkage.organization_id = opportunity.organization_id
            and linkage.opportunity_id = opportunity.id
            and linkage.client_id = v_client_id
          where opportunity.organization_id = lead.organization_id
            and opportunity.source_managed_lead_id = lead.id
        )
      order by lead.id
      limit p_source_limit + 1
    ), lead_attempts as materialized (
      select attempt.id, attempt.managed_lead_id, attempt.resulting_stage,
        attempt.attempted_at
      from public.managed_lead_contact_attempts as attempt
      join attributed_leads as lead on lead.id = attempt.managed_lead_id
      where attempt.organization_id = p_org_id
        and pg_catalog.timezone(
          v_core.organization_timezone, attempt.attempted_at
        )::date between p_window_start and p_window_end
      order by attempt.attempted_at, attempt.id
      limit p_source_limit + 1
    ), lead_conversions as materialized (
      select conversion.managed_lead_id
      from public.managed_lead_conversion_events as conversion
      join attributed_leads as lead on lead.id = conversion.managed_lead_id
      where conversion.organization_id = p_org_id
        and pg_catalog.timezone(
          v_core.organization_timezone, conversion.occurred_at
        )::date between p_window_start and p_window_end
      order by conversion.occurred_at, conversion.id
      limit p_source_limit + 1
    ), client_opportunities as materialized (
      select opportunity.id, opportunity.stage, opportunity.next_action_due_at,
        opportunity.created_at
      from public.general_sales_opportunities as opportunity
      where v_actor.sales_source_applicable
        and opportunity.organization_id = p_org_id
        and opportunity.client_id = v_client_id
        and pg_catalog.timezone(
          v_core.organization_timezone, opportunity.created_at
        )::date between p_window_start and p_window_end
      order by opportunity.created_at, opportunity.id
      limit p_source_limit + 1
    ), won_linkages as materialized (
      select linkage.opportunity_id, linkage.created_at
      from public.general_sales_won_client_linkages as linkage
      where v_actor.onboarding_source_complete
        and linkage.organization_id = p_org_id
        and linkage.client_id = v_client_id
        and pg_catalog.timezone(
          v_core.organization_timezone, linkage.created_at
        )::date <= p_window_end
      order by linkage.created_at, linkage.id
      limit p_source_limit + 1
    ), onboarding_decisions as materialized (
      select decision.id, decision.opportunity_id, decision.outcome,
        decision.recorded_at
      from public.won_sale_onboarding_decisions as decision
      join won_linkages as linkage
        on linkage.opportunity_id = decision.opportunity_id
      where decision.organization_id = p_org_id
        and decision.client_id = v_client_id
        and pg_catalog.timezone(
          v_core.organization_timezone, decision.recorded_at
        )::date <= p_window_end
      order by decision.recorded_at, decision.id
      limit p_source_limit + 1
    ), confirmed_services as materialized (
      select selected.decision_id, selected.opportunity_id,
        selected.service_definition_id, selected.confirmed_at
      from public.won_sale_onboarding_decision_services as selected
      join onboarding_decisions as decision on decision.id = selected.decision_id
      where selected.organization_id = p_org_id
        and selected.client_id = v_client_id
        and pg_catalog.timezone(
          v_core.organization_timezone, selected.confirmed_at
        )::date between p_window_start and p_window_end
      order by selected.confirmed_at, selected.decision_id,
        selected.service_definition_id
      limit p_source_limit + 1
    ), completed_handoffs as materialized (
      select handoff.decision_id, handoff.service_definition_id,
        handoff.completed_at
      from public.won_sale_service_handoffs as handoff
      join confirmed_services as selected
        on selected.decision_id = handoff.decision_id
        and selected.service_definition_id = handoff.service_definition_id
      where handoff.organization_id = p_org_id
        and handoff.client_id = v_client_id
        and pg_catalog.timezone(
          v_core.organization_timezone, handoff.completed_at
        )::date <= p_window_end
      order by handoff.completed_at, handoff.id
      limit p_source_limit + 1
    ), existing_service_links as materialized (
      select link.decision_id, link.service_definition_id, link.linked_at
      from public.won_sale_existing_service_links as link
      join confirmed_services as selected
        on selected.decision_id = link.decision_id
        and selected.service_definition_id = link.service_definition_id
      where link.organization_id = p_org_id
        and link.client_id = v_client_id
        and pg_catalog.timezone(
          v_core.organization_timezone, link.linked_at
        )::date <= p_window_end
      order by link.linked_at, link.id
      limit p_source_limit + 1
    ), source_counts as (
      select
        (select pg_catalog.count(*) from attributed_leads)::integer as lead_rows,
        (select pg_catalog.count(*) from lead_attempts)::integer as attempt_rows,
        (select pg_catalog.count(*) from lead_conversions)::integer as conversion_rows,
        (select pg_catalog.count(*) from client_opportunities)::integer as opportunity_rows,
        (select pg_catalog.count(*) from won_linkages)::integer as linkage_rows,
        (select pg_catalog.count(*) from onboarding_decisions)::integer as decision_rows,
        (select pg_catalog.count(*) from confirmed_services)::integer as confirmed_rows,
        (select pg_catalog.count(*) from completed_handoffs)::integer as handoff_rows,
        (select pg_catalog.count(*) from existing_service_links)::integer as existing_link_rows
    )
    select
      (select pg_catalog.count(*)::integer from attributed_leads)
        as lead_received_count,
      (select pg_catalog.count(distinct attempt.managed_lead_id)::integer
        from lead_attempts as attempt
        where not exists (
          select 1 from public.managed_lead_contact_attempts as earlier
          where earlier.organization_id = p_org_id
            and earlier.managed_lead_id = attempt.managed_lead_id
            and (earlier.attempted_at, earlier.id)
              < (attempt.attempted_at, attempt.id)
        )) as first_contact_completed_count,
      (select pg_catalog.count(*)::integer from attributed_leads as lead
        where pg_catalog.timezone(
            v_core.organization_timezone, lead.created_at
          )::date <= p_window_end
          and not exists (
            select 1 from public.managed_lead_contact_attempts as attempt
            where attempt.organization_id = p_org_id
              and attempt.managed_lead_id = lead.id
              and pg_catalog.timezone(
                v_core.organization_timezone, attempt.attempted_at
              )::date <= p_window_end
          )
      ) as awaiting_first_contact_count,
      (select pg_catalog.count(*)::integer from attributed_leads as lead
        where pg_catalog.timezone(
            v_core.organization_timezone, lead.created_at
          )::date <= p_window_end
          and not exists (
            select 1 from public.managed_lead_contact_attempts as attempt
            where attempt.organization_id = p_org_id
              and attempt.managed_lead_id = lead.id
              and pg_catalog.timezone(
                v_core.organization_timezone, attempt.attempted_at
              )::date <= p_window_end
          )
          and lead.next_follow_up_on < least(v_core.local_today, p_window_end)
      ) as overdue_first_contact_count,
      (select pg_catalog.count(*)::integer from lead_attempts as attempt
        where exists (
          select 1 from public.managed_lead_contact_attempts as earlier
          where earlier.organization_id = p_org_id
            and earlier.managed_lead_id = attempt.managed_lead_id
            and (earlier.attempted_at, earlier.id)
              < (attempt.attempted_at, attempt.id)
        )) as follow_up_completed_count,
      (select pg_catalog.count(*)::integer from attributed_leads as lead
        where exists (
            select 1 from public.managed_lead_contact_attempts as attempt
            where attempt.organization_id = p_org_id
              and attempt.managed_lead_id = lead.id
              and pg_catalog.timezone(
                v_core.organization_timezone, attempt.attempted_at
              )::date <= p_window_end
          )
          and lead.stage::text in ('follow_up', 'qualified')
          and lead.next_follow_up_on < least(v_core.local_today, p_window_end)
      ) as overdue_follow_up_count,
      (select pg_catalog.count(distinct attempt.managed_lead_id)::integer
        from lead_attempts as attempt
        where attempt.resulting_stage::text = 'qualified') as lead_qualified_count,
      (select pg_catalog.count(distinct attempt.managed_lead_id)::integer
        from lead_attempts as attempt
        where attempt.resulting_stage::text = 'closed_lost') as lead_disqualified_count,
      (select pg_catalog.count(distinct conversion.managed_lead_id)::integer
        from lead_conversions as conversion) as lead_converted_count,
      (select pg_catalog.count(*)::integer from client_opportunities)
        as opportunity_created_count,
      (select pg_catalog.count(*)::integer from client_opportunities as opportunity
        where opportunity.stage in ('new', 'qualified', 'proposal', 'decision'))
        as opportunity_open_count,
      (select pg_catalog.count(*)::integer from client_opportunities
        where stage = 'won')
        as opportunity_won_count,
      (select pg_catalog.count(*)::integer from client_opportunities
        where stage = 'lost')
        as opportunity_lost_count,
      (select pg_catalog.count(*)::integer from client_opportunities as opportunity
        where opportunity.stage in ('new', 'qualified', 'proposal', 'decision')
          and pg_catalog.timezone(
            v_core.organization_timezone, opportunity.next_action_due_at
          )::date < least(v_core.local_today, p_window_end))
        as opportunity_overdue_next_action_count,
      pg_catalog.jsonb_build_object(
        'new', (select pg_catalog.count(*) from client_opportunities where stage = 'new'),
        'qualified', (select pg_catalog.count(*) from client_opportunities where stage = 'qualified'),
        'proposal', (select pg_catalog.count(*) from client_opportunities where stage = 'proposal'),
        'decision', (select pg_catalog.count(*) from client_opportunities where stage = 'decision'),
        'won', (select pg_catalog.count(*) from client_opportunities where stage = 'won'),
        'lost', (select pg_catalog.count(*) from client_opportunities where stage = 'lost')
      ) as opportunity_stage_distribution,
      (select pg_catalog.count(*)::integer from won_linkages as linkage
        where pg_catalog.timezone(
            v_core.organization_timezone, linkage.created_at
          )::date between p_window_start and p_window_end
          and not exists (
            select 1 from onboarding_decisions as decision
            where decision.opportunity_id = linkage.opportunity_id
          )) as onboarding_decision_required_count,
      (select pg_catalog.count(*)::integer from onboarding_decisions as decision
        where decision.outcome = 'no_onboarding'
          and pg_catalog.timezone(
            v_core.organization_timezone, decision.recorded_at
          )::date between p_window_start and p_window_end)
        as no_onboarding_decision_count,
      (select pg_catalog.count(*)::integer from confirmed_services as selected
        where pg_catalog.timezone(
            v_core.organization_timezone, selected.confirmed_at
          )::date between p_window_start and p_window_end)
        as sold_service_confirmed_count,
      (select pg_catalog.count(*)::integer from confirmed_services as selected
        where not exists (
            select 1 from completed_handoffs as handoff
            where handoff.decision_id = selected.decision_id
              and handoff.service_definition_id = selected.service_definition_id
          )
          and not exists (
            select 1 from existing_service_links as link
            where link.decision_id = selected.decision_id
              and link.service_definition_id = selected.service_definition_id
          )) as service_handoff_pending_count,
      (select pg_catalog.count(*)::integer from completed_handoffs as handoff
        where pg_catalog.timezone(
            v_core.organization_timezone, handoff.completed_at
          )::date between p_window_start and p_window_end)
        as service_handoff_completed_count,
      (select pg_catalog.count(*)::integer from existing_service_links as link
        where pg_catalog.timezone(
            v_core.organization_timezone, link.linked_at
          )::date between p_window_start and p_window_end)
        as existing_service_linked_count,
      source.lead_rows + source.attempt_rows + source.conversion_rows
        + source.opportunity_rows as sales_rows,
      source.linkage_rows + source.decision_rows + source.confirmed_rows
        + source.handoff_rows + source.existing_link_rows as onboarding_rows,
      greatest(source.lead_rows, source.attempt_rows, source.conversion_rows,
        source.opportunity_rows) > p_source_limit
        as sales_truncated,
      greatest(source.linkage_rows, source.decision_rows, source.confirmed_rows,
        source.handoff_rows, source.existing_link_rows) > p_source_limit
        as onboarding_truncated
    into v_metrics
    from source_counts as source;

    v_sales_rows := case when v_actor.sales_source_applicable
      then v_metrics.sales_rows else 0 end;
    v_onboarding_rows := case when v_actor.onboarding_source_complete
      then v_metrics.onboarding_rows else 0 end;
    v_sales_truncated := v_actor.sales_source_applicable
      and v_metrics.sales_truncated;
    v_onboarding_truncated := v_actor.onboarding_source_complete
      and v_metrics.onboarding_truncated;
  end if;

  v_total_truncated := v_core.is_truncated
    or v_sales_truncated or v_onboarding_truncated
    or v_core.evaluated_source_count + v_sales_rows + v_onboarding_rows
      > p_source_limit;
  v_sales_complete := not v_actor.sales_source_applicable
    or (v_core.organization_timezone is not null
      and not v_sales_truncated and not v_total_truncated);
  v_onboarding_complete := v_actor.onboarding_source_applicable
    and v_actor.onboarding_source_complete
    and v_core.organization_timezone is not null
    and not v_onboarding_truncated and not v_total_truncated;
  v_complete := v_core.evaluation_complete
    and (not v_actor.sales_source_applicable or v_sales_complete)
    and v_onboarding_complete
    and not v_total_truncated;

  return query select
    v_core.client_service_id, v_core.report_revision,
    v_core.client_name, v_core.service_code, v_core.service_name,
    v_core.service_status, v_core.organization_timezone, v_core.local_today,
    case when v_actor.onboarding_source_complete
      then v_core.playbook_version end,
    case when v_actor.onboarding_source_complete
      then v_core.playbook_applied_on end,
    case when v_actor.onboarding_source_complete
      then v_core.request_lineage_available end,
    case when v_actor.onboarding_source_complete
      then v_core.expected_occurrence_count end,
    case when v_actor.onboarding_source_complete
      then v_core.materialized_occurrence_count end,
    case when v_actor.onboarding_source_complete
      then v_core.missing_occurrence_count end,
    case when v_actor.onboarding_source_complete
      then v_core.unexpected_occurrence_count end,
    case when v_actor.onboarding_source_complete
      then v_core.satisfied_occurrence_count end,
    case when v_actor.onboarding_source_complete
      then v_core.waived_occurrence_count end,
    case when v_actor.onboarding_source_complete
      then v_core.open_occurrence_count end,
    case when v_actor.onboarding_source_complete
      then v_core.overdue_occurrence_count end,
    case when v_actor.onboarding_source_complete
      then v_core.on_time_satisfied_count end,
    case when v_actor.onboarding_source_complete
      then v_core.standard_request_count end,
    case when v_actor.onboarding_source_complete
      then v_core.requested_request_count end,
    case when v_actor.onboarding_source_complete
      then v_core.received_request_count end,
    case when v_actor.onboarding_source_complete
      then v_core.resolved_request_count end,
    case when v_actor.onboarding_source_complete
      then v_core.canceled_request_count end,
    v_actor.sales_source_applicable, v_sales_complete,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.lead_received_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.first_contact_completed_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.awaiting_first_contact_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.overdue_first_contact_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.follow_up_completed_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.overdue_follow_up_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.lead_qualified_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.lead_disqualified_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.lead_converted_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.opportunity_created_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.opportunity_open_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.opportunity_won_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.opportunity_lost_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.opportunity_overdue_next_action_count end,
    case when v_actor.sales_source_applicable and v_sales_complete
      then v_metrics.opportunity_stage_distribution end,
    v_actor.onboarding_source_applicable, v_onboarding_complete,
    case when v_onboarding_complete
      then v_metrics.onboarding_decision_required_count end,
    case when v_onboarding_complete
      then v_metrics.no_onboarding_decision_count end,
    case when v_onboarding_complete
      then v_metrics.sold_service_confirmed_count end,
    case when v_onboarding_complete
      then v_metrics.service_handoff_pending_count end,
    case when v_onboarding_complete
      then v_metrics.service_handoff_completed_count end,
    case when v_onboarding_complete
      then v_metrics.existing_service_linked_count end,
    case when v_complete then v_core.priority_code else 'incomplete' end,
    case when v_complete then v_core.summary_text
      else 'Report preview is incomplete and cannot be finalized.' end,
    case when v_actor.onboarding_source_complete
      then v_core.evaluated_source_count else 0 end
      + v_sales_rows + v_onboarding_rows,
    v_total_truncated, v_complete;
end
$$;

alter function public.resolve_client_service_report_evidence_actor(uuid, boolean)
  owner to postgres;
alter function public.client_service_report_preview_core_v1(
  uuid, uuid, text, date, date, integer
) owner to postgres;
alter function public.client_service_report_preview_internal(
  uuid, uuid, text, date, date, integer
) owner to postgres;

revoke all on function
  public.resolve_client_service_report_evidence_actor(uuid, boolean),
  public.client_service_report_preview_core_v1(
    uuid, uuid, text, date, date, integer
  ),
  public.client_service_report_preview_internal(
    uuid, uuid, text, date, date, integer
  )
from public, anon, authenticated, service_role;

comment on function public.client_service_report_preview_internal(
  uuid, uuid, text, date, date, integer
) is
  'Private bounded Client-linked Sales and onboarding evidence evaluator; incomplete sources expose no detail counts.';

drop function public.preview_client_service_report(
  uuid, text, date, date, integer
);

create function public.preview_client_service_report(
  p_org_id uuid, p_client_service_key text,
  p_window_start date, p_window_end date, p_source_limit integer default 500
)
returns table(
  client_service_key text, current_report_revision bigint,
  client_name text, service_code text, service_name text, service_status text,
  organization_timezone text, local_today date,
  playbook_version integer, playbook_applied_on date,
  request_lineage_available boolean,
  expected_occurrence_count integer, materialized_occurrence_count integer,
  missing_occurrence_count integer, unexpected_occurrence_count integer,
  satisfied_occurrence_count integer, waived_occurrence_count integer,
  open_occurrence_count integer, overdue_occurrence_count integer,
  on_time_satisfied_count integer,
  standard_request_count integer, requested_request_count integer,
  received_request_count integer, resolved_request_count integer,
  canceled_request_count integer,
  priority_code text, summary_text text, evaluated_source_count integer,
  is_truncated boolean, evaluation_complete boolean,
  sales_source_applicable boolean, sales_source_complete boolean,
  lead_received_count integer, first_contact_completed_count integer,
  awaiting_first_contact_count integer, overdue_first_contact_count integer,
  follow_up_completed_count integer, overdue_follow_up_count integer,
  lead_qualified_count integer, lead_disqualified_count integer,
  lead_converted_count integer, opportunity_created_count integer,
  opportunity_open_count integer, opportunity_won_count integer,
  opportunity_lost_count integer,
  opportunity_overdue_next_action_count integer,
  opportunity_stage_distribution jsonb,
  onboarding_source_applicable boolean, onboarding_source_complete boolean,
  onboarding_decision_required_count integer,
  no_onboarding_decision_count integer,
  sold_service_confirmed_count integer,
  service_handoff_pending_count integer,
  service_handoff_completed_count integer,
  existing_service_linked_count integer
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  select * into v_actor
  from public.resolve_client_service_report_evidence_actor(p_org_id, true);
  return query
  select p_client_service_key, preview.report_revision,
    preview.client_name, preview.service_code, preview.service_name,
    preview.service_status, preview.organization_timezone, preview.local_today,
    preview.playbook_version, preview.playbook_applied_on,
    preview.request_lineage_available, preview.expected_occurrence_count,
    preview.materialized_occurrence_count, preview.missing_occurrence_count,
    preview.unexpected_occurrence_count, preview.satisfied_occurrence_count,
    preview.waived_occurrence_count, preview.open_occurrence_count,
    preview.overdue_occurrence_count, preview.on_time_satisfied_count,
    preview.standard_request_count, preview.requested_request_count,
    preview.received_request_count, preview.resolved_request_count,
    preview.canceled_request_count, preview.priority_code,
    preview.summary_text, preview.evaluated_source_count,
    preview.is_truncated, preview.evaluation_complete,
    preview.sales_source_applicable, preview.sales_source_complete,
    preview.lead_received_count, preview.first_contact_completed_count,
    preview.awaiting_first_contact_count, preview.overdue_first_contact_count,
    preview.follow_up_completed_count, preview.overdue_follow_up_count,
    preview.lead_qualified_count, preview.lead_disqualified_count,
    preview.lead_converted_count, preview.opportunity_created_count,
    preview.opportunity_open_count, preview.opportunity_won_count,
    preview.opportunity_lost_count,
    preview.opportunity_overdue_next_action_count,
    preview.opportunity_stage_distribution,
    preview.onboarding_source_applicable,
    preview.onboarding_source_complete,
    preview.onboarding_decision_required_count,
    preview.no_onboarding_decision_count,
    preview.sold_service_confirmed_count,
    preview.service_handoff_pending_count,
    preview.service_handoff_completed_count,
    preview.existing_service_linked_count
  from public.client_service_report_preview_internal(
    p_org_id, v_actor.actor_user_id, p_client_service_key,
    p_window_start, p_window_end, p_source_limit
  ) as preview;
end
$$;

drop function public.finalize_client_service_report(
  uuid, text, date, date, integer, text, text, bigint, uuid
);
drop function public.client_service_report_result(jsonb, boolean);

create function public.client_service_report_result(
  p_snapshot jsonb, p_replayed boolean
)
returns table(
  report_key text, report_snapshot_key text, report_revision bigint,
  priority_code text, summary_text text,
  operator_summary_text text, operator_priorities_text text,
  expected_occurrence_count integer, satisfied_occurrence_count integer,
  waived_occurrence_count integer, open_occurrence_count integer,
  standard_request_count integer, evaluation_complete boolean, replayed boolean
)
language sql immutable security definer set search_path = '' as $$
  select p_snapshot->>'report_key', p_snapshot->>'report_snapshot_key',
    (p_snapshot->>'report_revision')::bigint, p_snapshot->>'priority_code',
    p_snapshot->>'summary_text', p_snapshot->>'operator_summary_text',
    p_snapshot->>'operator_priorities_text',
    (p_snapshot->>'expected_occurrence_count')::integer,
    (p_snapshot->>'satisfied_occurrence_count')::integer,
    (p_snapshot->>'waived_occurrence_count')::integer,
    (p_snapshot->>'open_occurrence_count')::integer,
    case when p_snapshot->'standard_request_count' = 'null'::jsonb then null
      else (p_snapshot->>'standard_request_count')::integer end,
    true, p_replayed
$$;

create function public.finalize_client_service_report(
  p_org_id uuid, p_client_service_key text,
  p_window_start date, p_window_end date, p_source_limit integer,
  p_operator_summary_text text, p_operator_priorities_text text,
  p_expected_revision bigint, p_operation_id uuid
)
returns table(
  report_key text, report_snapshot_key text, report_revision bigint,
  priority_code text, summary_text text,
  operator_summary_text text, operator_priorities_text text,
  expected_occurrence_count integer, satisfied_occurrence_count integer,
  waived_occurrence_count integer, open_occurrence_count integer,
  standard_request_count integer, evaluation_complete boolean, replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_target_id uuid; v_client_id uuid;
  v_report public.client_service_reports;
  v_existing public.client_service_report_operations; v_preview record;
  v_previous_snapshot_id uuid; v_snapshot_id uuid := pg_catalog.gen_random_uuid();
  v_event_id uuid; v_fingerprint text; v_result jsonb;
  v_operator_summary text; v_operator_priorities text;
  v_now timestamptz := pg_catalog.transaction_timestamp();
begin
  select * into v_actor
  from public.resolve_client_service_report_evidence_actor(p_org_id, true);
  if p_operation_id is null or p_expected_revision is null
    or p_expected_revision < 0
  then
    raise exception using errcode = '22023',
      message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;
  v_operator_summary := public.canonical_client_service_report_operator_text(
    p_operator_summary_text
  );
  v_operator_priorities := public.canonical_client_service_report_operator_text(
    p_operator_priorities_text
  );
  v_fingerprint := public.client_service_report_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-service-report-command.v1', 'finalize',
      p_client_service_key, p_window_start, p_window_end, p_source_limit,
      v_operator_summary, v_operator_priorities, p_expected_revision
    )
  );

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'atlas_client_service_report_operation:' || p_org_id::text || ':'
      || p_operation_id::text, 0
  ));
  select * into v_existing
  from public.client_service_report_operations
  where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.operation_type <> 'finalize'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '55000',
        message = 'CLIENT_SERVICE_REPORT_OPERATION_CONFLICT';
    end if;
    return query select *
    from public.client_service_report_result(v_existing.result_snapshot, true);
    return;
  end if;

  select service.id, service.client_id into v_target_id, v_client_id
  from public.client_services as service
  where service.organization_id = p_org_id and service.status <> 'draft'
    and public.client_service_reporting_key(
      v_actor.actor_user_id, service.id, p_org_id
    ) = p_client_service_key;
  if v_target_id is null or v_client_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'atlas_client_service_report:' || p_org_id::text || ':'
      || v_target_id::text, 0
  ));
  select * into v_report
  from public.client_service_reports
  where organization_id = p_org_id and client_service_id = v_target_id
  for update;
  if not found then
    if p_expected_revision <> 0 then
      raise exception using errcode = '40001',
        message = 'CLIENT_SERVICE_REPORT_STALE_REVISION';
    end if;
    insert into public.client_service_reports(organization_id, client_service_id)
    values (p_org_id, v_target_id) returning * into v_report;
  end if;
  if v_report.revision <> p_expected_revision then
    raise exception using errcode = '40001',
      message = 'CLIENT_SERVICE_REPORT_STALE_REVISION';
  end if;

  perform 1 from public.client_services
  where organization_id = p_org_id and id = v_target_id for share;
  perform 1 from public.service_obligations
  where organization_id = p_org_id and client_service_id = v_target_id
  order by id for share;
  perform 1 from public.service_obligation_occurrences
  where organization_id = p_org_id and client_service_id = v_target_id
    and scheduled_on between p_window_start and p_window_end
  order by id for share;
  perform 1
  from public.client_requests as request
  join public.service_delivery_playbook_application_requests as lineage
    on lineage.organization_id = request.organization_id
    and lineage.client_request_id = request.id
  join public.service_delivery_playbook_applications as application
    on application.organization_id = lineage.organization_id
    and application.id = lineage.application_id
  where application.client_service_id = v_target_id
  order by request.id for share of request;

  perform 1 from public.general_sales_won_client_linkages as linkage
  where linkage.organization_id = p_org_id and linkage.client_id = v_client_id
  order by linkage.id for share of linkage;
  perform 1 from public.general_sales_opportunities as opportunity
  where opportunity.organization_id = p_org_id
    and (opportunity.client_id = v_client_id or exists (
      select 1 from public.general_sales_won_client_linkages as linkage
      where linkage.organization_id = opportunity.organization_id
        and linkage.opportunity_id = opportunity.id
        and linkage.client_id = v_client_id
    ))
  order by opportunity.id for share of opportunity;
  perform 1 from public.managed_leads as lead
  where lead.organization_id = p_org_id and exists (
    select 1
    from public.general_sales_opportunities as opportunity
    join public.general_sales_won_client_linkages as linkage
      on linkage.organization_id = opportunity.organization_id
      and linkage.opportunity_id = opportunity.id
      and linkage.client_id = v_client_id
    where opportunity.organization_id = lead.organization_id
      and opportunity.source_managed_lead_id = lead.id
  ) order by lead.id for share of lead;
  perform 1 from public.managed_lead_contact_attempts as attempt
  where attempt.organization_id = p_org_id and exists (
    select 1
    from public.general_sales_opportunities as opportunity
    join public.general_sales_won_client_linkages as linkage
      on linkage.organization_id = opportunity.organization_id
      and linkage.opportunity_id = opportunity.id
      and linkage.client_id = v_client_id
    where opportunity.organization_id = attempt.organization_id
      and opportunity.source_managed_lead_id = attempt.managed_lead_id
  ) order by attempt.id for share of attempt;
  perform 1 from public.managed_lead_conversion_events as conversion
  where conversion.organization_id = p_org_id and exists (
    select 1
    from public.general_sales_opportunities as opportunity
    join public.general_sales_won_client_linkages as linkage
      on linkage.organization_id = opportunity.organization_id
      and linkage.opportunity_id = opportunity.id
      and linkage.client_id = v_client_id
    where opportunity.organization_id = conversion.organization_id
      and opportunity.source_managed_lead_id = conversion.managed_lead_id
  ) order by conversion.id for share of conversion;
  perform 1 from public.won_sale_onboarding_decisions as decision
  where decision.organization_id = p_org_id and decision.client_id = v_client_id
  order by decision.id for share of decision;
  perform 1 from public.won_sale_onboarding_decision_services as selected
  where selected.organization_id = p_org_id and selected.client_id = v_client_id
  order by selected.decision_id, selected.service_definition_id
  for share of selected;
  perform 1 from public.won_sale_service_handoffs as handoff
  where handoff.organization_id = p_org_id and handoff.client_id = v_client_id
  order by handoff.id for share of handoff;
  perform 1 from public.won_sale_existing_service_links as link
  where link.organization_id = p_org_id and link.client_id = v_client_id
  order by link.id for share of link;

  select * into v_preview
  from public.client_service_report_preview_internal(
    p_org_id, v_actor.actor_user_id, p_client_service_key,
    p_window_start, p_window_end, p_source_limit
  );
  if not v_preview.evaluation_complete or v_preview.is_truncated then
    raise exception using errcode = '55000',
      message = 'CLIENT_SERVICE_REPORT_INCOMPLETE';
  end if;
  select snapshot.id into v_previous_snapshot_id
  from public.client_service_report_snapshots as snapshot
  where snapshot.organization_id = p_org_id and snapshot.report_id = v_report.id
  order by snapshot.report_revision desc limit 1;

  insert into public.client_service_report_snapshots(
    id, organization_id, report_id, client_service_id, report_revision,
    supersedes_snapshot_id, window_start, window_end, organization_timezone,
    client_name, service_code, service_name, service_status,
    playbook_version, playbook_applied_on, request_lineage_available,
    expected_occurrence_count, materialized_occurrence_count,
    satisfied_occurrence_count, waived_occurrence_count, open_occurrence_count,
    overdue_occurrence_count, on_time_satisfied_count,
    standard_request_count, requested_request_count, received_request_count,
    resolved_request_count, canceled_request_count, priority_code, summary_text,
    operator_summary_text, operator_priorities_text, evaluated_source_count,
    sales_source_applicable, sales_source_complete,
    lead_received_count, first_contact_completed_count,
    awaiting_first_contact_count, overdue_first_contact_count,
    follow_up_completed_count, overdue_follow_up_count,
    lead_qualified_count, lead_disqualified_count, lead_converted_count,
    opportunity_created_count, opportunity_open_count, opportunity_won_count,
    opportunity_lost_count, opportunity_overdue_next_action_count,
    opportunity_stage_distribution,
    onboarding_source_applicable, onboarding_source_complete,
    onboarding_decision_required_count, no_onboarding_decision_count,
    sold_service_confirmed_count, service_handoff_pending_count,
    service_handoff_completed_count, existing_service_linked_count,
    finalized_by_membership_id, finalized_at
  ) values (
    v_snapshot_id, p_org_id, v_report.id, v_target_id, v_report.revision + 1,
    v_previous_snapshot_id, p_window_start, p_window_end,
    v_preview.organization_timezone, v_preview.client_name,
    v_preview.service_code, v_preview.service_name, v_preview.service_status,
    v_preview.playbook_version, v_preview.playbook_applied_on,
    v_preview.request_lineage_available, v_preview.expected_occurrence_count,
    v_preview.materialized_occurrence_count, v_preview.satisfied_occurrence_count,
    v_preview.waived_occurrence_count, v_preview.open_occurrence_count,
    v_preview.overdue_occurrence_count, v_preview.on_time_satisfied_count,
    v_preview.standard_request_count, v_preview.requested_request_count,
    v_preview.received_request_count, v_preview.resolved_request_count,
    v_preview.canceled_request_count, v_preview.priority_code,
    v_preview.summary_text, v_operator_summary, v_operator_priorities,
    v_preview.evaluated_source_count,
    v_preview.sales_source_applicable, v_preview.sales_source_complete,
    v_preview.lead_received_count, v_preview.first_contact_completed_count,
    v_preview.awaiting_first_contact_count, v_preview.overdue_first_contact_count,
    v_preview.follow_up_completed_count, v_preview.overdue_follow_up_count,
    v_preview.lead_qualified_count, v_preview.lead_disqualified_count,
    v_preview.lead_converted_count, v_preview.opportunity_created_count,
    v_preview.opportunity_open_count, v_preview.opportunity_won_count,
    v_preview.opportunity_lost_count,
    v_preview.opportunity_overdue_next_action_count,
    v_preview.opportunity_stage_distribution,
    v_preview.onboarding_source_applicable,
    v_preview.onboarding_source_complete,
    v_preview.onboarding_decision_required_count,
    v_preview.no_onboarding_decision_count,
    v_preview.sold_service_confirmed_count,
    v_preview.service_handoff_pending_count,
    v_preview.service_handoff_completed_count,
    v_preview.existing_service_linked_count,
    v_actor.actor_membership_id, v_now
  );
  update public.client_service_reports
  set revision = revision + 1, updated_at = v_now
  where organization_id = p_org_id and id = v_report.id;
  insert into public.client_service_report_events(
    organization_id, report_id, snapshot_id, actor_membership_id,
    event_type, previous_revision, current_revision, occurred_at
  ) values (
    p_org_id, v_report.id, v_snapshot_id, v_actor.actor_membership_id,
    case when v_report.revision = 0 then 'finalized' else 'corrected' end,
    v_report.revision, v_report.revision + 1, v_now
  ) returning id into v_event_id;

  v_result := pg_catalog.jsonb_build_object(
    'report_key', public.client_service_report_key(
      v_actor.actor_user_id, v_report.id, p_org_id
    ),
    'report_snapshot_key', public.client_service_report_snapshot_key(
      v_actor.actor_user_id, v_snapshot_id, p_org_id
    ),
    'report_revision', v_report.revision + 1,
    'priority_code', v_preview.priority_code,
    'summary_text', v_preview.summary_text,
    'operator_summary_text', v_operator_summary,
    'operator_priorities_text', v_operator_priorities,
    'expected_occurrence_count', v_preview.expected_occurrence_count,
    'satisfied_occurrence_count', v_preview.satisfied_occurrence_count,
    'waived_occurrence_count', v_preview.waived_occurrence_count,
    'open_occurrence_count', v_preview.open_occurrence_count,
    'standard_request_count', v_preview.standard_request_count,
    'sales_source_applicable', v_preview.sales_source_applicable,
    'sales_source_complete', v_preview.sales_source_complete,
    'lead_received_count', v_preview.lead_received_count,
    'first_contact_completed_count', v_preview.first_contact_completed_count,
    'awaiting_first_contact_count', v_preview.awaiting_first_contact_count,
    'overdue_first_contact_count', v_preview.overdue_first_contact_count,
    'follow_up_completed_count', v_preview.follow_up_completed_count,
    'overdue_follow_up_count', v_preview.overdue_follow_up_count,
    'lead_qualified_count', v_preview.lead_qualified_count,
    'lead_disqualified_count', v_preview.lead_disqualified_count,
    'lead_converted_count', v_preview.lead_converted_count,
    'opportunity_created_count', v_preview.opportunity_created_count,
    'opportunity_open_count', v_preview.opportunity_open_count,
    'opportunity_won_count', v_preview.opportunity_won_count,
    'opportunity_lost_count', v_preview.opportunity_lost_count,
    'opportunity_overdue_next_action_count',
      v_preview.opportunity_overdue_next_action_count,
    'opportunity_stage_distribution',
      v_preview.opportunity_stage_distribution,
    'onboarding_source_applicable', v_preview.onboarding_source_applicable,
    'onboarding_source_complete', v_preview.onboarding_source_complete,
    'onboarding_decision_required_count',
      v_preview.onboarding_decision_required_count,
    'no_onboarding_decision_count', v_preview.no_onboarding_decision_count,
    'sold_service_confirmed_count', v_preview.sold_service_confirmed_count,
    'service_handoff_pending_count',
      v_preview.service_handoff_pending_count,
    'service_handoff_completed_count',
      v_preview.service_handoff_completed_count,
    'existing_service_linked_count', v_preview.existing_service_linked_count
  );
  insert into public.client_service_report_operations(
    organization_id, operation_id, actor_user_id, operation_type,
    request_fingerprint_sha256_checksum, report_id, snapshot_id,
    event_id, result_snapshot, created_at
  ) values (
    p_org_id, p_operation_id, v_actor.actor_user_id, 'finalize',
    v_fingerprint, v_report.id, v_snapshot_id, v_event_id, v_result, v_now
  );
  return query select *
  from public.client_service_report_result(v_result, false);
end
$$;

drop function public.get_finalized_client_service_reports(uuid, integer);
drop function if exists public.get_finalized_client_service_report_focus(
  uuid, text
);

create function public.client_service_report_finalized_projection_internal(
  p_org_id uuid, p_actor_user_id uuid,
  p_sales_visible boolean, p_onboarding_visible boolean,
  p_limit integer, p_snapshot_key text, p_emit_empty boolean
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
  is_truncated boolean, evaluation_complete boolean,
  sales_source_applicable boolean, sales_source_complete boolean,
  lead_received_count integer, first_contact_completed_count integer,
  awaiting_first_contact_count integer, overdue_first_contact_count integer,
  follow_up_completed_count integer, overdue_follow_up_count integer,
  lead_qualified_count integer, lead_disqualified_count integer,
  lead_converted_count integer, opportunity_created_count integer,
  opportunity_open_count integer, opportunity_won_count integer,
  opportunity_lost_count integer,
  opportunity_overdue_next_action_count integer,
  opportunity_stage_distribution jsonb,
  onboarding_source_applicable boolean, onboarding_source_complete boolean,
  onboarding_decision_required_count integer,
  no_onboarding_decision_count integer,
  sold_service_confirmed_count integer,
  service_handoff_pending_count integer,
  service_handoff_completed_count integer,
  existing_service_linked_count integer
)
language sql stable security definer set search_path = '' as $$
  with candidates as materialized (
    select
      public.client_service_report_key(
        p_actor_user_id, report.id, p_org_id
      ) as opaque_report_key,
      public.client_service_report_snapshot_key(
        p_actor_user_id, snapshot.id, p_org_id
      ) as opaque_snapshot_key,
      case when snapshot.supersedes_snapshot_id is null then null else
        public.client_service_report_snapshot_key(
          p_actor_user_id, snapshot.supersedes_snapshot_id, p_org_id
        ) end as opaque_supersedes_key,
      public.client_service_reporting_key(
        p_actor_user_id, snapshot.client_service_id, p_org_id
      ) as opaque_service_key,
      snapshot.*, snapshot.report_revision = report.revision as current_row
    from public.client_service_report_snapshots as snapshot
    join public.client_service_reports as report
      on report.organization_id = snapshot.organization_id
      and report.id = snapshot.report_id
    where snapshot.organization_id = p_org_id
      and (p_snapshot_key is null or
        public.client_service_report_snapshot_key(
          p_actor_user_id, snapshot.id, p_org_id
        ) = p_snapshot_key)
  ), totals as (
    select pg_catalog.count(*)::integer as row_count from candidates
  ), bounded as (
    select * from candidates
    order by finalized_at desc, id
    limit p_limit
  )
  select bounded.opaque_report_key, bounded.opaque_snapshot_key,
    bounded.opaque_supersedes_key, bounded.opaque_service_key,
    bounded.report_revision, bounded.current_row,
    bounded.window_start, bounded.window_end, bounded.organization_timezone,
    bounded.client_name, bounded.service_code, bounded.service_name,
    bounded.service_status,
    case when p_onboarding_visible then bounded.playbook_version end,
    case when p_onboarding_visible then bounded.playbook_applied_on end,
    case when p_onboarding_visible then bounded.request_lineage_available end,
    case when p_onboarding_visible
      then bounded.expected_occurrence_count end,
    case when p_onboarding_visible
      then bounded.satisfied_occurrence_count end,
    case when p_onboarding_visible then bounded.waived_occurrence_count end,
    case when p_onboarding_visible then bounded.open_occurrence_count end,
    case when p_onboarding_visible then bounded.overdue_occurrence_count end,
    case when p_onboarding_visible then bounded.on_time_satisfied_count end,
    case when p_onboarding_visible then bounded.standard_request_count end,
    case when p_onboarding_visible then bounded.requested_request_count end,
    case when p_onboarding_visible then bounded.received_request_count end,
    case when p_onboarding_visible then bounded.resolved_request_count end,
    case when p_onboarding_visible then bounded.canceled_request_count end,
    case when p_onboarding_visible then bounded.priority_code
      else 'no_evidence' end,
    case when p_onboarding_visible then bounded.summary_text
      else 'Finalized delivery evidence is not available under the current delegated scope.' end,
    case when p_sales_visible and p_onboarding_visible
      then bounded.operator_summary_text
      else 'Finalized report narrative is not available under the current delegated scope.' end,
    case when p_sales_visible and p_onboarding_visible
      then bounded.operator_priorities_text
      else 'Finalized report priorities are not available under the current delegated scope.' end,
    bounded.finalized_at,
    totals.row_count, totals.row_count > p_limit, totals.row_count <= p_limit,
    case when p_sales_visible then bounded.sales_source_applicable
      else false end,
    case when p_sales_visible then bounded.sales_source_complete
      else true end,
    case when p_sales_visible then bounded.lead_received_count end,
    case when p_sales_visible then bounded.first_contact_completed_count end,
    case when p_sales_visible then bounded.awaiting_first_contact_count end,
    case when p_sales_visible then bounded.overdue_first_contact_count end,
    case when p_sales_visible then bounded.follow_up_completed_count end,
    case when p_sales_visible then bounded.overdue_follow_up_count end,
    case when p_sales_visible then bounded.lead_qualified_count end,
    case when p_sales_visible then bounded.lead_disqualified_count end,
    case when p_sales_visible then bounded.lead_converted_count end,
    case when p_sales_visible then bounded.opportunity_created_count end,
    case when p_sales_visible then bounded.opportunity_open_count end,
    case when p_sales_visible then bounded.opportunity_won_count end,
    case when p_sales_visible then bounded.opportunity_lost_count end,
    case when p_sales_visible
      then bounded.opportunity_overdue_next_action_count end,
    case when p_sales_visible then bounded.opportunity_stage_distribution end,
    case when p_onboarding_visible then bounded.onboarding_source_applicable
      else false end,
    case when p_onboarding_visible then bounded.onboarding_source_complete
      else true end,
    case when p_onboarding_visible
      then bounded.onboarding_decision_required_count end,
    case when p_onboarding_visible
      then bounded.no_onboarding_decision_count end,
    case when p_onboarding_visible then bounded.sold_service_confirmed_count end,
    case when p_onboarding_visible
      then bounded.service_handoff_pending_count end,
    case when p_onboarding_visible
      then bounded.service_handoff_completed_count end,
    case when p_onboarding_visible then bounded.existing_service_linked_count end
  from bounded cross join totals
  union all
  select null::text, null::text, null::text, null::text, null::bigint,
    null::boolean, null::date, null::date, null::text, null::text,
    null::text, null::text, null::text, null::integer, null::date,
    null::boolean, null::integer, null::integer, null::integer,
    null::integer, null::integer, null::integer, null::integer,
    null::integer, null::integer, null::integer, null::integer,
    null::text, null::text, null::text, null::text,
    null::timestamptz, 0, false, true,
    false, true,
    null::integer, null::integer, null::integer, null::integer,
    null::integer, null::integer, null::integer, null::integer,
    null::integer, null::integer, null::integer, null::integer,
    null::integer, null::integer, null::jsonb,
    false, true,
    null::integer, null::integer, null::integer,
    null::integer, null::integer, null::integer
  from totals
  where p_emit_empty and totals.row_count = 0
$$;

create function public.get_finalized_client_service_reports(
  p_org_id uuid, p_limit integer default 50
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
  is_truncated boolean, evaluation_complete boolean,
  sales_source_applicable boolean, sales_source_complete boolean,
  lead_received_count integer, first_contact_completed_count integer,
  awaiting_first_contact_count integer, overdue_first_contact_count integer,
  follow_up_completed_count integer, overdue_follow_up_count integer,
  lead_qualified_count integer, lead_disqualified_count integer,
  lead_converted_count integer, opportunity_created_count integer,
  opportunity_open_count integer, opportunity_won_count integer,
  opportunity_lost_count integer,
  opportunity_overdue_next_action_count integer,
  opportunity_stage_distribution jsonb,
  onboarding_source_applicable boolean, onboarding_source_complete boolean,
  onboarding_decision_required_count integer,
  no_onboarding_decision_count integer,
  sold_service_confirmed_count integer,
  service_handoff_pending_count integer,
  service_handoff_completed_count integer,
  existing_service_linked_count integer
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  if p_limit is null or p_limit not between 1 and 100 then
    raise exception using errcode = '22023',
      message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;
  select * into v_actor
  from public.resolve_client_service_report_evidence_actor(p_org_id, false);
  return query select *
  from public.client_service_report_finalized_projection_internal(
    p_org_id, v_actor.actor_user_id,
    not v_actor.is_provider or v_actor.sales_source_applicable,
    not v_actor.is_provider or v_actor.onboarding_source_complete,
    p_limit, null, true
  );
end
$$;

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
  is_truncated boolean, evaluation_complete boolean,
  sales_source_applicable boolean, sales_source_complete boolean,
  lead_received_count integer, first_contact_completed_count integer,
  awaiting_first_contact_count integer, overdue_first_contact_count integer,
  follow_up_completed_count integer, overdue_follow_up_count integer,
  lead_qualified_count integer, lead_disqualified_count integer,
  lead_converted_count integer, opportunity_created_count integer,
  opportunity_open_count integer, opportunity_won_count integer,
  opportunity_lost_count integer,
  opportunity_overdue_next_action_count integer,
  opportunity_stage_distribution jsonb,
  onboarding_source_applicable boolean, onboarding_source_complete boolean,
  onboarding_decision_required_count integer,
  no_onboarding_decision_count integer,
  sold_service_confirmed_count integer,
  service_handoff_pending_count integer,
  service_handoff_completed_count integer,
  existing_service_linked_count integer
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  if p_snapshot_key is null
    or p_snapshot_key !~ '^msp1_[0-9a-f]{64}$'
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into v_actor
  from public.resolve_client_service_report_evidence_actor(p_org_id, false);
  return query select *
  from public.client_service_report_finalized_projection_internal(
    p_org_id, v_actor.actor_user_id,
    not v_actor.is_provider or v_actor.sales_source_applicable,
    not v_actor.is_provider or v_actor.onboarding_source_complete,
    1, p_snapshot_key, false
  );
end
$$;

alter function public.client_service_report_result(jsonb, boolean)
  owner to postgres;
alter function public.client_service_report_finalized_projection_internal(
  uuid, uuid, boolean, boolean, integer, text, boolean
) owner to postgres;
alter function public.preview_client_service_report(
  uuid, text, date, date, integer
) owner to postgres;
alter function public.finalize_client_service_report(
  uuid, text, date, date, integer, text, text, bigint, uuid
) owner to postgres;
alter function public.get_finalized_client_service_reports(uuid, integer)
  owner to postgres;
alter function public.get_finalized_client_service_report_focus(uuid, text)
  owner to postgres;

revoke all on function
  public.client_service_report_result(jsonb, boolean),
  public.client_service_report_finalized_projection_internal(
    uuid, uuid, boolean, boolean, integer, text, boolean
  )
from public, anon, authenticated, service_role;

revoke all on function
  public.get_client_service_reporting_options(uuid, integer),
  public.preview_client_service_report(uuid, text, date, date, integer),
  public.finalize_client_service_report(
    uuid, text, date, date, integer, text, text, bigint, uuid
  ),
  public.get_finalized_client_service_reports(uuid, integer),
  public.get_finalized_client_service_report_focus(uuid, text)
from public, anon, service_role;

grant execute on function
  public.get_client_service_reporting_options(uuid, integer),
  public.preview_client_service_report(uuid, text, date, date, integer),
  public.finalize_client_service_report(
    uuid, text, date, date, integer, text, text, bigint, uuid
  ),
  public.get_finalized_client_service_reports(uuid, integer),
  public.get_finalized_client_service_report_focus(uuid, text)
to authenticated;

comment on function public.preview_client_service_report(
  uuid, text, date, date, integer
) is
  'Provider-only bounded Client-local Service, Sales, and onboarding evidence preview with explicit source applicability and completeness.';
comment on function public.finalize_client_service_report(
  uuid, text, date, date, integer, text, text, bigint, uuid
) is
  'Replay-before-stale finalization that re-locks and re-derives complete Client-linked evidence into one immutable snapshot revision.';
comment on function public.get_finalized_client_service_reports(
  uuid, integer
) is
  'Bounded finalized Client Service evidence history with selected-Organization authority, safe old-snapshot defaults, and current-scope redaction.';
comment on function public.get_finalized_client_service_report_focus(
  uuid, text
) is
  'Exact opaque-key finalized Client Service evidence projection with selected-Organization authority and current-scope redaction.';

-- Managed Sales First-Use V1 derives one selected managed Client launch path
-- from current authority and immutable Sales-to-Service evidence.

create function public.get_managed_sales_first_use(p_org_id uuid)
returns table(
  sales_scope_state text,
  eligible_owner_state text,
  manual_intake_state text,
  trusted_intake_state text,
  service_delivery_scope_state text,
  lead_received_state text,
  contact_recorded_state text,
  qualification_state text,
  opportunity_conversion_state text,
  client_linkage_state text,
  onboarding_decision_state text,
  service_handoff_state text,
  current_step text,
  focus_kind text,
  focus_key text,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record;
  v_owner_available boolean;
  v_source_configured boolean;
  v_service_delivery_active boolean;
  v_lead_received boolean;
  v_contact_recorded boolean;
  v_qualified boolean;
  v_converted boolean;
  v_client_linked boolean;
  v_decision_recorded boolean;
  v_handoff_completed boolean;
  v_handoff_unresolved boolean;
  v_handoff_state text;
  v_step text;
  v_focus_kind text;
  v_focus_key text;
  v_focus_id uuid;
begin
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'MANAGED_SALES_FIRST_USE_INVALID_INPUT';
  end if;

  select * into v_actor
  from public.resolve_active_managed_service_context(p_org_id, 'sales');
  if v_actor.effective_role not in ('administrator', 'sales_manager', 'salesperson') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select exists(
    select 1 from public.get_managed_lead_assignees(p_org_id)
  ) into v_owner_available;

  select 'service_delivery' = any(assignment.scopes)
  into v_service_delivery_active
  from public.managed_service_operator_assignments as assignment
  where assignment.id = v_actor.assignment_id
    and assignment.status = 'active';

  select exists(
    select 1
    from public.trusted_website_lead_sources as source
    join public.managed_service_operator_assignments as assignment
      on assignment.id = source.routing_assignment_id
      and assignment.relationship_id = source.managed_relationship_id
      and assignment.provider_organization_id = source.provider_organization_id
      and assignment.client_organization_id = source.organization_id
      and assignment.status = 'active'
      and 'sales' = any(assignment.scopes)
    join public.managed_service_relationships as relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
      and 'sales' = any(relationship.scopes)
    join public.organization_memberships as provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = assignment.provider_organization_id
      and provider_membership.user_id = assignment.operator_user_id
      and provider_membership.status = 'active'
    join public.organization_memberships as execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = assignment.client_organization_id
      and execution_membership.user_id = assignment.operator_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    join public.profiles as profile
      on profile.id = assignment.operator_user_id and profile.status = 'active'
    where source.organization_id = p_org_id
      and source.managed_relationship_id = v_actor.relationship_id
      and source.provider_organization_id = v_actor.provider_organization_id
      and source.status = 'active'
      and assignment.scopes <@ relationship.scopes
      and assignment.effective_role in ('administrator', 'sales_manager', 'salesperson')
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role
      )
  ) into v_source_configured;

  select exists(
    select 1 from public.managed_leads as lead
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or lead.assigned_assignment_id = v_actor.assignment_id
      )
  ) into v_lead_received;

  select exists(
    select 1
    from public.managed_lead_contact_attempts as attempt
    join public.managed_leads as lead
      on lead.organization_id = attempt.organization_id
      and lead.id = attempt.managed_lead_id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or lead.assigned_assignment_id = v_actor.assignment_id
      )
  ) into v_contact_recorded;

  select exists(
    select 1
    from public.managed_lead_contact_attempts as attempt
    join public.managed_leads as lead
      on lead.organization_id = attempt.organization_id
      and lead.id = attempt.managed_lead_id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and attempt.resulting_stage::text = 'qualified'
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or lead.assigned_assignment_id = v_actor.assignment_id
      )
  ) into v_qualified;

  select exists(
    select 1
    from public.managed_lead_conversion_events as conversion
    join public.managed_leads as lead
      on lead.organization_id = conversion.organization_id
      and lead.id = conversion.managed_lead_id
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = conversion.organization_id
      and opportunity.id = conversion.opportunity_id
      and opportunity.source_managed_lead_id = lead.id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or (
          lead.assigned_assignment_id = v_actor.assignment_id
          and opportunity.owner_assignment_id = v_actor.assignment_id
        )
      )
  ) into v_converted;

  select exists(
    select 1
    from public.general_sales_won_client_linkages as linkage
    join public.managed_lead_conversion_events as conversion
      on conversion.organization_id = linkage.organization_id
      and conversion.opportunity_id = linkage.opportunity_id
      and conversion.managed_lead_id = linkage.source_managed_lead_id
    join public.managed_leads as lead
      on lead.organization_id = conversion.organization_id
      and lead.id = conversion.managed_lead_id
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = linkage.organization_id
      and opportunity.id = linkage.opportunity_id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or (
          lead.assigned_assignment_id = v_actor.assignment_id
          and opportunity.owner_assignment_id = v_actor.assignment_id
        )
      )
  ) into v_client_linked;

  select exists(
    select 1
    from public.won_sale_onboarding_decisions as decision
    join public.general_sales_won_client_linkages as linkage
      on linkage.organization_id = decision.organization_id
      and linkage.opportunity_id = decision.opportunity_id
      and linkage.id = decision.won_client_linkage_id
    join public.managed_lead_conversion_events as conversion
      on conversion.organization_id = linkage.organization_id
      and conversion.opportunity_id = linkage.opportunity_id
      and conversion.managed_lead_id = linkage.source_managed_lead_id
    join public.managed_leads as lead
      on lead.organization_id = conversion.organization_id
      and lead.id = conversion.managed_lead_id
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = linkage.organization_id
      and opportunity.id = linkage.opportunity_id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or (
          lead.assigned_assignment_id = v_actor.assignment_id
          and opportunity.owner_assignment_id = v_actor.assignment_id
        )
      )
  ) into v_decision_recorded;

  select exists(
    select 1
    from public.won_sale_service_handoffs as handoff
    join public.won_sale_onboarding_decisions as decision
      on decision.organization_id = handoff.organization_id
      and decision.id = handoff.decision_id
      and decision.opportunity_id = handoff.opportunity_id
    join public.general_sales_won_client_linkages as linkage
      on linkage.organization_id = decision.organization_id
      and linkage.opportunity_id = decision.opportunity_id
      and linkage.id = decision.won_client_linkage_id
    join public.managed_lead_conversion_events as conversion
      on conversion.organization_id = linkage.organization_id
      and conversion.opportunity_id = linkage.opportunity_id
      and conversion.managed_lead_id = linkage.source_managed_lead_id
    join public.managed_leads as lead
      on lead.organization_id = conversion.organization_id
      and lead.id = conversion.managed_lead_id
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = linkage.organization_id
      and opportunity.id = linkage.opportunity_id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or (
          lead.assigned_assignment_id = v_actor.assignment_id
          and opportunity.owner_assignment_id = v_actor.assignment_id
        )
      )
  ) into v_handoff_completed;

  select exists(
    select 1
    from public.won_sale_onboarding_decision_services as selected
    join public.won_sale_onboarding_decisions as decision
      on decision.organization_id = selected.organization_id
      and decision.id = selected.decision_id
      and decision.opportunity_id = selected.opportunity_id
    join public.general_sales_won_client_linkages as linkage
      on linkage.organization_id = decision.organization_id
      and linkage.opportunity_id = decision.opportunity_id
      and linkage.id = decision.won_client_linkage_id
    join public.managed_lead_conversion_events as conversion
      on conversion.organization_id = linkage.organization_id
      and conversion.opportunity_id = linkage.opportunity_id
      and conversion.managed_lead_id = linkage.source_managed_lead_id
    join public.managed_leads as lead
      on lead.organization_id = conversion.organization_id
      and lead.id = conversion.managed_lead_id
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = linkage.organization_id
      and opportunity.id = linkage.opportunity_id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and not exists(
        select 1 from public.won_sale_service_handoffs as handoff
        where handoff.organization_id = selected.organization_id
          and handoff.decision_id = selected.decision_id
          and handoff.service_definition_id = selected.service_definition_id
      )
      and not exists(
        select 1 from public.won_sale_existing_service_links as existing_link
        where existing_link.organization_id = selected.organization_id
          and existing_link.decision_id = selected.decision_id
          and existing_link.service_definition_id = selected.service_definition_id
      )
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or (
          lead.assigned_assignment_id = v_actor.assignment_id
          and opportunity.owner_assignment_id = v_actor.assignment_id
        )
      )
  ) into v_handoff_unresolved;

  v_handoff_state := case
    when not v_decision_recorded then 'locked'
    when v_handoff_unresolved then 'pending'
    when v_handoff_completed then 'complete'
    else 'not_applicable'
  end;

  if not v_owner_available then
    v_step := 'assign_sales_owner';
  elsif not v_lead_received then
    v_step := 'add_first_lead';
    v_focus_kind := 'lead_intake';
  elsif not v_contact_recorded then
    v_step := 'record_first_contact';
    select public.managed_lead_key(v_actor.actor_user_id, lead.id, p_org_id)
    into v_focus_key
    from public.managed_leads as lead
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and lead.stage::text = 'new'
      and not exists(
        select 1 from public.managed_lead_contact_attempts as attempt
        where attempt.organization_id = lead.organization_id
          and attempt.managed_lead_id = lead.id
      )
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or lead.assigned_assignment_id = v_actor.assignment_id
      )
    order by lead.created_at, lead.id limit 1;
    v_focus_kind := case when v_focus_key is null then 'lead_intake' else 'lead' end;
  elsif not v_qualified then
    select public.managed_lead_key(v_actor.actor_user_id, lead.id, p_org_id)
    into v_focus_key
    from public.managed_leads as lead
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and lead.stage::text = 'follow_up'
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or lead.assigned_assignment_id = v_actor.assignment_id
      )
    order by lead.created_at, lead.id limit 1;
    v_step := case when v_focus_key is null
      then 'add_qualifiable_lead' else 'qualify_first_lead' end;
    v_focus_kind := case when v_focus_key is null then 'lead_intake' else 'lead' end;
  elsif not v_converted then
    select public.managed_lead_key(v_actor.actor_user_id, lead.id, p_org_id)
    into v_focus_key
    from public.managed_leads as lead
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and lead.stage::text = 'qualified'
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or lead.assigned_assignment_id = v_actor.assignment_id
      )
    order by lead.created_at, lead.id limit 1;
    v_step := case when v_focus_key is null
      then 'add_convertible_lead' else 'convert_first_lead' end;
    v_focus_kind := case when v_focus_key is null then 'lead_intake' else 'lead' end;
  elsif not v_client_linked then
    select opportunity.id into v_focus_id
    from public.managed_lead_conversion_events as conversion
    join public.managed_leads as lead
      on lead.organization_id = conversion.organization_id
      and lead.id = conversion.managed_lead_id
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = conversion.organization_id
      and opportunity.id = conversion.opportunity_id
      and opportunity.source_managed_lead_id = lead.id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and opportunity.stage <> 'lost'
      and not exists(
        select 1 from public.general_sales_won_client_linkages as linkage
        where linkage.organization_id = opportunity.organization_id
          and linkage.opportunity_id = opportunity.id
      )
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or (
          lead.assigned_assignment_id = v_actor.assignment_id
          and opportunity.owner_assignment_id = v_actor.assignment_id
        )
      )
    order by conversion.occurred_at, conversion.id limit 1;
    if v_focus_id is null then
      v_step := 'add_linkable_lead';
      v_focus_kind := 'lead_intake';
    else
      v_step := 'advance_first_opportunity';
      v_focus_kind := 'opportunity';
      v_focus_key := public.general_sales_opportunity_key(
        v_actor.actor_user_id, v_focus_id, p_org_id
      );
    end if;
  elsif not v_decision_recorded then
    v_step := 'record_first_onboarding_decision';
    v_focus_kind := 'opportunity';
    select public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ) into v_focus_key
    from public.general_sales_won_client_linkages as linkage
    join public.managed_lead_conversion_events as conversion
      on conversion.organization_id = linkage.organization_id
      and conversion.opportunity_id = linkage.opportunity_id
      and conversion.managed_lead_id = linkage.source_managed_lead_id
    join public.managed_leads as lead
      on lead.organization_id = conversion.organization_id
      and lead.id = conversion.managed_lead_id
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = linkage.organization_id
      and opportunity.id = linkage.opportunity_id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and not exists(
        select 1 from public.won_sale_onboarding_decisions as decision
        where decision.organization_id = opportunity.organization_id
          and decision.opportunity_id = opportunity.id
      )
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or (
          lead.assigned_assignment_id = v_actor.assignment_id
          and opportunity.owner_assignment_id = v_actor.assignment_id
        )
      )
    order by linkage.created_at, linkage.id limit 1;
  elsif v_handoff_state = 'pending' then
    v_step := 'complete_first_service_handoff';
    v_focus_kind := 'opportunity';
    select public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ) into v_focus_key
    from public.won_sale_onboarding_decision_services as selected
    join public.won_sale_onboarding_decisions as decision
      on decision.organization_id = selected.organization_id
      and decision.id = selected.decision_id
      and decision.opportunity_id = selected.opportunity_id
    join public.general_sales_won_client_linkages as linkage
      on linkage.organization_id = decision.organization_id
      and linkage.opportunity_id = decision.opportunity_id
      and linkage.id = decision.won_client_linkage_id
    join public.managed_lead_conversion_events as conversion
      on conversion.organization_id = linkage.organization_id
      and conversion.opportunity_id = linkage.opportunity_id
      and conversion.managed_lead_id = linkage.source_managed_lead_id
    join public.managed_leads as lead
      on lead.organization_id = conversion.organization_id
      and lead.id = conversion.managed_lead_id
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = linkage.organization_id
      and opportunity.id = linkage.opportunity_id
    where lead.organization_id = p_org_id
      and lead.managed_relationship_id = v_actor.relationship_id
      and not exists(
        select 1 from public.won_sale_service_handoffs as handoff
        where handoff.organization_id = selected.organization_id
          and handoff.decision_id = selected.decision_id
          and handoff.service_definition_id = selected.service_definition_id
      )
      and not exists(
        select 1 from public.won_sale_existing_service_links as existing_link
        where existing_link.organization_id = selected.organization_id
          and existing_link.decision_id = selected.decision_id
          and existing_link.service_definition_id = selected.service_definition_id
      )
      and (
        v_actor.effective_role in ('administrator', 'sales_manager')
        or (
          lead.assigned_assignment_id = v_actor.assignment_id
          and opportunity.owner_assignment_id = v_actor.assignment_id
        )
      )
    order by decision.recorded_at, decision.id, selected.service_definition_id limit 1;
  else
    v_step := 'complete';
  end if;

  return query select
    'active'::text,
    case when v_owner_available then 'ready' else 'blocked' end,
    case when v_owner_available then 'ready' else 'blocked' end,
    case when v_source_configured
      then 'configured' else 'awaiting_platform_provisioning' end,
    case when v_service_delivery_active then 'active' else 'required' end,
    case when v_lead_received then 'complete' else 'pending' end,
    case when v_contact_recorded then 'complete' else 'pending' end,
    case when v_qualified then 'complete' else 'pending' end,
    case when v_converted then 'complete' else 'pending' end,
    case when v_client_linked then 'complete' else 'pending' end,
    case when v_decision_recorded then 'complete' else 'pending' end,
    v_handoff_state,
    v_step,
    v_focus_kind,
    v_focus_key,
    true;
end
$$;

alter function public.get_managed_sales_first_use(uuid) owner to postgres;
revoke all on function public.get_managed_sales_first_use(uuid)
from public, anon, service_role;
grant execute on function public.get_managed_sales_first_use(uuid)
to authenticated;

comment on function public.get_managed_sales_first_use(uuid) is
  'Read-only selected-managed-Client Sales launch guidance from current authority and immutable evidence.';

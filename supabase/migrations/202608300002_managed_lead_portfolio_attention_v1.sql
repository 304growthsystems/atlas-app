-- Managed Lead Portfolio Attention V1. Provider-context Sales attention remains
-- a bounded projection over the private managed-lead aggregate.

create function public.get_managed_lead_portfolio(p_limit integer default 100)
returns table(
  item_key text,
  queue_code text,
  urgency_code text,
  responsibility_code text,
  managed_client_name text,
  business_name text,
  source_label text,
  attention_code text,
  assigned_operator_name text,
  lead_stage public.managed_lead_stage,
  next_follow_up_on date,
  evaluated_relationship_count integer,
  evaluated_lead_count integer,
  is_applicable boolean,
  is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_provider_organization_id uuid;
  v_provider_membership_id uuid;
  v_provider_role public.organization_role;
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using
      errcode = '22023', message = 'MANAGED_LEAD_PORTFOLIO_INVALID_INPUT';
  end if;

  select provider.id, membership.id, membership.role
  into v_provider_organization_id, v_provider_membership_id, v_provider_role
  from public.profiles as profile
  join public.organizations as provider
    on provider.id = profile.active_organization_id
    and provider.status = 'active'
  join public.organization_memberships as membership
    on membership.organization_id = provider.id
    and membership.user_id = profile.id
    and membership.status = 'active'
    and membership.role <> 'advertiser'
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_managed_service_assignment_id is null
  for share of profile, provider, membership;
  if v_provider_organization_id is null or not exists (
    select 1
    from public.managed_service_operator_assignments as assignment
    join public.managed_service_relationships as relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
    join public.organizations as client_organization
      on client_organization.id = relationship.client_organization_id
      and client_organization.status = 'active'
    join public.organization_memberships as execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = relationship.client_organization_id
      and execution_membership.user_id = v_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    where assignment.operator_user_id = v_user_id
      and assignment.provider_organization_id = v_provider_organization_id
      and assignment.provider_membership_id = v_provider_membership_id
      and assignment.status = 'active'
      and assignment.scopes <@ relationship.scopes
      and public.managed_service_role_permitted(
        v_provider_role, assignment.effective_role
      )
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  with authorized_relationships as materialized (
    select
      assignment.id as actor_assignment_id,
      assignment.execution_membership_id,
      assignment.effective_role,
      relationship.id as relationship_id,
      relationship.client_organization_id,
      client_organization.name as managed_client_name,
      case when client_organization.timezone_confirmed and exists (
        select 1 from pg_catalog.pg_timezone_names
        where name = client_organization.timezone
      ) then pg_catalog.timezone(
        client_organization.timezone, v_statement_at
      )::date end as local_today
    from public.managed_service_operator_assignments as assignment
    join public.managed_service_relationships as relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
      and 'sales' = any(relationship.scopes)
    join public.organizations as client_organization
      on client_organization.id = relationship.client_organization_id
      and client_organization.status = 'active'
    join public.organization_memberships as execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = relationship.client_organization_id
      and execution_membership.user_id = v_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    where assignment.operator_user_id = v_user_id
      and assignment.provider_organization_id = v_provider_organization_id
      and assignment.provider_membership_id = v_provider_membership_id
      and assignment.status = 'active'
      and 'sales' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
      and assignment.effective_role in (
        'administrator', 'sales_manager', 'salesperson'
      )
      and public.managed_service_role_permitted(
        v_provider_role, assignment.effective_role
      )
  ), relationship_evaluation as materialized (
    select
      pg_catalog.count(*)::integer as relationship_count,
      pg_catalog.count(*) filter (
        where relationship.local_today is not null
      )::integer as timezone_evaluated_count
    from authorized_relationships as relationship
  ), scoped_leads as materialized (
    select lead.id, lead.organization_id, lead.managed_relationship_id,
      lead.assigned_assignment_id
    from authorized_relationships as relationship
    join public.managed_leads as lead
      on lead.organization_id = relationship.client_organization_id
      and lead.managed_relationship_id = relationship.relationship_id
      and lead.stage in ('new', 'follow_up', 'qualified')
    where relationship.effective_role in ('administrator', 'sales_manager')
      or lead.assigned_assignment_id = relationship.actor_assignment_id
  ), eligible_leads as materialized (
    select
      relationship.actor_assignment_id,
      relationship.effective_role,
      relationship.relationship_id,
      relationship.client_organization_id,
      relationship.managed_client_name,
      relationship.local_today,
      lead.id as lead_id,
      lead.business_name,
      lead.source_label,
      lead.stage,
      lead.next_follow_up_on,
      coalesce(
        public.command_center_safe_label(assigned_profile.display_name),
        'Assigned operator'
      ) as assigned_operator_name
    from authorized_relationships as relationship
    join public.managed_leads as lead
      on lead.organization_id = relationship.client_organization_id
      and lead.managed_relationship_id = relationship.relationship_id
      and lead.stage in ('new', 'follow_up', 'qualified')
    join public.managed_service_operator_assignments as assigned_assignment
      on assigned_assignment.id = lead.assigned_assignment_id
      and assigned_assignment.relationship_id = relationship.relationship_id
      and assigned_assignment.provider_organization_id = v_provider_organization_id
      and assigned_assignment.client_organization_id = relationship.client_organization_id
      and assigned_assignment.status = 'active'
      and 'sales' = any(assigned_assignment.scopes)
    join public.organization_memberships as assigned_provider_membership
      on assigned_provider_membership.id = assigned_assignment.provider_membership_id
      and assigned_provider_membership.organization_id = v_provider_organization_id
      and assigned_provider_membership.user_id = assigned_assignment.operator_user_id
      and assigned_provider_membership.status = 'active'
    join public.organization_memberships as assigned_execution_membership
      on assigned_execution_membership.id = assigned_assignment.execution_membership_id
      and assigned_execution_membership.organization_id = relationship.client_organization_id
      and assigned_execution_membership.user_id = assigned_assignment.operator_user_id
      and assigned_execution_membership.status = 'archived'
      and assigned_execution_membership.role = assigned_assignment.effective_role
    join public.profiles as assigned_profile
      on assigned_profile.id = assigned_assignment.operator_user_id
      and assigned_profile.status = 'active'
    where assigned_assignment.scopes <@ (
        select managed_relationship.scopes
        from public.managed_service_relationships as managed_relationship
        where managed_relationship.id = relationship.relationship_id
      )
      and assigned_assignment.effective_role in (
        'administrator', 'sales_manager', 'salesperson'
      )
      and public.managed_service_role_permitted(
        assigned_provider_membership.role,
        assigned_assignment.effective_role
      )
      and (
        relationship.effective_role in ('administrator', 'sales_manager')
        or lead.assigned_assignment_id = relationship.actor_assignment_id
      )
  ), lead_evaluation as materialized (
    select
      (select pg_catalog.count(*) from scoped_leads)::integer as scoped_count,
      pg_catalog.count(*)::integer as eligible_count
    from eligible_leads
  ), candidate_rows as materialized (
    select
      public.managed_lead_key(
        v_user_id, lead.lead_id, lead.client_organization_id
      ) as item_key,
      case when lead.stage = 'new'
          or lead.next_follow_up_on <= lead.local_today
        then 'human_action_required' else 'upcoming' end as queue_code,
      case when lead.next_follow_up_on < lead.local_today then 'overdue'
        when lead.next_follow_up_on = lead.local_today then 'due_today'
        else 'upcoming' end as urgency_code,
      'provider_operator'::text as responsibility_code,
      coalesce(
        public.command_center_safe_label(lead.managed_client_name),
        'Managed client'
      ) as managed_client_name,
      coalesce(
        public.command_center_safe_label(lead.business_name),
        'Managed lead'
      ) as business_name,
      coalesce(
        public.command_center_safe_label(lead.source_label),
        'Unspecified source'
      ) as source_label,
      case
        when lead.stage = 'new' and lead.next_follow_up_on < lead.local_today
          then 'first_contact_overdue'
        when lead.stage = 'new' then 'new_lead'
        when lead.stage = 'follow_up' and lead.next_follow_up_on < lead.local_today
          then 'follow_up_overdue'
        when lead.stage = 'follow_up' then 'follow_up_upcoming'
        else 'qualified_sales_action_required'
      end as attention_code,
      lead.assigned_operator_name,
      lead.stage as lead_stage,
      lead.next_follow_up_on,
      case when lead.next_follow_up_on < lead.local_today then 1
        when lead.next_follow_up_on = lead.local_today then 2
        else 3 end as sort_class
    from eligible_leads as lead
    where lead.local_today is not null
      and (
        lead.stage = 'new'
        or lead.next_follow_up_on <= lead.local_today + 7
      )
  ), candidate_evaluation as materialized (
    select pg_catalog.count(*)::integer as candidate_count
    from candidate_rows
  ), ranked_candidates as materialized (
    select candidate.*,
      pg_catalog.row_number() over (
        order by candidate.sort_class, candidate.next_follow_up_on,
          pg_catalog.lower(candidate.managed_client_name) collate pg_catalog."C",
          pg_catalog.lower(candidate.business_name) collate pg_catalog."C",
          candidate.item_key collate pg_catalog."C"
      ) as ordinal
    from candidate_rows as candidate
  ), output_rows as (
    select candidate.item_key, candidate.queue_code, candidate.urgency_code,
      candidate.responsibility_code, candidate.managed_client_name,
      candidate.business_name, candidate.source_label,
      candidate.attention_code, candidate.assigned_operator_name,
      candidate.lead_stage, candidate.next_follow_up_on,
      relationship.relationship_count as evaluated_relationship_count,
      lead.scoped_count as evaluated_lead_count,
      relationship.relationship_count > 0 as is_applicable,
      candidates.candidate_count > p_limit as is_truncated,
      relationship.timezone_evaluated_count = relationship.relationship_count
        and lead.eligible_count = lead.scoped_count
        and candidates.candidate_count <= p_limit as evaluation_complete,
      candidate.ordinal
    from ranked_candidates as candidate
    cross join relationship_evaluation as relationship
    cross join lead_evaluation as lead
    cross join candidate_evaluation as candidates
    where candidate.ordinal <= p_limit

    union all

    select null::text, null::text, null::text, null::text, null::text,
      null::text, null::text, null::text, null::text,
      null::public.managed_lead_stage, null::date,
      relationship.relationship_count, lead.scoped_count,
      relationship.relationship_count > 0,
      false,
      relationship.timezone_evaluated_count = relationship.relationship_count
        and lead.eligible_count = lead.scoped_count,
      1::bigint
    from relationship_evaluation as relationship
    cross join lead_evaluation as lead
    cross join candidate_evaluation as candidates
    where candidates.candidate_count = 0
  )
  select output.item_key, output.queue_code, output.urgency_code,
    output.responsibility_code, output.managed_client_name,
    output.business_name, output.source_label, output.attention_code,
    output.assigned_operator_name,
    output.lead_stage, output.next_follow_up_on,
    output.evaluated_relationship_count, output.evaluated_lead_count,
    output.is_applicable, output.is_truncated, output.evaluation_complete
  from output_rows as output
  order by output.ordinal;
end
$$;

create function public.enter_managed_lead_portfolio_item(p_item_key text)
returns table(item_key text, destination_kind text)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_provider_organization_id uuid;
  v_provider_membership_id uuid;
  v_provider_role public.organization_role;
  v_assignment public.managed_service_operator_assignments;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_item_key is null or p_item_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode = '42501',
      message = 'MANAGED_LEAD_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  select provider.id, provider_membership.id, provider_membership.role
  into v_provider_organization_id, v_provider_membership_id, v_provider_role
  from public.profiles as profile
  join public.organizations as provider
    on provider.id = profile.active_organization_id
    and provider.status = 'active'
  join public.organization_memberships as provider_membership
    on provider_membership.organization_id = provider.id
    and provider_membership.user_id = profile.id
    and provider_membership.status = 'active'
    and provider_membership.role <> 'advertiser'
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_managed_service_assignment_id is null
  for update of profile, provider, provider_membership;
  if v_provider_organization_id is null then
    raise exception using errcode = '42501',
      message = 'MANAGED_LEAD_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  select assignment.* into v_assignment
  from public.managed_service_operator_assignments as assignment
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.provider_organization_id = assignment.provider_organization_id
    and relationship.client_organization_id = assignment.client_organization_id
    and relationship.status = 'active'
    and 'sales' = any(relationship.scopes)
  join public.organizations as client_organization
    on client_organization.id = relationship.client_organization_id
    and client_organization.status = 'active'
    and client_organization.timezone_confirmed
    and exists (
      select 1 from pg_catalog.pg_timezone_names
      where name = client_organization.timezone
    )
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = relationship.client_organization_id
    and execution_membership.user_id = v_user_id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  join public.managed_leads as lead
    on lead.organization_id = relationship.client_organization_id
    and lead.managed_relationship_id = relationship.id
    and lead.stage in ('new', 'follow_up', 'qualified')
    and (
      lead.stage = 'new'
      or lead.next_follow_up_on <= pg_catalog.timezone(
        client_organization.timezone, pg_catalog.statement_timestamp()
      )::date + 7
    )
    and public.managed_lead_key(
      v_user_id, lead.id, relationship.client_organization_id
    ) = p_item_key
  join public.managed_service_operator_assignments as assigned_assignment
    on assigned_assignment.id = lead.assigned_assignment_id
    and assigned_assignment.relationship_id = relationship.id
    and assigned_assignment.provider_organization_id = assignment.provider_organization_id
    and assigned_assignment.client_organization_id = relationship.client_organization_id
    and assigned_assignment.status = 'active'
    and 'sales' = any(assigned_assignment.scopes)
    and assigned_assignment.scopes <@ relationship.scopes
    and assigned_assignment.effective_role in (
      'administrator', 'sales_manager', 'salesperson'
    )
  join public.organization_memberships as assigned_provider_membership
    on assigned_provider_membership.id = assigned_assignment.provider_membership_id
    and assigned_provider_membership.organization_id = v_provider_organization_id
    and assigned_provider_membership.user_id = assigned_assignment.operator_user_id
    and assigned_provider_membership.status = 'active'
  join public.organization_memberships as assigned_execution_membership
    on assigned_execution_membership.id = assigned_assignment.execution_membership_id
    and assigned_execution_membership.organization_id = relationship.client_organization_id
    and assigned_execution_membership.user_id = assigned_assignment.operator_user_id
    and assigned_execution_membership.status = 'archived'
    and assigned_execution_membership.role = assigned_assignment.effective_role
  join public.profiles as assigned_profile
    on assigned_profile.id = assigned_assignment.operator_user_id
    and assigned_profile.status = 'active'
  where assignment.operator_user_id = v_user_id
    and assignment.provider_organization_id = v_provider_organization_id
    and assignment.provider_membership_id = v_provider_membership_id
    and assignment.status = 'active'
    and 'sales' = any(assignment.scopes)
    and assignment.scopes <@ relationship.scopes
    and assignment.effective_role in (
      'administrator', 'sales_manager', 'salesperson'
    )
    and public.managed_service_role_permitted(
      v_provider_role, assignment.effective_role
    )
    and public.managed_service_role_permitted(
      assigned_provider_membership.role,
      assigned_assignment.effective_role
    )
    and (
      assignment.effective_role in ('administrator', 'sales_manager')
      or lead.assigned_assignment_id = assignment.id
    )
  for update of assignment, relationship, client_organization,
    execution_membership, lead, assigned_assignment,
    assigned_provider_membership, assigned_execution_membership,
    assigned_profile;
  if v_assignment.id is null then
    raise exception using errcode = '42501',
      message = 'MANAGED_LEAD_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  update public.profiles
  set active_organization_id = v_assignment.client_organization_id,
      active_managed_service_assignment_id = v_assignment.id,
      updated_at = pg_catalog.now()
  where id = v_user_id
    and status = 'active'
    and active_organization_id = v_provider_organization_id
    and active_managed_service_assignment_id is null;
  if not found then
    raise exception using errcode = '42501',
      message = 'MANAGED_LEAD_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  return query select p_item_key, 'managed_lead'::text;
end
$$;

alter function public.get_managed_lead_portfolio(integer) owner to postgres;
alter function public.enter_managed_lead_portfolio_item(text) owner to postgres;

revoke all on function public.get_managed_lead_portfolio(integer),
  public.enter_managed_lead_portfolio_item(text)
from public, anon, authenticated, service_role;
grant execute on function public.get_managed_lead_portfolio(integer),
  public.enter_managed_lead_portfolio_item(text)
to authenticated;

comment on function public.get_managed_lead_portfolio(integer) is
  'Bounded provider-context Sales attention with explicit applicability and completeness.';
comment on function public.enter_managed_lead_portfolio_item(text) is
  'Atomically selects the exact authorized managed Client for current lead attention.';

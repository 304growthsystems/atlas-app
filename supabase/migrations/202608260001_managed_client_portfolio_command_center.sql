-- Managed Client Portfolio Command Center V1. This is a provider-context,
-- Service-only projection over existing managed authority and delivery evidence.

create function public.managed_client_portfolio_local_date(
  p_timezone text,
  p_timezone_confirmed boolean,
  p_instant timestamptz
)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not coalesce(p_timezone_confirmed, false)
    or p_timezone is null
    or p_instant is null
    or not exists (
      select 1
      from pg_catalog.pg_timezone_names as timezone_name
      where timezone_name.name = p_timezone
    )
  then
    return null;
  end if;

  return pg_catalog.timezone(p_timezone, p_instant)::date;
exception
  when invalid_parameter_value then
    return null;
end
$$;

create function public.resolve_managed_client_portfolio_provider_context()
returns table(
  actor_user_id uuid,
  provider_organization_id uuid,
  provider_membership_id uuid,
  provider_role public.organization_role,
  assigned_operator_name text
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_context record;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select
    profile.id as actor_user_id,
    provider.id as provider_organization_id,
    membership.id as provider_membership_id,
    membership.role as provider_role,
    coalesce(
      public.command_center_safe_label(profile.display_name),
      'Operator'
    ) as assigned_operator_name
  into v_context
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

  if v_context.actor_user_id is null or not exists (
    select 1
    from public.managed_service_operator_assignments as assignment
    join public.managed_service_relationships as relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
      and 'service_delivery' = any(relationship.scopes)
    join public.organizations as client_organization
      on client_organization.id = relationship.client_organization_id
      and client_organization.status = 'active'
    join public.organization_memberships as execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = relationship.client_organization_id
      and execution_membership.user_id = v_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    join public.organization_client_operations_entitlements as entitlement
      on entitlement.organization_id = relationship.client_organization_id
      and entitlement.enabled
    where assignment.operator_user_id = v_user_id
      and assignment.provider_organization_id = v_context.provider_organization_id
      and assignment.provider_membership_id = v_context.provider_membership_id
      and assignment.status = 'active'
      and 'service_delivery' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
      and assignment.effective_role in (
        'owner', 'administrator', 'sales_manager', 'salesperson'
      )
      and public.managed_service_role_permitted(
        v_context.provider_role, assignment.effective_role
      )
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query select
    v_context.actor_user_id::uuid,
    v_context.provider_organization_id::uuid,
    v_context.provider_membership_id::uuid,
    v_context.provider_role::public.organization_role,
    v_context.assigned_operator_name::text;
end
$$;

create function public.get_managed_client_portfolio(
  p_limit integer default 100
)
returns table(
  item_key text,
  queue_code text,
  urgency_code text,
  responsibility_code text,
  managed_client_name text,
  client_name text,
  service_name text,
  work_title text,
  reason text,
  assigned_operator_name text,
  scheduled_on date,
  evaluated_relationship_count integer,
  evaluated_service_queue_count integer,
  is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using
      errcode = '22023', message = 'MANAGED_PORTFOLIO_INVALID_INPUT';
  end if;

  return query
  with provider_context as materialized (
    select * from public.resolve_managed_client_portfolio_provider_context()
  ), authorized_relationships as materialized (
    select
      context.actor_user_id,
      context.assigned_operator_name,
      assignment.id as assignment_id,
      assignment.execution_membership_id,
      assignment.effective_role,
      relationship.id as relationship_id,
      relationship.client_organization_id,
      client_organization.name as managed_client_name,
      client_organization.timezone,
      public.managed_client_portfolio_local_date(
        client_organization.timezone,
        client_organization.timezone_confirmed,
        v_statement_at
      ) as local_today
    from provider_context as context
    join public.managed_service_operator_assignments as assignment
      on assignment.operator_user_id = context.actor_user_id
      and assignment.provider_organization_id = context.provider_organization_id
      and assignment.provider_membership_id = context.provider_membership_id
      and assignment.status = 'active'
      and 'service_delivery' = any(assignment.scopes)
      and assignment.effective_role in (
        'owner', 'administrator', 'sales_manager', 'salesperson'
      )
    join public.managed_service_relationships as relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
      and 'service_delivery' = any(relationship.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations as client_organization
      on client_organization.id = relationship.client_organization_id
      and client_organization.status = 'active'
    join public.organization_memberships as provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = relationship.provider_organization_id
      and provider_membership.user_id = context.actor_user_id
      and provider_membership.status = 'active'
    join public.organization_memberships as execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = relationship.client_organization_id
      and execution_membership.user_id = context.actor_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    join public.organization_client_operations_entitlements as entitlement
      on entitlement.organization_id = relationship.client_organization_id
      and entitlement.enabled
    where public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
  ), relationship_evaluation as materialized (
    select
      pg_catalog.count(*)::integer as relationship_count,
      pg_catalog.count(*) filter (
        where relationship.local_today is not null
      )::integer as timezone_evaluated_count
    from authorized_relationships as relationship
  ), candidate_rows as materialized (
    select
      public.managed_service_opaque_key(
        'portfolio-occurrence', relationship.actor_user_id,
        occurrence.id, relationship.assignment_id
      ) as item_key,
      'human_action_required'::text as queue_code,
      case when occurrence.scheduled_on < relationship.local_today
        then 'overdue' else 'due_today' end as urgency_code,
      'provider_operator'::text as responsibility_code,
      coalesce(
        public.command_center_safe_label(relationship.managed_client_name),
        'Managed client'
      ) as managed_client_name,
      coalesce(public.command_center_safe_label(client.name), 'Client')
        as client_name,
      coalesce(public.command_center_safe_label(definition.name), 'Service')
        as service_name,
      coalesce(
        public.command_center_safe_label(occurrence.obligation_title_snapshot),
        'Service work'
      ) as work_title,
      case when occurrence.scheduled_on < relationship.local_today
        then 'Service work is overdue'
        else 'Service work is due today' end as reason,
      relationship.assigned_operator_name,
      occurrence.scheduled_on,
      case when occurrence.scheduled_on < relationship.local_today
        then 1 else 2 end as sort_class
    from authorized_relationships as relationship
    join public.service_obligation_occurrences as occurrence
      on occurrence.organization_id = relationship.client_organization_id
      and occurrence.status = 'open'
      and occurrence.scheduled_on <= relationship.local_today
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    join public.service_definitions as definition
      on definition.organization_id = client_service.organization_id
      and definition.id = client_service.service_definition_id
    where relationship.local_today is not null
      and (
        relationship.effective_role in (
          'owner', 'administrator', 'sales_manager'
        )
        or (
          relationship.effective_role = 'salesperson'
          and client.primary_account_owner_membership_id
            = relationship.execution_membership_id
        )
      )

    union all

    select
      public.managed_service_opaque_key(
        'portfolio-obligation', relationship.actor_user_id,
        obligation.id, relationship.assignment_id
      ),
      'upcoming'::text,
      'upcoming'::text,
      'provider_operator'::text,
      coalesce(
        public.command_center_safe_label(relationship.managed_client_name),
        'Managed client'
      ),
      coalesce(public.command_center_safe_label(client.name), 'Client'),
      coalesce(public.command_center_safe_label(definition.name), 'Service'),
      coalesce(
        public.command_center_safe_label(obligation.title),
        'Service work'
      ),
      'Service work is due within seven days'::text,
      relationship.assigned_operator_name,
      due_date.next_due_on,
      3::integer
    from authorized_relationships as relationship
    join public.service_obligations as obligation
      on obligation.organization_id = relationship.client_organization_id
      and obligation.status = 'active'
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
    cross join lateral (
      select case
        when obligation.schedule_type = 'one_time' then obligation.anchor_on
        else public.next_service_obligation_due_on(
          obligation.schedule_type,
          obligation.anchor_on,
          relationship.local_today
        )
      end as next_due_on
    ) as due_date
    where relationship.local_today is not null
      and due_date.next_due_on between
        relationship.local_today + 1 and relationship.local_today + 7
      and (
        relationship.effective_role in (
          'owner', 'administrator', 'sales_manager'
        )
        or (
          relationship.effective_role = 'salesperson'
          and client.primary_account_owner_membership_id
            = relationship.execution_membership_id
        )
      )

    union all

    select
      public.managed_service_opaque_key(
        'portfolio-occurrence', relationship.actor_user_id,
        occurrence.id, relationship.assignment_id
      ),
      'recently_completed'::text,
      'recent'::text,
      'provider_operator'::text,
      coalesce(
        public.command_center_safe_label(relationship.managed_client_name),
        'Managed client'
      ),
      coalesce(public.command_center_safe_label(client.name), 'Client'),
      coalesce(public.command_center_safe_label(definition.name), 'Service'),
      coalesce(
        public.command_center_safe_label(occurrence.obligation_title_snapshot),
        'Service work'
      ),
      'Service work was completed'::text,
      relationship.assigned_operator_name,
      occurrence.scheduled_on,
      4::integer
    from authorized_relationships as relationship
    join public.service_obligation_occurrences as occurrence
      on occurrence.organization_id = relationship.client_organization_id
      and occurrence.status = 'satisfied'
      and pg_catalog.timezone(
        relationship.timezone, occurrence.satisfied_at
      )::date between relationship.local_today - 6
        and relationship.local_today
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    join public.service_definitions as definition
      on definition.organization_id = client_service.organization_id
      and definition.id = client_service.service_definition_id
    where relationship.local_today is not null
      and (
        relationship.effective_role in (
          'owner', 'administrator', 'sales_manager'
        )
        or (
          relationship.effective_role = 'salesperson'
          and client.primary_account_owner_membership_id
            = relationship.execution_membership_id
        )
      )
  ), candidate_evaluation as materialized (
    select pg_catalog.count(*)::integer as candidate_count
    from candidate_rows
  ), ranked_candidates as materialized (
    select candidate.*,
      pg_catalog.row_number() over (
        order by candidate.sort_class, candidate.scheduled_on,
          pg_catalog.lower(candidate.managed_client_name) collate pg_catalog."C",
          pg_catalog.lower(candidate.client_name) collate pg_catalog."C",
          candidate.item_key collate pg_catalog."C"
      ) as ordinal
    from candidate_rows as candidate
  ), output_rows as (
    select
      candidate.item_key,
      candidate.queue_code,
      candidate.urgency_code,
      candidate.responsibility_code,
      candidate.managed_client_name,
      candidate.client_name,
      candidate.service_name,
      candidate.work_title,
      candidate.reason,
      candidate.assigned_operator_name,
      candidate.scheduled_on,
      evaluation.relationship_count as evaluated_relationship_count,
      (evaluation.timezone_evaluated_count * 3)::integer
        as evaluated_service_queue_count,
      candidates.candidate_count > p_limit as is_truncated,
      evaluation.timezone_evaluated_count = evaluation.relationship_count
        and candidates.candidate_count <= p_limit as evaluation_complete,
      candidate.ordinal
    from ranked_candidates as candidate
    cross join relationship_evaluation as evaluation
    cross join candidate_evaluation as candidates
    where candidate.ordinal <= p_limit

    union all

    select
      null::text, null::text, null::text, null::text, null::text,
      null::text, null::text, null::text, null::text, null::text,
      null::date,
      evaluation.relationship_count as evaluated_relationship_count,
      (evaluation.timezone_evaluated_count * 3)::integer
        as evaluated_service_queue_count,
      false as is_truncated,
      evaluation.timezone_evaluated_count = evaluation.relationship_count
        as evaluation_complete,
      1::bigint
    from relationship_evaluation as evaluation
    cross join candidate_evaluation as candidates
    where candidates.candidate_count = 0
  )
  select
    output.item_key,
    output.queue_code,
    output.urgency_code,
    output.responsibility_code,
    output.managed_client_name,
    output.client_name,
    output.service_name,
    output.work_title,
    output.reason,
    output.assigned_operator_name,
    output.scheduled_on,
    output.evaluated_relationship_count,
    output.evaluated_service_queue_count,
    output.is_truncated,
    output.evaluation_complete
  from output_rows as output
  order by output.ordinal;
end
$$;

create function public.enter_managed_client_portfolio_item(p_item_key text)
returns table(item_key text, destination_kind text)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
  v_provider_organization_id uuid;
  v_provider_membership_id uuid;
  v_assignment public.managed_service_operator_assignments;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_item_key is null or p_item_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using
      errcode = '22023', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  select profile.active_organization_id, membership.id
  into v_provider_organization_id, v_provider_membership_id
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
  for update of profile, provider, membership;
  if not found then
    raise exception using
      errcode = '42501', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  select assignment.* into v_assignment
  from public.managed_service_operator_assignments as assignment
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.provider_organization_id = v_provider_organization_id
    and relationship.client_organization_id = assignment.client_organization_id
    and relationship.status = 'active'
    and 'service_delivery' = any(relationship.scopes)
  join public.organizations as client_organization
    on client_organization.id = relationship.client_organization_id
    and client_organization.status = 'active'
  join public.organization_memberships as provider_membership
    on provider_membership.id = assignment.provider_membership_id
    and provider_membership.id = v_provider_membership_id
    and provider_membership.organization_id = relationship.provider_organization_id
    and provider_membership.user_id = v_user_id
    and provider_membership.status = 'active'
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = relationship.client_organization_id
    and execution_membership.user_id = v_user_id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = relationship.client_organization_id
    and entitlement.enabled
  cross join lateral (
    select public.managed_client_portfolio_local_date(
      client_organization.timezone,
      client_organization.timezone_confirmed,
      v_statement_at
    ) as local_today
  ) as local_clock
  where assignment.operator_user_id = v_user_id
    and assignment.status = 'active'
    and 'service_delivery' = any(assignment.scopes)
    and assignment.scopes <@ relationship.scopes
    and assignment.effective_role in (
      'owner', 'administrator', 'sales_manager', 'salesperson'
    )
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
    and local_clock.local_today is not null
    and (
      exists (
        select 1
        from public.service_obligation_occurrences as occurrence
        join public.client_services as client_service
          on client_service.organization_id = occurrence.organization_id
          and client_service.id = occurrence.client_service_id
        join public.clients as client
          on client.organization_id = client_service.organization_id
          and client.id = client_service.client_id
        where occurrence.organization_id = relationship.client_organization_id
          and public.managed_service_opaque_key(
            'portfolio-occurrence', v_user_id,
            occurrence.id, assignment.id
          ) = p_item_key
          and (
            (
              occurrence.status = 'open'
              and occurrence.scheduled_on <= local_clock.local_today
            )
            or (
              occurrence.status = 'satisfied'
              and pg_catalog.timezone(
                client_organization.timezone, occurrence.satisfied_at
              )::date between local_clock.local_today - 6
                and local_clock.local_today
            )
          )
          and (
            assignment.effective_role in (
              'owner', 'administrator', 'sales_manager'
            )
            or (
              assignment.effective_role = 'salesperson'
              and client.primary_account_owner_membership_id
                = assignment.execution_membership_id
            )
          )
      )
      or exists (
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
        cross join lateral (
          select case
            when obligation.schedule_type = 'one_time'
              then obligation.anchor_on
            else public.next_service_obligation_due_on(
              obligation.schedule_type,
              obligation.anchor_on,
              local_clock.local_today
            )
          end as next_due_on
        ) as due_date
        where obligation.organization_id = relationship.client_organization_id
          and obligation.status = 'active'
          and public.managed_service_opaque_key(
            'portfolio-obligation', v_user_id,
            obligation.id, assignment.id
          ) = p_item_key
          and due_date.next_due_on between
            local_clock.local_today + 1 and local_clock.local_today + 7
          and (
            assignment.effective_role in (
              'owner', 'administrator', 'sales_manager'
            )
            or (
              assignment.effective_role = 'salesperson'
              and client.primary_account_owner_membership_id
                = assignment.execution_membership_id
            )
          )
      )
    )
  for update of assignment, relationship, client_organization,
    provider_membership, execution_membership, entitlement;

  if v_assignment.id is null then
    raise exception using
      errcode = '42501', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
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
    raise exception using
      errcode = '42501', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  return query select p_item_key, 'managed_service_work'::text;
end
$$;

create function public.get_managed_client_portfolio_focus(p_item_key text)
returns table(
  item_key text,
  queue_code text,
  urgency_code text,
  responsibility_code text,
  managed_client_name text,
  client_name text,
  service_name text,
  work_title text,
  reason text,
  assigned_operator_name text,
  scheduled_on date,
  can_resolve boolean,
  is_current boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
  v_context record;
  v_item record;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_item_key is null or p_item_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using
      errcode = '22023', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  select profile.active_organization_id as client_organization_id
  into v_context
  from public.profiles as profile
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_managed_service_assignment_id is not null;
  if not found then
    raise exception using
      errcode = '42501', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;
  select * into v_context
  from public.resolve_active_managed_service_context(
    v_context.client_organization_id, 'service_delivery'
  );

  with managed_context as materialized (
    select
      v_context.actor_user_id::uuid as actor_user_id,
      v_context.assignment_id::uuid as assignment_id,
      v_context.execution_membership_id::uuid as execution_membership_id,
      v_context.effective_role::public.organization_role as effective_role,
      v_context.client_organization_id::uuid as client_organization_id,
      client_organization.name as managed_client_name,
      client_organization.timezone,
      public.managed_client_portfolio_local_date(
        client_organization.timezone,
        client_organization.timezone_confirmed,
        v_statement_at
      ) as local_today,
      coalesce(
        public.command_center_safe_label(profile.display_name),
        'Operator'
      ) as assigned_operator_name
    from public.organizations as client_organization
    join public.organization_client_operations_entitlements as entitlement
      on entitlement.organization_id = client_organization.id
      and entitlement.enabled
    join public.profiles as profile
      on profile.id = v_context.actor_user_id
      and profile.status = 'active'
    where client_organization.id = v_context.client_organization_id
      and client_organization.status = 'active'
  ), candidates as (
    select
      public.managed_service_opaque_key(
        'portfolio-occurrence', context.actor_user_id,
        occurrence.id, context.assignment_id
      ) as item_key,
      'human_action_required'::text as queue_code,
      case when occurrence.scheduled_on < context.local_today
        then 'overdue' else 'due_today' end as urgency_code,
      'provider_operator'::text as responsibility_code,
      coalesce(
        public.command_center_safe_label(context.managed_client_name),
        'Managed client'
      ) as managed_client_name,
      coalesce(public.command_center_safe_label(client.name), 'Client')
        as client_name,
      coalesce(public.command_center_safe_label(definition.name), 'Service')
        as service_name,
      coalesce(
        public.command_center_safe_label(occurrence.obligation_title_snapshot),
        'Service work'
      ) as work_title,
      case when occurrence.scheduled_on < context.local_today
        then 'Service work is overdue'
        else 'Service work is due today' end as reason,
      context.assigned_operator_name,
      occurrence.scheduled_on,
      context.effective_role in ('owner', 'administrator') as can_resolve,
      true as is_current
    from managed_context as context
    join public.service_obligation_occurrences as occurrence
      on occurrence.organization_id = context.client_organization_id
      and occurrence.status = 'open'
      and occurrence.scheduled_on <= context.local_today
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    join public.service_definitions as definition
      on definition.organization_id = client_service.organization_id
      and definition.id = client_service.service_definition_id
    where context.local_today is not null
      and public.managed_service_opaque_key(
        'portfolio-occurrence', context.actor_user_id,
        occurrence.id, context.assignment_id
      ) = p_item_key
      and (
        context.effective_role in ('owner', 'administrator', 'sales_manager')
        or (
          context.effective_role = 'salesperson'
          and client.primary_account_owner_membership_id
            = context.execution_membership_id
        )
      )

    union all

    select
      public.managed_service_opaque_key(
        'portfolio-obligation', context.actor_user_id,
        obligation.id, context.assignment_id
      ),
      'upcoming'::text,
      'upcoming'::text,
      'provider_operator'::text,
      coalesce(
        public.command_center_safe_label(context.managed_client_name),
        'Managed client'
      ),
      coalesce(public.command_center_safe_label(client.name), 'Client'),
      coalesce(public.command_center_safe_label(definition.name), 'Service'),
      coalesce(public.command_center_safe_label(obligation.title), 'Service work'),
      'Service work is due within seven days'::text,
      context.assigned_operator_name,
      due_date.next_due_on,
      false,
      true
    from managed_context as context
    join public.service_obligations as obligation
      on obligation.organization_id = context.client_organization_id
      and obligation.status = 'active'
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
    cross join lateral (
      select case
        when obligation.schedule_type = 'one_time' then obligation.anchor_on
        else public.next_service_obligation_due_on(
          obligation.schedule_type, obligation.anchor_on, context.local_today
        )
      end as next_due_on
    ) as due_date
    where context.local_today is not null
      and due_date.next_due_on between
        context.local_today + 1 and context.local_today + 7
      and public.managed_service_opaque_key(
        'portfolio-obligation', context.actor_user_id,
        obligation.id, context.assignment_id
      ) = p_item_key
      and (
        context.effective_role in ('owner', 'administrator', 'sales_manager')
        or (
          context.effective_role = 'salesperson'
          and client.primary_account_owner_membership_id
            = context.execution_membership_id
        )
      )

    union all

    select
      public.managed_service_opaque_key(
        'portfolio-occurrence', context.actor_user_id,
        occurrence.id, context.assignment_id
      ),
      'recently_completed'::text,
      'recent'::text,
      'provider_operator'::text,
      coalesce(
        public.command_center_safe_label(context.managed_client_name),
        'Managed client'
      ),
      coalesce(public.command_center_safe_label(client.name), 'Client'),
      coalesce(public.command_center_safe_label(definition.name), 'Service'),
      coalesce(
        public.command_center_safe_label(occurrence.obligation_title_snapshot),
        'Service work'
      ),
      'Service work was completed'::text,
      context.assigned_operator_name,
      occurrence.scheduled_on,
      false,
      true
    from managed_context as context
    join public.service_obligation_occurrences as occurrence
      on occurrence.organization_id = context.client_organization_id
      and occurrence.status = 'satisfied'
      and pg_catalog.timezone(
        context.timezone, occurrence.satisfied_at
      )::date between context.local_today - 6 and context.local_today
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    join public.service_definitions as definition
      on definition.organization_id = client_service.organization_id
      and definition.id = client_service.service_definition_id
    where context.local_today is not null
      and public.managed_service_opaque_key(
        'portfolio-occurrence', context.actor_user_id,
        occurrence.id, context.assignment_id
      ) = p_item_key
      and (
        context.effective_role in ('owner', 'administrator', 'sales_manager')
        or (
          context.effective_role = 'salesperson'
          and client.primary_account_owner_membership_id
            = context.execution_membership_id
        )
      )
  )
  select * into v_item from candidates;

  if v_item.item_key is null then
    raise exception using
      errcode = '42501', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  return query select
    v_item.item_key::text,
    v_item.queue_code::text,
    v_item.urgency_code::text,
    v_item.responsibility_code::text,
    v_item.managed_client_name::text,
    v_item.client_name::text,
    v_item.service_name::text,
    v_item.work_title::text,
    v_item.reason::text,
    v_item.assigned_operator_name::text,
    v_item.scheduled_on::date,
    v_item.can_resolve::boolean,
    v_item.is_current::boolean;
end
$$;

create function public.resolve_managed_client_portfolio_occurrence(
  p_item_key text,
  p_operation_id uuid,
  p_summary text,
  p_resolution text
)
returns table(status text, scheduled_on date, replayed boolean)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_context record;
  v_occurrence public.service_obligation_occurrences;
  v_result record;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_item_key is null
    or p_item_key !~ '^msp1_[0-9a-f]{64}$'
    or p_resolution is null
    or p_resolution not in ('satisfy', 'waive')
  then
    raise exception using
      errcode = '22023', message = 'MANAGED_PORTFOLIO_INVALID_INPUT';
  end if;

  select profile.active_organization_id as client_organization_id
  into v_context
  from public.profiles as profile
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_managed_service_assignment_id is not null;
  if not found then
    raise exception using
      errcode = '42501', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;
  select * into v_context
  from public.resolve_active_managed_service_context(
    v_context.client_organization_id, 'service_delivery'
  );
  if v_context.effective_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select occurrence.* into v_occurrence
  from public.service_obligation_occurrences as occurrence
  join public.organizations as client_organization
    on client_organization.id = occurrence.organization_id
    and client_organization.status = 'active'
    and client_organization.timezone_confirmed
  join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = occurrence.organization_id
    and entitlement.enabled
  where occurrence.organization_id = v_context.client_organization_id
    and occurrence.scheduled_on <= public.managed_client_portfolio_local_date(
      client_organization.timezone,
      client_organization.timezone_confirmed,
      pg_catalog.statement_timestamp()
    )
    and public.managed_service_opaque_key(
      'portfolio-occurrence', v_user_id,
      occurrence.id, v_context.assignment_id
    ) = p_item_key
  for update of occurrence, client_organization, entitlement;
  if not found then
    raise exception using
      errcode = '42501', message = 'MANAGED_PORTFOLIO_ITEM_UNAVAILABLE';
  end if;

  if p_resolution = 'satisfy' then
    select * into v_result
    from public.satisfy_service_obligation_occurrence(
      v_context.client_organization_id,
      v_occurrence.id,
      p_operation_id,
      p_summary
    );
  else
    select * into v_result
    from public.waive_service_obligation_occurrence(
      v_context.client_organization_id,
      v_occurrence.id,
      p_operation_id,
      p_summary
    );
  end if;

  return query select
    v_result.status::text,
    v_occurrence.scheduled_on::date,
    v_result.replayed::boolean;
end
$$;

alter function public.managed_client_portfolio_local_date(
  text, boolean, timestamptz
) owner to postgres;
alter function public.resolve_managed_client_portfolio_provider_context()
  owner to postgres;
alter function public.get_managed_client_portfolio(integer) owner to postgres;
alter function public.enter_managed_client_portfolio_item(text) owner to postgres;
alter function public.get_managed_client_portfolio_focus(text) owner to postgres;
alter function public.resolve_managed_client_portfolio_occurrence(
  text, uuid, text, text
) owner to postgres;

revoke all on function
  public.managed_client_portfolio_local_date(text, boolean, timestamptz),
  public.resolve_managed_client_portfolio_provider_context()
from public, anon, authenticated, service_role;

revoke all on function
  public.get_managed_client_portfolio(integer),
  public.enter_managed_client_portfolio_item(text),
  public.get_managed_client_portfolio_focus(text),
  public.resolve_managed_client_portfolio_occurrence(text, uuid, text, text)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_managed_client_portfolio(integer),
  public.enter_managed_client_portfolio_item(text),
  public.get_managed_client_portfolio_focus(text),
  public.resolve_managed_client_portfolio_occurrence(text, uuid, text, text)
to authenticated;

comment on function public.get_managed_client_portfolio(integer) is
  'One bounded provider-context snapshot of authorized Service evidence across assigned managed Clients, including explicit completeness metadata and no raw identifiers.';
comment on function public.enter_managed_client_portfolio_item(text) is
  'Atomically revalidates one opaque current portfolio item before entering its managed Client context.';
comment on function public.get_managed_client_portfolio_focus(text) is
  'Revalidates active managed authority and returns one opaque, safe Service work destination.';
comment on function public.resolve_managed_client_portfolio_occurrence(
  text, uuid, text, text
) is
  'Resolves one opaque due occurrence through the authoritative occurrence command while returning no identifiers.';

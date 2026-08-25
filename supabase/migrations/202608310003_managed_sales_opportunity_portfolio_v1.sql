-- Managed Sales Opportunity Portfolio V1. This bounded provider-context
-- projection intentionally omits commercial values and private lineage.

create function public.get_managed_sales_opportunity_portfolio(
  p_limit integer default 100
)
returns table(
  item_key text,
  queue_code text,
  urgency_code text,
  responsibility_code text,
  managed_client_name text,
  party_name text,
  opportunity_title text,
  opportunity_stage public.general_sales_opportunity_stage,
  owner_name text,
  next_action text,
  next_action_due_at timestamptz,
  primary_service_name text,
  correlation_code text,
  evaluated_relationship_count integer,
  evaluated_opportunity_count integer,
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
      errcode = '22023', message = 'MANAGED_SALES_PORTFOLIO_INVALID_INPUT';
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
  for share of profile, provider, provider_membership;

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
      assignment.effective_role,
      relationship.id as relationship_id,
      relationship.client_organization_id,
      coalesce(
        public.command_center_safe_label(client_organization.name),
        'Managed client'
      ) as managed_client_name,
      client_organization.timezone,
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
    join public.organization_memberships as provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = relationship.provider_organization_id
      and provider_membership.user_id = v_user_id
      and provider_membership.status = 'active'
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
  ), scoped_opportunities as materialized (
    select opportunity.id, opportunity.organization_id
    from authorized_relationships as relationship
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = relationship.client_organization_id
      and opportunity.stage in ('new', 'qualified', 'proposal', 'decision')
    where relationship.effective_role in ('administrator', 'sales_manager')
      or opportunity.owner_assignment_id = relationship.actor_assignment_id
  ), eligible_opportunities as materialized (
    select
      relationship.actor_assignment_id,
      relationship.client_organization_id,
      relationship.managed_client_name,
      relationship.timezone,
      relationship.local_today,
      opportunity.id as opportunity_id,
      opportunity.title,
      opportunity.client_id,
      opportunity.prospect_name,
      opportunity.owner_membership_id,
      opportunity.owner_assignment_id,
      opportunity.stage,
      opportunity.next_action,
      opportunity.next_action_due_at,
      opportunity.source_managed_lead_id
    from authorized_relationships as relationship
    join public.general_sales_opportunities as opportunity
      on opportunity.organization_id = relationship.client_organization_id
      and opportunity.stage in ('new', 'qualified', 'proposal', 'decision')
    where (
        relationship.effective_role in ('administrator', 'sales_manager')
        or opportunity.owner_assignment_id = relationship.actor_assignment_id
      )
      and (
        (opportunity.owner_membership_id is not null and exists (
          select 1
          from public.organization_memberships as owner_membership
          join public.profiles as owner_profile
            on owner_profile.id = owner_membership.user_id
            and owner_profile.status = 'active'
          where owner_membership.id = opportunity.owner_membership_id
            and owner_membership.organization_id = opportunity.organization_id
            and owner_membership.status = 'active'
            and owner_membership.role in (
              'owner', 'administrator', 'sales_manager', 'salesperson'
            )
        ))
        or (opportunity.owner_assignment_id is not null and exists (
          select 1
          from public.managed_service_operator_assignments as owner_assignment
          join public.managed_service_relationships as owner_relationship
            on owner_relationship.id = owner_assignment.relationship_id
            and owner_relationship.provider_organization_id =
              owner_assignment.provider_organization_id
            and owner_relationship.client_organization_id =
              owner_assignment.client_organization_id
            and owner_relationship.status = 'active'
            and 'sales' = any(owner_relationship.scopes)
          join public.organizations as owner_provider
            on owner_provider.id = owner_assignment.provider_organization_id
            and owner_provider.status = 'active'
          join public.organization_memberships as owner_provider_membership
            on owner_provider_membership.id = owner_assignment.provider_membership_id
            and owner_provider_membership.organization_id =
              owner_assignment.provider_organization_id
            and owner_provider_membership.user_id = owner_assignment.operator_user_id
            and owner_provider_membership.status = 'active'
          join public.organization_memberships as owner_execution_membership
            on owner_execution_membership.id = owner_assignment.execution_membership_id
            and owner_execution_membership.organization_id =
              owner_assignment.client_organization_id
            and owner_execution_membership.user_id = owner_assignment.operator_user_id
            and owner_execution_membership.status = 'archived'
            and owner_execution_membership.role = owner_assignment.effective_role
          join public.profiles as owner_profile
            on owner_profile.id = owner_assignment.operator_user_id
            and owner_profile.status = 'active'
          where owner_assignment.id = opportunity.owner_assignment_id
            and owner_assignment.client_organization_id = opportunity.organization_id
            and owner_assignment.status = 'active'
            and 'sales' = any(owner_assignment.scopes)
            and owner_assignment.scopes <@ owner_relationship.scopes
            and owner_assignment.effective_role in (
              'administrator', 'sales_manager', 'salesperson'
            )
            and public.managed_service_role_permitted(
              owner_provider_membership.role, owner_assignment.effective_role
            )
        ))
      )
      and (
        opportunity.source_managed_lead_id is null
        or exists (
          select 1
          from public.managed_leads as source_lead
          where source_lead.organization_id = opportunity.organization_id
            and source_lead.id = opportunity.source_managed_lead_id
            and source_lead.stage::text = 'converted'
        )
      )
  ), opportunity_evaluation as materialized (
    select
      (select pg_catalog.count(*) from scoped_opportunities)::integer
        as scoped_count,
      pg_catalog.count(*)::integer as eligible_count
    from eligible_opportunities
  ), candidate_rows as materialized (
    select
      public.general_sales_opportunity_key(
        v_user_id, opportunity.opportunity_id,
        opportunity.client_organization_id
      ) as item_key,
      case when opportunity.stage = 'new'
        then 'human_action_required' else 'sales_action_required' end
        as queue_code,
      case
        when opportunity.next_action_due_at < v_statement_at then 'overdue'
        when pg_catalog.timezone(
          opportunity.timezone, opportunity.next_action_due_at
        )::date = opportunity.local_today then 'due_today'
        else 'upcoming'
      end as urgency_code,
      'provider_operator'::text as responsibility_code,
      opportunity.managed_client_name,
      coalesce(
        public.command_center_safe_label(client.name),
        public.command_center_safe_label(opportunity.prospect_name),
        'Prospect'
      ) as party_name,
      coalesce(
        public.command_center_safe_label(opportunity.title),
        'Sales opportunity'
      ) as opportunity_title,
      opportunity.stage as opportunity_stage,
      case
        when opportunity.owner_assignment_id = opportunity.actor_assignment_id
          then 'Current operator'
        when opportunity.owner_assignment_id is not null then 'Managed sales owner'
        else 'Client sales owner'
      end as owner_name,
      coalesce(
        public.command_center_safe_label(opportunity.next_action),
        'Sales action required'
      ) as next_action,
      opportunity.next_action_due_at,
      public.command_center_safe_label(primary_service.name)
        as primary_service_name,
      case when opportunity.source_managed_lead_id is null
        then 'standalone' else 'converted_lead' end as correlation_code,
      case when opportunity.next_action_due_at < v_statement_at then 1
        when pg_catalog.timezone(
          opportunity.timezone, opportunity.next_action_due_at
        )::date = opportunity.local_today then 2
        else 3 end as sort_class
    from eligible_opportunities as opportunity
    left join public.clients as client
      on client.organization_id = opportunity.client_organization_id
      and client.id = opportunity.client_id
    left join public.general_sales_opportunity_service_interests as primary_interest
      on primary_interest.organization_id = opportunity.client_organization_id
      and primary_interest.opportunity_id = opportunity.opportunity_id
      and primary_interest.is_primary
    left join public.service_definitions as primary_service
      on primary_service.organization_id = primary_interest.organization_id
      and primary_service.id = primary_interest.service_definition_id
    where opportunity.local_today is not null
  ), candidate_evaluation as materialized (
    select pg_catalog.count(*)::integer as candidate_count
    from candidate_rows
  ), ranked_candidates as materialized (
    select candidate.*,
      pg_catalog.row_number() over (
        order by candidate.sort_class, candidate.next_action_due_at,
          pg_catalog.lower(candidate.managed_client_name) collate pg_catalog."C",
          pg_catalog.lower(candidate.opportunity_title) collate pg_catalog."C",
          candidate.item_key collate pg_catalog."C"
      ) as ordinal
    from candidate_rows as candidate
  ), output_rows as (
    select
      candidate.item_key, candidate.queue_code, candidate.urgency_code,
      candidate.responsibility_code, candidate.managed_client_name,
      candidate.party_name, candidate.opportunity_title,
      candidate.opportunity_stage, candidate.owner_name,
      candidate.next_action, candidate.next_action_due_at,
      candidate.primary_service_name, candidate.correlation_code,
      relationship.relationship_count as evaluated_relationship_count,
      opportunity.scoped_count as evaluated_opportunity_count,
      relationship.relationship_count > 0 as is_applicable,
      candidates.candidate_count > p_limit as is_truncated,
      relationship.timezone_evaluated_count = relationship.relationship_count
        and opportunity.eligible_count = opportunity.scoped_count
        and candidates.candidate_count <= p_limit as evaluation_complete,
      candidate.ordinal
    from ranked_candidates as candidate
    cross join relationship_evaluation as relationship
    cross join opportunity_evaluation as opportunity
    cross join candidate_evaluation as candidates
    where candidate.ordinal <= p_limit

    union all

    select
      null::text, null::text, null::text, null::text, null::text,
      null::text, null::text, null::public.general_sales_opportunity_stage,
      null::text, null::text, null::timestamptz, null::text, null::text,
      relationship.relationship_count, opportunity.scoped_count,
      relationship.relationship_count > 0, false,
      relationship.timezone_evaluated_count = relationship.relationship_count
        and opportunity.eligible_count = opportunity.scoped_count,
      1::bigint
    from relationship_evaluation as relationship
    cross join opportunity_evaluation as opportunity
    cross join candidate_evaluation as candidates
    where candidates.candidate_count = 0
  )
  select
    output.item_key, output.queue_code, output.urgency_code,
    output.responsibility_code, output.managed_client_name,
    output.party_name, output.opportunity_title, output.opportunity_stage,
    output.owner_name, output.next_action, output.next_action_due_at,
    output.primary_service_name, output.correlation_code,
    output.evaluated_relationship_count, output.evaluated_opportunity_count,
    output.is_applicable, output.is_truncated, output.evaluation_complete
  from output_rows as output
  order by output.ordinal;
end
$$;

create function public.update_general_sales_opportunity_detail(
  p_org_id uuid, p_opportunity_key text, p_operation_id uuid,
  p_expected_version bigint, p_owner_key text,
  p_next_action text, p_next_action_due_at timestamptz,
  p_primary_service_key text, p_additional_service_keys text[],
  p_estimated_value_cents text, p_currency text
)
returns table(
  opportunity_key text,
  opportunity_stage public.general_sales_opportunity_stage,
  opportunity_version bigint,
  replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record;
  v_existing public.general_sales_opportunity_operations;
  v_opportunity public.general_sales_opportunities;
  v_owner record;
  v_action text;
  v_currency text;
  v_value bigint;
  v_can_manage_value boolean;
  v_primary_id uuid;
  v_service_id uuid;
  v_additional_ids uuid[] := array[]::uuid[];
  v_requested_ids uuid[] := array[]::uuid[];
  v_all_service_ids uuid[] := array[]::uuid[];
  v_service_names text[] := array[]::text[];
  v_key text;
  v_fingerprint text;
  v_event_id uuid;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_general_sales_actor_context(p_org_id);
  v_can_manage_value := v_actor.effective_role in (
    'owner', 'administrator', 'sales_manager'
  );
  if p_opportunity_key is null
    or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operation_id is null or p_expected_version is null
    or p_expected_version < 1 or p_next_action_due_at is null
  then
    raise exception using
      errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  v_action := public.canonical_general_sales_text(p_next_action, 500, true);

  if not v_can_manage_value then
    if p_estimated_value_cents is not null or p_currency is not null then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
  elsif p_estimated_value_cents is null then
    if p_currency is not null then
      raise exception using
        errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
    end if;
  else
    if p_estimated_value_cents !~ '^(0|[1-9][0-9]{0,11})$' then
      raise exception using
        errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
    end if;
    v_value := p_estimated_value_cents::bigint;
    if v_value > 100000000000 then
      raise exception using
        errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
    end if;
    v_currency := pg_catalog.upper(pg_catalog.btrim(p_currency));
  end if;

  if p_additional_service_keys is null then
    p_additional_service_keys := array[]::text[];
  end if;
  if pg_catalog.cardinality(p_additional_service_keys) > 20
    or pg_catalog.array_position(p_additional_service_keys, null) is not null
  then
    raise exception using
      errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  v_fingerprint := public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.general-sales-command.v1', 'detail-update', p_opportunity_key,
    p_expected_version, p_owner_key, v_action, p_next_action_due_at,
    p_primary_service_key, p_additional_service_keys,
    case when v_can_manage_value then v_value::text else 'preserve' end,
    case when v_can_manage_value then v_currency else 'preserve' end
  ));
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );

  select opportunity.* into v_opportunity
  from public.general_sales_opportunities as opportunity
  where opportunity.organization_id = p_org_id
    and public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ) = p_opportunity_key
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed
        and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed
        and opportunity.owner_assignment_id = v_actor.assignment_id))
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select * into v_existing
  from public.general_sales_opportunity_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.opportunity_id <> v_opportunity.id
      or v_existing.operation_type <> 'update'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using
        errcode = '23505', message = 'GENERAL_SALES_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing.result_snapshot->>'opportunity_key',
      (v_existing.result_snapshot->>'stage')::public.general_sales_opportunity_stage,
      (v_existing.result_snapshot->>'version')::bigint, true;
    return;
  end if;
  if v_opportunity.version <> p_expected_version then
    raise exception using
      errcode = '40001', message = 'GENERAL_SALES_STALE_VERSION';
  end if;
  if v_opportunity.stage in ('won', 'lost') then
    raise exception using
      errcode = '55000', message = 'GENERAL_SALES_INVALID_TRANSITION';
  end if;
  if not v_can_manage_value then
    v_value := v_opportunity.estimated_value_cents;
    v_currency := v_opportunity.currency;
  end if;
  perform 1
  from public.organizations as organization
  where organization.id = p_org_id and organization.status = 'active'
    and (v_value is null or organization.default_currency = v_currency)
  for share;
  if not found then
    raise exception using
      errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  select * into v_owner
  from public.resolve_general_sales_owner(
    p_org_id, p_owner_key, v_actor.actor_user_id, v_actor.effective_role,
    v_actor.is_managed, v_actor.relationship_id, v_actor.assignment_id
  );

  if p_primary_service_key is not null then
    select service.id into v_primary_id
    from public.service_definitions as service
    where service.organization_id = p_org_id and service.status = 'active'
      and public.general_sales_service_key(
        v_actor.actor_user_id, service.id, p_org_id
      ) = p_primary_service_key
    for share;
    if not found then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
  end if;
  foreach v_key in array p_additional_service_keys loop
    select service.id into v_service_id
    from public.service_definitions as service
    where service.organization_id = p_org_id and service.status = 'active'
      and public.general_sales_service_key(
        v_actor.actor_user_id, service.id, p_org_id
      ) = v_key
    for share;
    if not found or v_service_id = v_primary_id
      or v_service_id = any(v_additional_ids)
    then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
    v_additional_ids := pg_catalog.array_append(v_additional_ids, v_service_id);
  end loop;
  if v_primary_id is not null then
    v_requested_ids := pg_catalog.array_append(v_requested_ids, v_primary_id);
  end if;
  v_requested_ids := v_requested_ids || v_additional_ids;
  select
    coalesce(pg_catalog.array_agg(service_id order by
      service_id = v_primary_id desc,
      pg_catalog.lower(service.name), service_id), array[]::uuid[]),
    coalesce(pg_catalog.array_agg(
      public.command_center_safe_label(service.name) order by
      service_id = v_primary_id desc,
      pg_catalog.lower(service.name), service_id), array[]::text[])
  into v_all_service_ids, v_service_names
  from pg_catalog.unnest(v_requested_ids) as service_id
  join public.service_definitions as service
    on service.organization_id = p_org_id and service.id = service_id;

  perform pg_catalog.set_config('atlas.general_sales_mutation', 'allowed', true);
  update public.general_sales_opportunities as opportunity
  set owner_membership_id = v_owner.owner_membership_id,
      owner_assignment_id = v_owner.owner_assignment_id,
      owner_relationship_id = v_owner.owner_relationship_id,
      owner_provider_organization_id = v_owner.owner_provider_organization_id,
      next_action = v_action, next_action_due_at = p_next_action_due_at,
      estimated_value_cents = v_value, currency = v_currency,
      version = opportunity.version + 1,
      updated_at = pg_catalog.transaction_timestamp()
  where opportunity.organization_id = p_org_id
    and opportunity.id = v_opportunity.id
  returning opportunity.* into v_opportunity;
  perform pg_catalog.set_config('atlas.general_sales_mutation', '', true);

  perform pg_catalog.set_config(
    'atlas.general_sales_service_mutation', 'allowed', true
  );
  delete from public.general_sales_opportunity_service_interests as interest
  where interest.organization_id = p_org_id
    and interest.opportunity_id = v_opportunity.id;
  perform pg_catalog.set_config(
    'atlas.general_sales_service_mutation', '', true
  );
  if v_primary_id is not null then
    insert into public.general_sales_opportunity_service_interests(
      organization_id, opportunity_id, service_definition_id, is_primary
    ) values (p_org_id, v_opportunity.id, v_primary_id, true);
  end if;
  insert into public.general_sales_opportunity_service_interests(
    organization_id, opportunity_id, service_definition_id, is_primary
  ) select p_org_id, v_opportunity.id, service_id, false
  from pg_catalog.unnest(v_additional_ids) as service_id;

  insert into public.general_sales_opportunity_events(
    organization_id, opportunity_id, actor_user_id, actor_membership_id,
    actor_assignment_id, event_type, resulting_stage, resulting_owner_name,
    resulting_next_action, resulting_next_action_due_at, opportunity_version,
    resulting_owner_membership_id, resulting_owner_assignment_id,
    resulting_owner_relationship_id, resulting_owner_provider_organization_id,
    resulting_primary_service_definition_id,
    resulting_service_definition_ids, resulting_service_names,
    resulting_estimated_value_cents, resulting_currency
  ) values (
    p_org_id, v_opportunity.id, v_actor.actor_user_id,
    v_actor.actor_membership_id, v_actor.assignment_id, 'updated',
    v_opportunity.stage, v_owner.owner_name, v_opportunity.next_action,
    v_opportunity.next_action_due_at, v_opportunity.version,
    v_owner.owner_membership_id, v_owner.owner_assignment_id,
    v_owner.owner_relationship_id, v_owner.owner_provider_organization_id,
    v_primary_id, v_all_service_ids, v_service_names, v_value, v_currency
  ) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object(
    'opportunity_key', p_opportunity_key,
    'stage', v_opportunity.stage, 'version', v_opportunity.version
  );
  insert into public.general_sales_opportunity_operations(
    organization_id, operation_id, opportunity_id, actor_user_id,
    operation_type, request_fingerprint_sha256_checksum,
    event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, v_opportunity.id, v_actor.actor_user_id,
    'update', v_fingerprint, v_event_id, v_snapshot
  );
  if v_actor.is_managed then
    insert into public.managed_service_events(
      event_kind, actor_user_id, provider_organization_id,
      client_organization_id, relationship_id, assignment_id, scope, action
    ) values (
      'delegated_mutation', v_actor.actor_user_id,
      v_actor.provider_organization_id, p_org_id, v_actor.relationship_id,
      v_actor.assignment_id, 'sales',
      'update_general_sales_opportunity_detail'
    );
  end if;
  return query select p_opportunity_key, v_opportunity.stage,
    v_opportunity.version, false;
end
$$;

create function public.get_general_sales_client_opportunities(
  p_org_id uuid, p_client_id uuid, p_limit integer default 100
)
returns table(
  opportunity_key text, title text,
  opportunity_stage public.general_sales_opportunity_stage,
  owner_name text, next_action text, next_action_due_at timestamptz,
  local_due_on date, urgency_code text, primary_service_name text,
  estimated_value_cents text, currency text, can_view_value boolean,
  opportunity_version bigint, evaluated_opportunity_count integer,
  is_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record;
  v_count integer;
  v_owner_incomplete boolean;
  v_timezone text;
  v_local_today date;
  v_can_view_value boolean;
begin
  if p_client_id is null or p_limit is null or p_limit not between 1 and 200 then
    raise exception using
      errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  select * into v_actor
  from public.resolve_general_sales_actor_context(p_org_id);
  if (not v_actor.is_managed
      and v_actor.effective_role not in ('owner', 'administrator'))
    or (v_actor.is_managed and not exists (
      select 1
      from public.managed_service_operator_assignments as assignment
      join public.managed_service_relationships as relationship
        on relationship.id = assignment.relationship_id
        and relationship.provider_organization_id =
          assignment.provider_organization_id
        and relationship.client_organization_id =
          assignment.client_organization_id
        and relationship.status = 'active'
        and 'sales' = any(relationship.scopes)
      join public.organizations as provider
        on provider.id = assignment.provider_organization_id
        and provider.status = 'active'
      join public.organization_memberships as provider_membership
        on provider_membership.id = assignment.provider_membership_id
        and provider_membership.organization_id =
          assignment.provider_organization_id
        and provider_membership.user_id = assignment.operator_user_id
        and provider_membership.status = 'active'
      join public.organization_memberships as execution_membership
        on execution_membership.id = assignment.execution_membership_id
        and execution_membership.organization_id = p_org_id
        and execution_membership.user_id = assignment.operator_user_id
        and execution_membership.status = 'archived'
        and execution_membership.role = assignment.effective_role
      join public.profiles as profile
        on profile.id = assignment.operator_user_id
        and profile.status = 'active'
        and profile.active_organization_id = p_org_id
        and profile.active_managed_service_assignment_id = assignment.id
      where assignment.id = v_actor.assignment_id
        and assignment.operator_user_id = v_actor.actor_user_id
        and assignment.provider_organization_id = v_actor.provider_organization_id
        and assignment.client_organization_id = p_org_id
        and assignment.relationship_id = v_actor.relationship_id
        and assignment.status = 'active'
        and 'sales' = any(assignment.scopes)
        and assignment.scopes <@ relationship.scopes
        and assignment.effective_role = v_actor.effective_role
        and assignment.effective_role in (
          'administrator', 'sales_manager', 'salesperson'
        )
        and public.managed_service_role_permitted(
          provider_membership.role, assignment.effective_role
        )
    ))
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_can_view_value := v_actor.effective_role in (
    'owner', 'administrator', 'sales_manager'
  );
  select organization.timezone,
    case when organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names
      where name = organization.timezone
    ) then pg_catalog.timezone(
      organization.timezone, pg_catalog.statement_timestamp()
    )::date end
  into v_timezone, v_local_today
  from public.organizations as organization
  join public.clients as client
    on client.organization_id = organization.id
    and client.id = p_client_id and client.status = 'active'
  where organization.id = p_org_id and organization.status = 'active';
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select pg_catalog.count(*)::integer,
    coalesce(pg_catalog.bool_or(
      opportunity.stage not in ('won', 'lost') and not (
        (opportunity.owner_membership_id is not null and exists (
          select 1 from public.organization_memberships as membership
          join public.profiles as profile
            on profile.id = membership.user_id and profile.status = 'active'
          where membership.id = opportunity.owner_membership_id
            and membership.organization_id = p_org_id
            and membership.status = 'active'
            and membership.role in (
              'owner', 'administrator', 'sales_manager', 'salesperson'
            )))
        or (opportunity.owner_assignment_id is not null and exists (
          select 1
          from public.managed_service_operator_assignments as assignment
          join public.managed_service_relationships as relationship
            on relationship.id = assignment.relationship_id
            and relationship.provider_organization_id =
              assignment.provider_organization_id
            and relationship.client_organization_id =
              assignment.client_organization_id
            and relationship.status = 'active'
            and 'sales' = any(relationship.scopes)
          join public.organizations as provider
            on provider.id = assignment.provider_organization_id
            and provider.status = 'active'
          join public.organization_memberships as provider_membership
            on provider_membership.id = assignment.provider_membership_id
            and provider_membership.organization_id =
              assignment.provider_organization_id
            and provider_membership.user_id = assignment.operator_user_id
            and provider_membership.status = 'active'
          join public.organization_memberships as execution_membership
            on execution_membership.id = assignment.execution_membership_id
            and execution_membership.organization_id =
              assignment.client_organization_id
            and execution_membership.user_id = assignment.operator_user_id
            and execution_membership.status = 'archived'
            and execution_membership.role = assignment.effective_role
          join public.profiles as profile
            on profile.id = assignment.operator_user_id
            and profile.status = 'active'
          where assignment.id = opportunity.owner_assignment_id
            and assignment.client_organization_id = p_org_id
            and assignment.status = 'active'
            and 'sales' = any(assignment.scopes)
            and assignment.scopes <@ relationship.scopes
            and assignment.effective_role in (
              'administrator', 'sales_manager', 'salesperson'
            )
            and public.managed_service_role_permitted(
              provider_membership.role, assignment.effective_role
            )))
      )), false)
  into v_count, v_owner_incomplete
  from public.general_sales_opportunities as opportunity
  where opportunity.organization_id = p_org_id
    and opportunity.client_id = p_client_id
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed
        and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed
        and opportunity.owner_assignment_id = v_actor.assignment_id));

  return query
  select public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id),
    coalesce(public.command_center_safe_label(opportunity.title),
      'Sales opportunity'), opportunity.stage,
    case when v_owner_incomplete then 'Owner unavailable' else
      coalesce(public.general_sales_owner_name(
        opportunity.owner_membership_id, opportunity.owner_assignment_id
      ), 'Owner unavailable') end,
    opportunity.next_action, opportunity.next_action_due_at,
    case when v_local_today is not null
      and opportunity.next_action_due_at is not null
      then pg_catalog.timezone(v_timezone, opportunity.next_action_due_at)::date end,
    case when opportunity.stage in ('won', 'lost') then 'terminal'
      when opportunity.next_action_due_at < pg_catalog.statement_timestamp()
        then 'overdue'
      when v_local_today is not null and pg_catalog.timezone(
        v_timezone, opportunity.next_action_due_at
      )::date = v_local_today then 'due_today'
      else 'upcoming' end,
    public.command_center_safe_label(primary_service.name),
    case when v_can_view_value then opportunity.estimated_value_cents::text end,
    case when v_can_view_value then opportunity.currency end,
    v_can_view_value, opportunity.version, v_count, v_count > p_limit,
    v_local_today is not null and not v_owner_incomplete and v_count <= p_limit
  from public.general_sales_opportunities as opportunity
  left join public.general_sales_opportunity_service_interests as primary_interest
    on primary_interest.organization_id = p_org_id
    and primary_interest.opportunity_id = opportunity.id
    and primary_interest.is_primary
  left join public.service_definitions as primary_service
    on primary_service.organization_id = primary_interest.organization_id
    and primary_service.id = primary_interest.service_definition_id
  where opportunity.organization_id = p_org_id
    and opportunity.client_id = p_client_id
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed
        and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed
        and opportunity.owner_assignment_id = v_actor.assignment_id))
  order by opportunity.stage in ('won', 'lost'),
    opportunity.next_action_due_at nulls last,
    opportunity.created_at, opportunity.id
  limit p_limit;
  if not found then
    return query select null::text, null::text,
      null::public.general_sales_opportunity_stage,
      null::text, null::text, null::timestamptz,
      null::date, null::text, null::text,
      null::text, null::text, v_can_view_value,
      null::bigint, v_count, v_count > p_limit,
      v_local_today is not null and not v_owner_incomplete and v_count <= p_limit;
  end if;
end
$$;

create function public.enter_managed_sales_opportunity_portfolio_item(
  p_item_key text
)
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
      message = 'MANAGED_SALES_OPPORTUNITY_ITEM_UNAVAILABLE';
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
      message = 'MANAGED_SALES_OPPORTUNITY_ITEM_UNAVAILABLE';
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
  join public.general_sales_opportunities as opportunity
    on opportunity.organization_id = relationship.client_organization_id
    and opportunity.stage in ('new', 'qualified', 'proposal', 'decision')
    and opportunity.next_action is not null
    and opportunity.next_action_due_at is not null
    and public.general_sales_opportunity_key(
      v_user_id, opportunity.id, relationship.client_organization_id
    ) = p_item_key
    and (
      assignment.effective_role in ('administrator', 'sales_manager')
      or opportunity.owner_assignment_id = assignment.id
    )
  where assignment.operator_user_id = v_user_id
    and assignment.provider_organization_id = v_provider_organization_id
    and assignment.status = 'active'
    and 'sales' = any(assignment.scopes)
    and assignment.scopes <@ relationship.scopes
    and assignment.effective_role in (
      'administrator', 'sales_manager', 'salesperson'
    )
    and public.managed_service_role_permitted(
      v_provider_role, assignment.effective_role
    )
    and (
      (opportunity.owner_membership_id is not null and exists (
        select 1
        from public.organization_memberships as owner_membership
        join public.profiles as owner_profile
          on owner_profile.id = owner_membership.user_id
          and owner_profile.status = 'active'
        where owner_membership.id = opportunity.owner_membership_id
          and owner_membership.organization_id = opportunity.organization_id
          and owner_membership.status = 'active'
          and owner_membership.role in (
            'owner', 'administrator', 'sales_manager', 'salesperson'
          )
      ))
      or (opportunity.owner_assignment_id is not null and exists (
        select 1
        from public.managed_service_operator_assignments as owner_assignment
        join public.managed_service_relationships as owner_relationship
          on owner_relationship.id = owner_assignment.relationship_id
          and owner_relationship.provider_organization_id =
            owner_assignment.provider_organization_id
          and owner_relationship.client_organization_id =
            owner_assignment.client_organization_id
          and owner_relationship.status = 'active'
          and 'sales' = any(owner_relationship.scopes)
        join public.organizations as owner_provider
          on owner_provider.id = owner_assignment.provider_organization_id
          and owner_provider.status = 'active'
        join public.organization_memberships as owner_provider_membership
          on owner_provider_membership.id = owner_assignment.provider_membership_id
          and owner_provider_membership.organization_id =
            owner_assignment.provider_organization_id
          and owner_provider_membership.user_id = owner_assignment.operator_user_id
          and owner_provider_membership.status = 'active'
        join public.organization_memberships as owner_execution_membership
          on owner_execution_membership.id = owner_assignment.execution_membership_id
          and owner_execution_membership.organization_id =
            owner_assignment.client_organization_id
          and owner_execution_membership.user_id = owner_assignment.operator_user_id
          and owner_execution_membership.status = 'archived'
          and owner_execution_membership.role = owner_assignment.effective_role
        join public.profiles as owner_profile
          on owner_profile.id = owner_assignment.operator_user_id
          and owner_profile.status = 'active'
        where owner_assignment.id = opportunity.owner_assignment_id
          and owner_assignment.client_organization_id = opportunity.organization_id
          and owner_assignment.status = 'active'
          and 'sales' = any(owner_assignment.scopes)
          and owner_assignment.scopes <@ owner_relationship.scopes
          and owner_assignment.effective_role in (
            'administrator', 'sales_manager', 'salesperson'
          )
          and public.managed_service_role_permitted(
            owner_provider_membership.role, owner_assignment.effective_role
          )
      ))
    )
    and (
      opportunity.source_managed_lead_id is null
      or exists (
        select 1
        from public.managed_leads as source_lead
        where source_lead.organization_id = opportunity.organization_id
          and source_lead.id = opportunity.source_managed_lead_id
          and source_lead.stage::text = 'converted'
      )
    )
  for update of assignment, relationship, client_organization,
    provider_membership, execution_membership, opportunity;
  if v_assignment.id is null then
    raise exception using errcode = '42501',
      message = 'MANAGED_SALES_OPPORTUNITY_ITEM_UNAVAILABLE';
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
      message = 'MANAGED_SALES_OPPORTUNITY_ITEM_UNAVAILABLE';
  end if;

  return query select p_item_key, 'general_sales_opportunity'::text;
end
$$;

alter function public.get_managed_sales_opportunity_portfolio(integer)
  owner to postgres;
alter function public.enter_managed_sales_opportunity_portfolio_item(text)
  owner to postgres;

revoke all on function
  public.get_managed_sales_opportunity_portfolio(integer),
  public.enter_managed_sales_opportunity_portfolio_item(text)
from public, anon, authenticated, service_role;
grant execute on function
  public.get_managed_sales_opportunity_portfolio(integer),
  public.enter_managed_sales_opportunity_portfolio_item(text)
to authenticated;

comment on function public.get_managed_sales_opportunity_portfolio(integer) is
  'Bounded provider-context General Sales next-action projection with explicit applicability and completeness.';
comment on function public.enter_managed_sales_opportunity_portfolio_item(text) is
  'Atomically selects the exact authorized managed Client for current General Sales Opportunity attention.';

-- Same-stage detail updates append complete immutable snapshots. Older event
-- rows remain valid evidence with unavailable detail keys.
alter table public.general_sales_opportunity_events
  add column resulting_owner_membership_id uuid,
  add column resulting_owner_assignment_id uuid,
  add column resulting_owner_relationship_id uuid,
  add column resulting_owner_provider_organization_id uuid,
  add column resulting_primary_service_definition_id uuid,
  add column resulting_service_definition_ids uuid[],
  add column resulting_service_names text[],
  add column resulting_estimated_value_cents bigint,
  add column resulting_currency text,
  add constraint general_sales_events_detail_owner_check check (
    (resulting_owner_membership_id is null
      and resulting_owner_assignment_id is null
      and resulting_owner_relationship_id is null
      and resulting_owner_provider_organization_id is null)
    or (resulting_owner_membership_id is not null
      and resulting_owner_assignment_id is null
      and resulting_owner_relationship_id is null
      and resulting_owner_provider_organization_id is null)
    or (resulting_owner_membership_id is null
      and resulting_owner_assignment_id is not null
      and resulting_owner_relationship_id is not null
      and resulting_owner_provider_organization_id is not null)
  ),
  add constraint general_sales_events_detail_value_check check (
    (resulting_estimated_value_cents is null and resulting_currency is null)
    or (resulting_estimated_value_cents between 0 and 100000000000
      and resulting_currency ~ '^[A-Z]{3}$')
  ),
  add constraint general_sales_events_detail_services_check check (
    (resulting_service_definition_ids is null
      and resulting_service_names is null
      and resulting_primary_service_definition_id is null)
    or (resulting_service_definition_ids is not null
      and resulting_service_names is not null
      and pg_catalog.cardinality(resulting_service_definition_ids)
        = pg_catalog.cardinality(resulting_service_names)
      and pg_catalog.cardinality(resulting_service_definition_ids) <= 21
      and pg_catalog.array_position(resulting_service_definition_ids, null) is null
      and (resulting_primary_service_definition_id is null
        or resulting_primary_service_definition_id
          = any(resulting_service_definition_ids)))
  ),
  add constraint general_sales_events_detail_owner_membership_fk
    foreign key (organization_id, resulting_owner_membership_id)
    references public.organization_memberships(organization_id, id),
  add constraint general_sales_events_detail_owner_assignment_fk foreign key (
    resulting_owner_assignment_id, resulting_owner_relationship_id,
    resulting_owner_provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments (
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  add constraint general_sales_events_detail_primary_service_fk foreign key (
    organization_id, resulting_primary_service_definition_id
  ) references public.service_definitions(organization_id, id);

create or replace function public.guard_general_sales_opportunity_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE'
    or pg_catalog.current_setting('atlas.general_sales_mutation', true) <> 'allowed'
    or new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.title is distinct from old.title
    or new.source_type is distinct from old.source_type
    or new.source_managed_lead_id is distinct from old.source_managed_lead_id
    or new.client_id is distinct from old.client_id
    or new.prospect_name is distinct from old.prospect_name
    or new.created_by_membership_id is distinct from old.created_by_membership_id
    or new.created_by_assignment_id is distinct from old.created_by_assignment_id
    or new.created_by_relationship_id is distinct from old.created_by_relationship_id
    or new.created_by_provider_organization_id is distinct from
      old.created_by_provider_organization_id
    or new.created_at is distinct from old.created_at
    or new.version <> old.version + 1
    or old.stage in ('won', 'lost')
  then
    raise exception using
      errcode = '55000', message = 'GENERAL_SALES_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

create function public.guard_general_sales_service_interest_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op <> 'DELETE'
    or pg_catalog.current_setting(
      'atlas.general_sales_service_mutation', true
    ) is distinct from 'allowed'
  then
    raise exception using
      errcode = '55000', message = 'GENERAL_SALES_INVARIANT_FAILURE';
  end if;
  return old;
end
$$;

drop trigger general_sales_service_interests_reject_mutation
  on public.general_sales_opportunity_service_interests;
create trigger general_sales_service_interests_reject_mutation
before update or delete on public.general_sales_opportunity_service_interests
for each row execute function public.guard_general_sales_service_interest_mutation();

drop function public.get_general_sales_opportunity_detail(uuid, text);
create function public.get_general_sales_opportunity_detail(
  p_org_id uuid, p_opportunity_key text
)
returns table(
  opportunity_key text, title text, party_kind text, party_name text,
  stage public.general_sales_opportunity_stage,
  owner_key text, owner_name text,
  next_action text, next_action_due_at timestamptz,
  local_due_on date, urgency_code text,
  primary_service_key text, primary_service_name text,
  additional_service_keys text[], service_names text[],
  estimated_value_cents text, currency text, can_view_value boolean,
  version bigint, source_type public.general_sales_opportunity_source_type,
  source_lead_key text, source_lead_label text,
  valid_transitions text[], blockers text[],
  event_type text, event_stage public.general_sales_opportunity_stage,
  event_owner_key text, event_owner_name text,
  event_next_action text, event_next_action_due_at timestamptz,
  event_primary_service_key text, event_service_keys text[],
  event_service_names text[], event_estimated_value_cents text,
  event_currency text, event_version bigint,
  event_occurred_at timestamptz, history_count integer,
  history_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record;
  v_opportunity public.general_sales_opportunities;
  v_history_count integer;
  v_timezone text;
  v_local_today date;
  v_owner_key text;
  v_owner_available boolean;
  v_services_available boolean;
  v_source_safe boolean;
  v_can_view_value boolean;
begin
  if p_opportunity_key is null
    or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
  then
    raise exception using
      errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  select * into v_actor
  from public.resolve_general_sales_actor_context(p_org_id);
  v_can_view_value := v_actor.effective_role in (
    'owner', 'administrator', 'sales_manager'
  );

  select opportunity.* into v_opportunity
  from public.general_sales_opportunities as opportunity
  where opportunity.organization_id = p_org_id
    and public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ) = p_opportunity_key
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed
        and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed
        and opportunity.owner_assignment_id = v_actor.assignment_id));
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select organization.timezone,
    case when organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names
      where name = organization.timezone
    ) then pg_catalog.timezone(
      organization.timezone, pg_catalog.statement_timestamp()
    )::date end
  into v_timezone, v_local_today
  from public.organizations as organization
  where organization.id = p_org_id and organization.status = 'active';

  if v_actor.is_managed and v_opportunity.owner_assignment_id is not null
    and v_opportunity.owner_relationship_id = v_actor.relationship_id
    and v_opportunity.owner_provider_organization_id
      = v_actor.provider_organization_id
  then
    v_owner_key := public.general_sales_owner_key(
      v_actor.actor_user_id, v_opportunity.owner_assignment_id,
      v_opportunity.owner_relationship_id, true
    );
  elsif not v_actor.is_managed and v_opportunity.owner_membership_id is not null then
    v_owner_key := public.general_sales_owner_key(
      v_actor.actor_user_id, v_opportunity.owner_membership_id,
      p_org_id, false
    );
  end if;
  v_owner_available := v_owner_key is not null and exists (
    select 1 from public.get_general_sales_opportunity_owners(p_org_id) as owner
    where owner.owner_key = v_owner_key
  );
  select not exists (
    select 1
    from public.general_sales_opportunity_service_interests as interest
    left join public.service_definitions as service
      on service.organization_id = interest.organization_id
      and service.id = interest.service_definition_id
      and service.status = 'active'
    where interest.organization_id = p_org_id
      and interest.opportunity_id = v_opportunity.id
      and service.id is null
  ) into v_services_available;
  v_source_safe := v_opportunity.source_managed_lead_id is not null and exists (
    select 1 from public.managed_leads as lead
    where lead.organization_id = p_org_id
      and lead.id = v_opportunity.source_managed_lead_id
      and lead.stage::text = 'converted'
      and ((v_actor.is_managed
          and lead.provider_organization_id = v_actor.provider_organization_id
          and lead.managed_relationship_id = v_actor.relationship_id
          and (v_actor.effective_role in ('administrator', 'sales_manager')
            or lead.assigned_assignment_id = v_actor.assignment_id))
        or (not v_actor.is_managed
          and v_actor.effective_role in ('owner', 'administrator')))
  );
  select pg_catalog.count(*)::integer into v_history_count
  from public.general_sales_opportunity_events as event
  where event.organization_id = p_org_id
    and event.opportunity_id = v_opportunity.id;

  return query
  select
    p_opportunity_key,
    coalesce(public.command_center_safe_label(v_opportunity.title),
      'Sales opportunity'),
    case when v_opportunity.client_id is null then 'prospect' else 'client' end,
    coalesce(public.command_center_safe_label(client.name),
      public.command_center_safe_label(v_opportunity.prospect_name), 'Prospect'),
    v_opportunity.stage,
    case when v_owner_available then v_owner_key end,
    case when v_owner_available then coalesce(public.general_sales_owner_name(
      v_opportunity.owner_membership_id,
      v_opportunity.owner_assignment_id
    ), 'Owner unavailable') else 'Owner unavailable' end,
    v_opportunity.next_action, v_opportunity.next_action_due_at,
    case when v_local_today is not null
      and v_opportunity.next_action_due_at is not null
      then pg_catalog.timezone(
        v_timezone, v_opportunity.next_action_due_at
      )::date end,
    case
      when v_opportunity.stage in ('won', 'lost') then 'terminal'
      when v_opportunity.next_action_due_at < pg_catalog.statement_timestamp()
        then 'overdue'
      when v_local_today is not null and pg_catalog.timezone(
        v_timezone, v_opportunity.next_action_due_at
      )::date = v_local_today then 'due_today'
      else 'upcoming'
    end,
    case when primary_interest.service_definition_id is not null then
      public.general_sales_service_key(
        v_actor.actor_user_id, primary_interest.service_definition_id, p_org_id
      ) end,
    public.command_center_safe_label(primary_service.name),
    (select pg_catalog.array_agg(
        public.general_sales_service_key(
          v_actor.actor_user_id, interest.service_definition_id, p_org_id
        ) order by pg_catalog.lower(service.name), interest.service_definition_id)
      from public.general_sales_opportunity_service_interests as interest
      join public.service_definitions as service
        on service.organization_id = interest.organization_id
        and service.id = interest.service_definition_id
      where interest.organization_id = p_org_id
        and interest.opportunity_id = v_opportunity.id
        and not interest.is_primary),
    (select pg_catalog.array_agg(
        public.command_center_safe_label(service.name)
        order by interest.is_primary desc,
          pg_catalog.lower(service.name), interest.service_definition_id)
      from public.general_sales_opportunity_service_interests as interest
      join public.service_definitions as service
        on service.organization_id = interest.organization_id
        and service.id = interest.service_definition_id
      where interest.organization_id = p_org_id
        and interest.opportunity_id = v_opportunity.id),
    case when v_can_view_value then v_opportunity.estimated_value_cents::text end,
    case when v_can_view_value then v_opportunity.currency end,
    v_can_view_value, v_opportunity.version, v_opportunity.source_type,
    case when v_source_safe then public.managed_lead_key(
      v_actor.actor_user_id, v_opportunity.source_managed_lead_id, p_org_id
    ) end,
    case when v_source_safe
      then public.command_center_safe_label(source_lead.business_name) end,
    case v_opportunity.stage
      when 'new' then array['qualified', 'lost']::text[]
      when 'qualified' then array['proposal', 'lost']::text[]
      when 'proposal' then array['decision', 'lost']::text[]
      when 'decision' then case when v_opportunity.client_id is null
        then array['lost']::text[] else array['won', 'lost']::text[] end
      else array[]::text[]
    end,
    pg_catalog.array_remove(array[
      case when v_opportunity.stage in ('won', 'lost') then 'terminal' end,
      case when v_opportunity.stage = 'decision' and v_opportunity.client_id is null
        then 'client_required_for_won' end,
      case when not v_owner_available then 'owner_unavailable' end,
      case when not v_services_available then 'service_unavailable' end,
      case when v_local_today is null then 'timezone_unavailable' end
    ]::text[], null),
    event.event_type, event.resulting_stage,
    case
      when event.resulting_owner_assignment_id is not null
        and v_actor.is_managed
        and event.resulting_owner_relationship_id = v_actor.relationship_id
        and event.resulting_owner_provider_organization_id
          = v_actor.provider_organization_id
      then public.general_sales_owner_key(
        v_actor.actor_user_id, event.resulting_owner_assignment_id,
        event.resulting_owner_relationship_id, true)
      when event.resulting_owner_membership_id is not null
        and not v_actor.is_managed
      then public.general_sales_owner_key(
        v_actor.actor_user_id, event.resulting_owner_membership_id,
        p_org_id, false)
    end,
    event.resulting_owner_name, event.resulting_next_action,
    event.resulting_next_action_due_at,
    case when event.resulting_primary_service_definition_id is not null then
      public.general_sales_service_key(
        v_actor.actor_user_id,
        event.resulting_primary_service_definition_id, p_org_id) end,
    (select pg_catalog.array_agg(public.general_sales_service_key(
        v_actor.actor_user_id, service_id, p_org_id) order by service_id)
      from pg_catalog.unnest(
        event.resulting_service_definition_ids
      ) as service_id),
    event.resulting_service_names,
    case when v_can_view_value
      then event.resulting_estimated_value_cents::text end,
    case when v_can_view_value then event.resulting_currency end,
    event.opportunity_version, event.occurred_at,
    v_history_count, v_history_count > 100,
    v_history_count <= 100 and v_local_today is not null
      and v_owner_available and v_services_available
  from (select 1) as singleton
  left join public.clients as client
    on client.organization_id = p_org_id
    and client.id = v_opportunity.client_id
  left join public.managed_leads as source_lead
    on source_lead.organization_id = p_org_id
    and source_lead.id = v_opportunity.source_managed_lead_id
    and v_source_safe
  left join public.general_sales_opportunity_service_interests as primary_interest
    on primary_interest.organization_id = p_org_id
    and primary_interest.opportunity_id = v_opportunity.id
    and primary_interest.is_primary
  left join public.service_definitions as primary_service
    on primary_service.organization_id = primary_interest.organization_id
    and primary_service.id = primary_interest.service_definition_id
  left join lateral (
    select history.*
    from public.general_sales_opportunity_events as history
    where history.organization_id = p_org_id
      and history.opportunity_id = v_opportunity.id
    order by history.opportunity_version desc, history.id desc
    limit 100
  ) as event on true
  order by event.opportunity_version desc nulls last,
    event.id desc nulls last;
end
$$;

alter function public.guard_general_sales_opportunity_mutation()
  owner to postgres;
alter function public.guard_general_sales_service_interest_mutation()
  owner to postgres;
alter function public.get_general_sales_opportunity_detail(uuid, text)
  owner to postgres;
alter function public.update_general_sales_opportunity_detail(
  uuid, text, uuid, bigint, text, text, timestamptz,
  text, text[], text, text
) owner to postgres;
alter function public.get_general_sales_client_opportunities(uuid, uuid, integer)
  owner to postgres;

revoke all on function
  public.guard_general_sales_service_interest_mutation(),
  public.get_general_sales_opportunity_detail(uuid, text),
  public.update_general_sales_opportunity_detail(
    uuid, text, uuid, bigint, text, text, timestamptz,
    text, text[], text, text
  ),
  public.get_general_sales_client_opportunities(uuid, uuid, integer)
from public, anon, authenticated, service_role;
grant execute on function
  public.get_general_sales_opportunity_detail(uuid, text),
  public.update_general_sales_opportunity_detail(
    uuid, text, uuid, bigint, text, text, timestamptz,
    text, text[], text, text
  ),
  public.get_general_sales_client_opportunities(uuid, uuid, integer)
to authenticated;

comment on function public.get_general_sales_opportunity_detail(uuid, text) is
  'Strict actor-bound Opportunity detail and immutable history with safe transitions and blockers.';
comment on function public.update_general_sales_opportunity_detail(
  uuid, text, uuid, bigint, text, text, timestamptz,
  text, text[], text, text
) is 'Replay-safe same-stage Opportunity detail update with role-projected estimated value.';
comment on function public.get_general_sales_client_opportunities(
  uuid, uuid, integer
) is 'Bounded exact-Client Opportunity projection for direct Client 360 and current delegated Sales authority.';

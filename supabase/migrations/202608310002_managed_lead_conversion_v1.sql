-- Managed Lead Conversion V1 atomically promotes a qualified managed Lead into
-- the tenant-owned General Sales aggregate without touching Direct Mail or
-- operational Service state.

alter type public.managed_lead_stage add value 'converted';

alter table public.managed_leads
  drop constraint managed_leads_follow_up_check;
alter table public.managed_leads
  add constraint managed_leads_follow_up_check check (
    (stage::text in ('new', 'follow_up', 'qualified') and next_follow_up_on is not null)
    or (stage::text in ('closed_won', 'closed_lost', 'converted')
      and next_follow_up_on is null)
  );

alter table public.general_sales_opportunities
  add column source_managed_lead_id uuid;
alter table public.general_sales_opportunities
  add constraint general_sales_opportunities_source_managed_lead_fk
  foreign key (organization_id, source_managed_lead_id)
  references public.managed_leads(organization_id, id);
alter table public.general_sales_opportunities
  add constraint general_sales_opportunities_managed_lead_source_check check (
    (source_type = 'managed_lead') = (source_managed_lead_id is not null)
  );
create unique index general_sales_opportunities_source_managed_lead_idx
  on public.general_sales_opportunities(organization_id, source_managed_lead_id)
  where source_managed_lead_id is not null;

create table public.managed_lead_conversion_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  managed_lead_id uuid not null,
  opportunity_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  actor_membership_id uuid not null,
  actor_assignment_id uuid not null,
  provider_organization_id uuid not null,
  managed_relationship_id uuid not null,
  resulting_lead_stage public.managed_lead_stage not null,
  resulting_lead_version bigint not null check (resulting_lead_version > 1),
  resulting_opportunity_stage public.general_sales_opportunity_stage not null,
  resulting_opportunity_version bigint not null check (resulting_opportunity_version > 0),
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint managed_lead_conversion_events_lead_fk
    foreign key (organization_id, managed_lead_id)
    references public.managed_leads(organization_id, id),
  constraint managed_lead_conversion_events_opportunity_fk
    foreign key (organization_id, opportunity_id)
    references public.general_sales_opportunities(organization_id, id),
  constraint managed_lead_conversion_events_actor_membership_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint managed_lead_conversion_events_actor_assignment_fk foreign key (
    actor_assignment_id, managed_relationship_id,
    provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments (
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint managed_lead_conversion_events_result_check check (
    resulting_lead_stage::text = 'converted'
    and resulting_opportunity_stage = 'new'
    and resulting_opportunity_version = 1
  ),
  constraint managed_lead_conversion_events_lead_key
    unique (organization_id, managed_lead_id),
  constraint managed_lead_conversion_events_org_lead_opportunity_id_key
    unique (organization_id, managed_lead_id, opportunity_id, id)
);

create table public.managed_lead_conversion_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  managed_lead_id uuid not null,
  opportunity_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  actor_membership_id uuid not null,
  actor_assignment_id uuid not null,
  provider_organization_id uuid not null,
  managed_relationship_id uuid not null,
  request_fingerprint_sha256_checksum text not null check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  conversion_event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  primary key (organization_id, operation_id),
  constraint managed_lead_conversion_operations_event_fk foreign key (
    organization_id, managed_lead_id, opportunity_id, conversion_event_id
  ) references public.managed_lead_conversion_events (
    organization_id, managed_lead_id, opportunity_id, id
  ),
  constraint managed_lead_conversion_operations_actor_membership_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint managed_lead_conversion_operations_actor_assignment_fk foreign key (
    actor_assignment_id, managed_relationship_id,
    provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments (
    id, relationship_id, provider_organization_id, client_organization_id
  )
);

alter table public.managed_lead_conversion_events owner to postgres;
alter table public.managed_lead_conversion_operations owner to postgres;
alter table public.managed_lead_conversion_events enable row level security;
alter table public.managed_lead_conversion_operations enable row level security;
revoke all on table public.managed_lead_conversion_events,
  public.managed_lead_conversion_operations
from public, anon, authenticated, service_role;

create trigger managed_lead_conversion_events_reject_mutation
before update or delete on public.managed_lead_conversion_events
for each row execute function public.reject_managed_lead_evidence_mutation();
create trigger managed_lead_conversion_operations_reject_mutation
before update or delete on public.managed_lead_conversion_operations
for each row execute function public.reject_managed_lead_evidence_mutation();

create or replace function public.guard_managed_lead_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE'
    or pg_catalog.current_setting('atlas.managed_lead_mutation', true) <> 'allowed'
    or old.organization_id is distinct from new.organization_id
    or old.provider_organization_id is distinct from new.provider_organization_id
    or old.managed_relationship_id is distinct from new.managed_relationship_id
    or old.created_by_assignment_id is distinct from new.created_by_assignment_id
    or old.assigned_assignment_id is distinct from new.assigned_assignment_id
    or old.business_name is distinct from new.business_name
    or old.contact_name is distinct from new.contact_name
    or old.contact_email is distinct from new.contact_email
    or old.contact_phone is distinct from new.contact_phone
    or old.source_label is distinct from new.source_label
    or old.context_note is distinct from new.context_note
    or old.created_at is distinct from new.created_at
    or new.version <> old.version + 1
    or new.stage::text not in (
      'follow_up', 'qualified', 'closed_won', 'closed_lost', 'converted'
    )
    or old.stage::text in ('closed_won', 'closed_lost', 'converted')
    or (new.stage::text = 'converted' and old.stage::text <> 'qualified')
  then
    raise exception using errcode = '55000', message = 'MANAGED_LEAD_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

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
    or new.created_by_provider_organization_id is distinct from old.created_by_provider_organization_id
    or new.estimated_value_cents is distinct from old.estimated_value_cents
    or new.currency is distinct from old.currency
    or new.created_at is distinct from old.created_at
    or new.version <> old.version + 1
    or old.stage in ('won', 'lost')
  then
    raise exception using errcode = '55000', message = 'GENERAL_SALES_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

create or replace function public.get_managed_leads(
  p_org_id uuid, p_limit integer default 100
)
returns table(
  lead_key text, business_name text, contact_name text,
  contact_email text, contact_phone text, source_label text,
  context_note text, lead_stage public.managed_lead_stage,
  assigned_operator_name text, next_follow_up_on date,
  lead_version bigint, contact_attempt_count integer,
  last_contact_attempt_at timestamptz, urgency_code text,
  evaluated_lead_count integer, is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_count integer; v_local_today date;
  v_timezone_complete boolean; v_assignee_incomplete boolean;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_managed_lead_actor_context(p_org_id);
  select case when organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names where name = organization.timezone
    ) then pg_catalog.timezone(
      organization.timezone, pg_catalog.statement_timestamp()
    )::date end,
    organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names where name = organization.timezone
    )
  into v_local_today, v_timezone_complete
  from public.organizations as organization where organization.id = p_org_id;
  select pg_catalog.count(*)::integer,
    coalesce(pg_catalog.bool_or(lead.stage::text not in (
      'closed_won', 'closed_lost', 'converted'
    ) and not exists (
      select 1
      from public.managed_service_operator_assignments as assignment
      join public.managed_service_relationships as relationship
        on relationship.id = assignment.relationship_id
        and relationship.provider_organization_id = assignment.provider_organization_id
        and relationship.client_organization_id = assignment.client_organization_id
        and relationship.status = 'active'
        and 'sales' = any(relationship.scopes)
      join public.organizations as provider
        on provider.id = assignment.provider_organization_id
        and provider.status = 'active'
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
        on profile.id = assignment.operator_user_id
        and profile.status = 'active'
      where assignment.id = lead.assigned_assignment_id
        and assignment.relationship_id = lead.managed_relationship_id
        and assignment.client_organization_id = p_org_id
        and assignment.status = 'active'
        and 'sales' = any(assignment.scopes)
        and assignment.scopes <@ relationship.scopes
        and assignment.effective_role in ('administrator', 'sales_manager', 'salesperson')
        and public.managed_service_role_permitted(
          provider_membership.role, assignment.effective_role
        )
    )), false)
  into v_count, v_assignee_incomplete
  from public.managed_leads as lead
  where lead.organization_id = p_org_id
    and lead.managed_relationship_id = v_actor.managed_relationship_id
    and (v_actor.actor_role in ('administrator', 'sales_manager')
      or lead.assigned_assignment_id = v_actor.managed_assignment_id);
  return query
  select public.managed_lead_key(v_actor.actor_user_id, lead.id, p_org_id),
    lead.business_name, lead.contact_name, lead.contact_email,
    lead.contact_phone, lead.source_label, lead.context_note, lead.stage,
    coalesce(public.command_center_safe_label(profile.display_name), 'Assigned operator'),
    lead.next_follow_up_on, lead.version,
    pg_catalog.count(attempt.id)::integer, pg_catalog.max(attempt.attempted_at),
    case when lead.stage::text in ('closed_won', 'closed_lost', 'converted')
        then 'closed'
      when lead.next_follow_up_on < v_local_today then 'overdue'
      when lead.next_follow_up_on = v_local_today then 'due_today'
      else 'upcoming' end,
    v_count, v_count > p_limit,
    v_timezone_complete and not v_assignee_incomplete and v_count <= p_limit
  from public.managed_leads as lead
  join public.managed_service_operator_assignments as assignment
    on assignment.id = lead.assigned_assignment_id
    and assignment.relationship_id = lead.managed_relationship_id
    and assignment.status = 'active'
    and 'sales' = any(assignment.scopes)
  join public.profiles as profile on profile.id = assignment.operator_user_id
    and profile.status = 'active'
  left join public.managed_lead_contact_attempts as attempt
    on attempt.organization_id = lead.organization_id
    and attempt.managed_lead_id = lead.id
  where lead.organization_id = p_org_id
    and lead.managed_relationship_id = v_actor.managed_relationship_id
    and (v_actor.actor_role in ('administrator', 'sales_manager')
      or lead.assigned_assignment_id = v_actor.managed_assignment_id)
  group by lead.id, profile.display_name
  order by lead.stage::text in ('closed_won', 'closed_lost', 'converted'),
    lead.next_follow_up_on nulls last, lead.created_at, lead.id
  limit p_limit;
  if not found then
    return query select null::text, null::text, null::text,
      null::text, null::text, null::text, null::text,
      null::public.managed_lead_stage, null::text, null::date,
      null::bigint, null::integer, null::timestamptz, null::text,
      v_count, v_count > p_limit,
      v_timezone_complete and not v_assignee_incomplete and v_count <= p_limit;
  end if;
end
$$;

create function public.convert_managed_lead_to_general_sales_opportunity(
  p_org_id uuid,
  p_lead_key text,
  p_operation_id uuid,
  p_expected_version bigint,
  p_owner_key text,
  p_next_action text,
  p_next_action_due_at timestamptz,
  p_estimated_value_cents text,
  p_currency text,
  p_primary_service_key text,
  p_additional_service_keys text[]
)
returns table(
  lead_key text,
  lead_stage public.managed_lead_stage,
  lead_version bigint,
  opportunity_key text,
  opportunity_stage public.general_sales_opportunity_stage,
  opportunity_version bigint,
  replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record;
  v_lead public.managed_leads;
  v_existing public.managed_lead_conversion_operations;
  v_owner record;
  v_opportunity public.general_sales_opportunities;
  v_action text;
  v_currency text;
  v_value bigint;
  v_primary_id uuid;
  v_service_id uuid;
  v_additional_ids uuid[] := array[]::uuid[];
  v_key text;
  v_fingerprint text;
  v_general_event_id uuid;
  v_conversion_event_id uuid;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_managed_lead_actor_context(p_org_id);

  if p_lead_key is null or p_lead_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operation_id is null
    or p_expected_version is null or p_expected_version < 1
    or p_next_action_due_at is null
  then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_CONVERSION_INVALID_INPUT';
  end if;

  v_action := public.canonical_general_sales_text(p_next_action, 500, true);
  if p_estimated_value_cents is null then
    if p_currency is not null then
      raise exception using errcode = '22023', message = 'MANAGED_LEAD_CONVERSION_INVALID_INPUT';
    end if;
  else
    if p_estimated_value_cents !~ '^(0|[1-9][0-9]{0,11})$' then
      raise exception using errcode = '22023', message = 'MANAGED_LEAD_CONVERSION_INVALID_INPUT';
    end if;
    v_value := p_estimated_value_cents::bigint;
    if v_value > 100000000000 then
      raise exception using errcode = '22023', message = 'MANAGED_LEAD_CONVERSION_INVALID_INPUT';
    end if;
    v_currency := pg_catalog.upper(pg_catalog.btrim(p_currency));
  end if;
  if p_additional_service_keys is null then
    p_additional_service_keys := array[]::text[];
  end if;
  if pg_catalog.cardinality(p_additional_service_keys) > 20
    or pg_catalog.array_position(p_additional_service_keys, null) is not null
  then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_CONVERSION_INVALID_INPUT';
  end if;

  v_fingerprint := public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.managed-lead-conversion.v1', p_lead_key, p_expected_version,
    p_owner_key, v_action, p_next_action_due_at, v_value, v_currency,
    p_primary_service_key, p_additional_service_keys
  ));

  select lead.* into v_lead
  from public.managed_leads as lead
  where lead.organization_id = p_org_id
    and lead.provider_organization_id = v_actor.provider_organization_id
    and lead.managed_relationship_id = v_actor.managed_relationship_id
    and public.managed_lead_key(
      v_actor.actor_user_id, lead.id, lead.organization_id
    ) = p_lead_key
    and (v_actor.actor_role in ('administrator', 'sales_manager')
      or lead.assigned_assignment_id = v_actor.managed_assignment_id)
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing
  from public.managed_lead_conversion_operations
  where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.managed_lead_id <> v_lead.id
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'MANAGED_LEAD_CONVERSION_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing.result_snapshot->>'lead_key',
      (v_existing.result_snapshot->>'lead_stage')::public.managed_lead_stage,
      (v_existing.result_snapshot->>'lead_version')::bigint,
      v_existing.result_snapshot->>'opportunity_key',
      (v_existing.result_snapshot->>'opportunity_stage')::public.general_sales_opportunity_stage,
      (v_existing.result_snapshot->>'opportunity_version')::bigint,
      true;
    return;
  end if;

  if exists (
      select 1 from public.managed_lead_operations operation
      where operation.organization_id = p_org_id
        and operation.operation_id = p_operation_id
    ) or exists (
      select 1 from public.general_sales_opportunity_operations operation
      where operation.organization_id = p_org_id
        and operation.operation_id = p_operation_id
    )
  then
    raise exception using errcode = '23505', message = 'MANAGED_LEAD_CONVERSION_OPERATION_CONFLICT';
  end if;
  if v_lead.version <> p_expected_version then
    raise exception using errcode = '40001', message = 'MANAGED_LEAD_CONVERSION_STALE_VERSION';
  end if;
  if v_lead.stage::text <> 'qualified' then
    raise exception using errcode = '55000', message = 'MANAGED_LEAD_CONVERSION_REQUIRES_QUALIFIED';
  end if;

  perform 1 from public.organizations organization
  where organization.id = p_org_id and organization.status = 'active'
    and (v_value is null or organization.default_currency = v_currency)
  for share;
  if not found then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_CONVERSION_INVALID_INPUT';
  end if;

  select * into v_owner from public.resolve_general_sales_owner(
    p_org_id, p_owner_key, v_actor.actor_user_id, v_actor.actor_role,
    true, v_actor.managed_relationship_id, v_actor.managed_assignment_id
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

  insert into public.general_sales_opportunities(
    organization_id, title, source_type, source_managed_lead_id,
    prospect_name, owner_membership_id, owner_assignment_id,
    owner_relationship_id, owner_provider_organization_id,
    created_by_membership_id, created_by_assignment_id,
    created_by_relationship_id, created_by_provider_organization_id,
    next_action, next_action_due_at, estimated_value_cents, currency
  ) values (
    p_org_id, v_lead.business_name, 'managed_lead', v_lead.id,
    v_lead.business_name, v_owner.owner_membership_id,
    v_owner.owner_assignment_id, v_owner.owner_relationship_id,
    v_owner.owner_provider_organization_id, v_actor.actor_membership_id,
    v_actor.managed_assignment_id, v_actor.managed_relationship_id,
    v_actor.provider_organization_id, v_action, p_next_action_due_at,
    v_value, v_currency
  ) returning * into v_opportunity;

  if v_primary_id is not null then
    insert into public.general_sales_opportunity_service_interests(
      organization_id, opportunity_id, service_definition_id, is_primary
    ) values (p_org_id, v_opportunity.id, v_primary_id, true);
  end if;
  insert into public.general_sales_opportunity_service_interests(
    organization_id, opportunity_id, service_definition_id, is_primary
  )
  select p_org_id, v_opportunity.id, service_id, false
  from pg_catalog.unnest(v_additional_ids) as service_id;

  insert into public.general_sales_opportunity_events(
    organization_id, opportunity_id, actor_user_id, actor_membership_id,
    actor_assignment_id, event_type, resulting_stage, resulting_owner_name,
    resulting_next_action, resulting_next_action_due_at, opportunity_version
  ) values (
    p_org_id, v_opportunity.id, v_actor.actor_user_id,
    v_actor.actor_membership_id, v_actor.managed_assignment_id, 'created',
    v_opportunity.stage, v_owner.owner_name, v_action,
    p_next_action_due_at, v_opportunity.version
  ) returning id into v_general_event_id;

  perform pg_catalog.set_config('atlas.managed_lead_mutation', 'allowed', true);
  update public.managed_leads as lead
  set stage = 'converted', next_follow_up_on = null,
    version = lead.version + 1,
    updated_at = pg_catalog.transaction_timestamp()
  where lead.organization_id = p_org_id and lead.id = v_lead.id
  returning lead.* into v_lead;
  perform pg_catalog.set_config('atlas.managed_lead_mutation', '', true);

  v_snapshot := pg_catalog.jsonb_build_object(
    'lead_key', p_lead_key,
    'lead_stage', v_lead.stage,
    'lead_version', v_lead.version,
    'opportunity_key', public.general_sales_opportunity_key(
      v_actor.actor_user_id, v_opportunity.id, p_org_id
    ),
    'opportunity_stage', v_opportunity.stage,
    'opportunity_version', v_opportunity.version
  );

  insert into public.general_sales_opportunity_operations(
    organization_id, operation_id, opportunity_id, actor_user_id,
    operation_type, request_fingerprint_sha256_checksum,
    event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, v_opportunity.id, v_actor.actor_user_id,
    'create', v_fingerprint, v_general_event_id,
    pg_catalog.jsonb_build_object(
      'opportunity_key', v_snapshot->>'opportunity_key',
      'stage', v_opportunity.stage,
      'version', v_opportunity.version
    )
  );

  insert into public.managed_lead_conversion_events(
    organization_id, managed_lead_id, opportunity_id,
    actor_user_id, actor_membership_id, actor_assignment_id,
    provider_organization_id, managed_relationship_id,
    resulting_lead_stage, resulting_lead_version,
    resulting_opportunity_stage, resulting_opportunity_version
  ) values (
    p_org_id, v_lead.id, v_opportunity.id, v_actor.actor_user_id,
    v_actor.actor_membership_id, v_actor.managed_assignment_id,
    v_actor.provider_organization_id, v_actor.managed_relationship_id,
    v_lead.stage, v_lead.version, v_opportunity.stage, v_opportunity.version
  ) returning id into v_conversion_event_id;

  insert into public.managed_lead_conversion_operations(
    organization_id, operation_id, managed_lead_id, opportunity_id,
    actor_user_id, actor_membership_id, actor_assignment_id,
    provider_organization_id, managed_relationship_id,
    request_fingerprint_sha256_checksum, conversion_event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, v_lead.id, v_opportunity.id,
    v_actor.actor_user_id, v_actor.actor_membership_id,
    v_actor.managed_assignment_id, v_actor.provider_organization_id,
    v_actor.managed_relationship_id, v_fingerprint,
    v_conversion_event_id, v_snapshot
  );

  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id, scope, action
  ) values (
    'delegated_mutation', v_actor.actor_user_id,
    v_actor.provider_organization_id, p_org_id,
    v_actor.managed_relationship_id, v_actor.managed_assignment_id,
    'sales', 'convert_managed_lead_to_general_sales_opportunity'
  );

  return query select p_lead_key, v_lead.stage, v_lead.version,
    v_snapshot->>'opportunity_key', v_opportunity.stage,
    v_opportunity.version, false;
end
$$;

alter function public.guard_managed_lead_mutation() owner to postgres;
alter function public.guard_general_sales_opportunity_mutation() owner to postgres;
alter function public.get_managed_leads(uuid, integer) owner to postgres;
alter function public.convert_managed_lead_to_general_sales_opportunity(
  uuid, text, uuid, bigint, text, text, timestamptz,
  text, text, text, text[]
) owner to postgres;

revoke all on function public.convert_managed_lead_to_general_sales_opportunity(
  uuid, text, uuid, bigint, text, text, timestamptz,
  text, text, text, text[]
) from public, anon, service_role;
grant execute on function public.convert_managed_lead_to_general_sales_opportunity(
  uuid, text, uuid, bigint, text, text, timestamptz,
  text, text, text, text[]
) to authenticated;

comment on column public.general_sales_opportunities.source_managed_lead_id is
  'Private same-tenant lineage to the one managed Lead converted into this Opportunity.';
comment on table public.managed_lead_conversion_events is
  'Immutable actor/provider lineage proving an atomic managed Lead conversion.';
comment on table public.managed_lead_conversion_operations is
  'Immutable exact-replay evidence for managed Lead conversion commands.';
comment on function public.convert_managed_lead_to_general_sales_opportunity(
  uuid, text, uuid, bigint, text, text, timestamptz,
  text, text, text, text[]
) is
  'Atomically converts one currently authorized qualified managed Lead into one General Sales Opportunity.';

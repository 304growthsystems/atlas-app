-- Phase F3B makes narrow SECURITY DEFINER commands the only application-
-- semantic Task mutation boundary. Derived operational attention remains a
-- separate, recomputed read model.

create unique index tasks_one_active_attention_condition_per_org_idx
  on public.tasks(organization_id, source_attention_key)
  where origin = 'from_attention'
    and status in ('open', 'in_progress');

comment on index public.tasks_one_active_attention_condition_per_org_idx is
  'Allows at most one active attention-derived Task per authoritative attention condition and Organization while retaining terminal history.';

alter table public.task_events
  add constraint task_events_organization_task_id_key
  unique (organization_id, task_id, id);

comment on index public.task_events_organization_task_id_key is
  'Provides exact tenant, Task, and event lineage for immutable Task operation evidence.';

create table public.task_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  task_id uuid not null,
  operation_type text not null,
  request_fingerprint_sha256_checksum text not null,
  task_event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null
    default pg_catalog.transaction_timestamp(),
  constraint task_operations_pkey
    primary key (organization_id, operation_id),
  constraint task_operations_organization_fk
    foreign key (organization_id)
    references public.organizations(id),
  constraint task_operations_task_fk
    foreign key (organization_id, task_id)
    references public.tasks(organization_id, id),
  constraint task_operations_event_lineage_fk
    foreign key (organization_id, task_id, task_event_id)
    references public.task_events(organization_id, task_id, id),
  constraint task_operations_operation_type_check
    check (operation_type in (
      'create_task',
      'create_task_from_attention',
      'start_task',
      'return_task_to_open',
      'complete_task',
      'cancel_task',
      'assign_task',
      'update_task_due_at',
      'update_task_priority',
      'update_task_details',
      'update_task_relation'
    )),
  constraint task_operations_request_fingerprint_check
    check (request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'),
  constraint task_operations_result_snapshot_check
    check (pg_catalog.jsonb_typeof(result_snapshot) = 'object')
);

create index task_operations_organization_task_idx
  on public.task_operations(organization_id, task_id, created_at);

create unique index task_operations_task_event_key
  on public.task_operations(task_event_id);

comment on table public.task_operations is
  'Immutable organization-scoped Task command evidence used for exact replay and operation-conflict detection.';
comment on column public.task_operations.request_fingerprint_sha256_checksum is
  'SHA-256 of canonical JSON containing the versioned command name, intended Task lineage, and canonical semantic request.';
comment on column public.task_operations.result_snapshot is
  'Minimal authoritative Task command result captured at first success for exact historical replay.';
comment on index public.task_operations_pkey is
  'Serializes and uniquely identifies one Task operation UUID within an Organization.';
comment on index public.task_operations_organization_task_idx is
  'Supports immutable operation lineage inspection for one tenant-scoped Task.';
comment on index public.task_operations_task_event_key is
  'Enforces exactly one operation evidence row for each command-created Task event.';

create function public.reject_task_operation_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000',
    message = 'TASK_OPERATION_IMMUTABLE';
end
$$;

create function public.execute_task_transition(
  p_org_id uuid,
  p_task_id uuid,
  p_operation_id uuid,
  p_operation_type text,
  p_event_type text,
  p_target_status text
)
returns table(
  task_id uuid,
  status text,
  priority text,
  assignee_membership_id uuid,
  due_at timestamptz,
  completed_at timestamptz,
  canceled_at timestamptz,
  updated_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_fingerprint text;
  v_snapshot jsonb;
  v_changed_count integer;
  v_effective_at timestamptz := pg_catalog.transaction_timestamp();
begin
  select * into v_actor
  from public.resolve_task_actor_context(p_org_id);

  if p_task_id is null or p_operation_id is null
    or (p_operation_type, p_event_type, p_target_status) not in (
      ('start_task', 'started', 'in_progress'),
      ('return_task_to_open', 'returned_to_open', 'open'),
      ('complete_task', 'completed', 'completed'),
      ('cancel_task', 'canceled', 'canceled')
    )
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1', p_operation_type, p_task_id
    )
  );
  v_snapshot := public.claim_task_operation(
    p_org_id, p_operation_id, p_operation_type, v_fingerprint,
    v_actor.actor_membership_id, v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select *
    from public.task_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select task.* into v_task
  from public.tasks as task
  where task.organization_id = p_org_id
    and task.id = p_task_id
  for update;

  if not found or not public.task_existing_access_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_task.created_by_membership_id, v_task.assignee_membership_id,
    v_task.related_entity_type, v_task.related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;

  if v_task.status in ('completed', 'canceled') then
    raise exception using errcode = '55000', message = 'TASK_TERMINAL';
  end if;
  if (p_operation_type = 'start_task' and v_task.status <> 'open')
    or (p_operation_type = 'return_task_to_open'
      and v_task.status <> 'in_progress')
    or (p_operation_type in ('complete_task', 'cancel_task')
      and v_task.status not in ('open', 'in_progress'))
  then
    raise exception using
      errcode = '55000', message = 'TASK_INVALID_TRANSITION';
  end if;

  update public.tasks as task
  set status = p_target_status,
      completed_at = case when p_target_status = 'completed'
        then v_effective_at else null end,
      canceled_at = case when p_target_status = 'canceled'
        then v_effective_at else null end
  where task.organization_id = p_org_id
    and task.id = p_task_id
    and task.status = v_task.status;
  get diagnostics v_changed_count = row_count;
  if v_changed_count <> 1 then
    raise exception using
      errcode = '40001', message = 'TASK_CONCURRENT_STATE_CHANGE';
  end if;

  v_snapshot := public.finish_task_operation(
    p_org_id, p_operation_id, p_operation_type, v_fingerprint,
    p_task_id, v_actor.actor_membership_id, p_event_type,
    pg_catalog.jsonb_build_object('status', v_task.status),
    pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
      'status', p_target_status,
      'completed_at', case when p_target_status = 'completed'
        then v_effective_at else null end,
      'canceled_at', case when p_target_status = 'canceled'
        then v_effective_at else null end
    ))
  );

  return query select *
  from public.task_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.start_task(
  p_org_id uuid, p_task_id uuid, p_operation_id uuid
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.execute_task_transition(
    p_org_id, p_task_id, p_operation_id,
    'start_task', 'started', 'in_progress'
  )
$$;

create function public.return_task_to_open(
  p_org_id uuid, p_task_id uuid, p_operation_id uuid
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.execute_task_transition(
    p_org_id, p_task_id, p_operation_id,
    'return_task_to_open', 'returned_to_open', 'open'
  )
$$;

create function public.complete_task(
  p_org_id uuid, p_task_id uuid, p_operation_id uuid
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.execute_task_transition(
    p_org_id, p_task_id, p_operation_id,
    'complete_task', 'completed', 'completed'
  )
$$;

create function public.cancel_task(
  p_org_id uuid, p_task_id uuid, p_operation_id uuid
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.execute_task_transition(
    p_org_id, p_task_id, p_operation_id,
    'cancel_task', 'canceled', 'canceled'
  )
$$;

alter function public.reject_task_operation_mutation() owner to postgres;
revoke all on function public.reject_task_operation_mutation()
  from public, anon, authenticated, service_role;

create trigger task_operations_reject_mutation
before update or delete on public.task_operations
for each row
execute function public.reject_task_operation_mutation();

alter table public.task_operations owner to postgres;
alter table public.task_operations enable row level security;
revoke all on public.task_operations
  from public, anon, authenticated, service_role;

-- All Task commands use this exact lock order:
-- selected active context -> operation advisory lock -> replay evidence ->
-- Task FOR UPDATE (when existing) -> assignee/relation row locks -> Task
-- mutation -> one Task event -> immutable operation evidence.
create function public.resolve_task_actor_context(p_org_id uuid)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  return query
  select v_user_id, membership.id, membership.role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager', 'salesperson',
      'designer', 'finance'
    )
  for share of membership, organization, profile;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.task_request_fingerprint(p_request jsonb)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(p_request::text, 'UTF8'),
      'sha256'
    ),
    'hex'
  )
$$;

create function public.claim_task_operation(
  p_org_id uuid,
  p_operation_id uuid,
  p_operation_type text,
  p_request_fingerprint text,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operation public.task_operations;
  v_task public.tasks;
  v_operation_actor_membership_id uuid;
begin
  if p_operation_id is null then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'atlas_task_operation:' || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select operation.*
  into v_operation
  from public.task_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;

  if found then
    if v_operation.operation_type is distinct from p_operation_type
      or v_operation.request_fingerprint_sha256_checksum
        is distinct from p_request_fingerprint
    then
      raise exception using
        errcode = '55000',
        message = 'TASK_OPERATION_CONFLICT';
    end if;

    select task.* into v_task
    from public.tasks as task
    where task.organization_id = p_org_id
      and task.id = v_operation.task_id;

    if not found then
      raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
    end if;

    select event.actor_membership_id
    into v_operation_actor_membership_id
    from public.task_events as event
    where event.organization_id = p_org_id
      and event.task_id = v_operation.task_id
      and event.id = v_operation.task_event_id;

    if not found or (
      p_actor_role not in ('owner', 'administrator')
      and p_actor_membership_id is distinct from v_operation_actor_membership_id
      and not public.task_existing_access_permitted(
        p_org_id, p_actor_membership_id, p_actor_role,
        v_task.created_by_membership_id, v_task.assignee_membership_id,
        v_task.related_entity_type, v_task.related_entity_id
      )
    ) then
      raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
    end if;
    return v_operation.result_snapshot;
  end if;

  return null;
end
$$;

create function public.task_result_snapshot(
  p_org_id uuid,
  p_task_id uuid
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'task_id', task.id,
    'status', task.status,
    'priority', task.priority,
    'assignee_membership_id', task.assignee_membership_id,
    'due_at', task.due_at,
    'completed_at', task.completed_at,
    'canceled_at', task.canceled_at,
    'updated_at', task.updated_at
  )
  from public.tasks as task
  where task.organization_id = p_org_id
    and task.id = p_task_id
$$;

create function public.finish_task_operation(
  p_org_id uuid,
  p_operation_id uuid,
  p_operation_type text,
  p_request_fingerprint text,
  p_task_id uuid,
  p_actor_membership_id uuid,
  p_event_type text,
  p_previous_values jsonb,
  p_new_values jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_id uuid;
  v_snapshot jsonb;
begin
  insert into public.task_events(
    organization_id, task_id, actor_membership_id, event_type,
    previous_values, new_values
  ) values (
    p_org_id, p_task_id, p_actor_membership_id, p_event_type,
    p_previous_values, p_new_values
  )
  returning id into v_event_id;

  v_snapshot := public.task_result_snapshot(p_org_id, p_task_id);

  insert into public.task_operations(
    organization_id, operation_id, task_id, operation_type,
    request_fingerprint_sha256_checksum, task_event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, p_task_id, p_operation_type,
    p_request_fingerprint, v_event_id, v_snapshot
  );

  return v_snapshot;
end
$$;

create function public.task_result_from_snapshot(
  p_snapshot jsonb,
  p_replayed boolean
)
returns table(
  task_id uuid,
  status text,
  priority text,
  assignee_membership_id uuid,
  due_at timestamptz,
  completed_at timestamptz,
  canceled_at timestamptz,
  updated_at timestamptz,
  replayed boolean
)
language sql
immutable
security definer
set search_path = ''
as $$
  select
    (p_snapshot->>'task_id')::uuid,
    p_snapshot->>'status',
    p_snapshot->>'priority',
    (p_snapshot->>'assignee_membership_id')::uuid,
    (p_snapshot->>'due_at')::timestamptz,
    (p_snapshot->>'completed_at')::timestamptz,
    (p_snapshot->>'canceled_at')::timestamptz,
    (p_snapshot->>'updated_at')::timestamptz,
    p_replayed
$$;

create function public.task_relation_permitted(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_related_entity_type text,
  p_related_entity_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_allowed boolean := false;
begin
  if p_related_entity_type is null or p_related_entity_id is null then
    return p_related_entity_type is null and p_related_entity_id is null;
  end if;

  if p_related_entity_type = 'campaign' then
    select true into v_allowed
    from public.campaigns as campaign
    where campaign.organization_id = p_org_id
      and campaign.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'finance', 'designer')
        or (
          p_actor_role = 'salesperson'
          and exists (
            select 1 from public.opportunities as opportunity
            where opportunity.organization_id = p_org_id
              and opportunity.campaign_id = campaign.id
              and opportunity.assigned_membership_id = p_actor_membership_id
          )
        )
      )
    for key share of campaign;
  elsif p_related_entity_type = 'advertiser' then
    select true into v_allowed
    from public.advertisers as advertiser
    where advertiser.organization_id = p_org_id
      and advertiser.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
        or (
          p_actor_role = 'salesperson'
          and exists (
            select 1 from public.opportunities as opportunity
            where opportunity.organization_id = p_org_id
              and opportunity.advertiser_id = advertiser.id
              and opportunity.assigned_membership_id = p_actor_membership_id
          )
        )
      )
    for key share of advertiser;
  elsif p_related_entity_type = 'opportunity' then
    select true into v_allowed
    from public.opportunities as opportunity
    where opportunity.organization_id = p_org_id
      and opportunity.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
        or (
          p_actor_role = 'salesperson'
          and opportunity.assigned_membership_id = p_actor_membership_id
        )
      )
    for key share of opportunity;
  elsif p_related_entity_type = 'placement' then
    select true into v_allowed
    from public.placements as placement
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where placement.organization_id = p_org_id
      and placement.id = p_related_entity_id
      and (
        p_actor_role in (
          'owner', 'administrator', 'sales_manager', 'finance', 'designer'
        )
        or (
          p_actor_role = 'salesperson'
          and p_actor_membership_id in (
            placement.assigned_membership_id,
            opportunity.assigned_membership_id
          )
        )
      )
    for key share of placement;
  elsif p_related_entity_type = 'artwork_package' then
    select true into v_allowed
    from public.artwork_packages as package
    join public.placements as placement
      on placement.organization_id = package.organization_id
      and placement.id = package.placement_id
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where package.organization_id = p_org_id
      and package.id = p_related_entity_id
      and (
        p_actor_role in (
          'owner', 'administrator', 'sales_manager', 'designer'
        )
        or (
          p_actor_role = 'salesperson'
          and p_actor_membership_id in (
            placement.assigned_membership_id,
            opportunity.assigned_membership_id
          )
        )
      )
    for key share of package;
  elsif p_related_entity_type = 'payment_receipt' then
    select true into v_allowed
    from public.payment_receipts as receipt
    where receipt.organization_id = p_org_id
      and receipt.id = p_related_entity_id
      and p_actor_role in ('owner', 'administrator', 'finance')
    for key share of receipt;
  elsif p_related_entity_type = 'production_package' then
    select true into v_allowed
    from public.campaign_production_packages as package
    where package.organization_id = p_org_id
      and package.id = p_related_entity_id
      and p_actor_role in ('owner', 'administrator', 'designer')
    for key share of package;
  elsif p_related_entity_type = 'printer_submission' then
    select true into v_allowed
    from public.campaign_printer_submissions as submission
    where submission.organization_id = p_org_id
      and submission.id = p_related_entity_id
      and p_actor_role in ('owner', 'administrator', 'designer')
    for key share of submission;
  else
    return false;
  end if;

  return coalesce(v_allowed, false);
end
$$;

create function public.task_assignee_permitted(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_assignee_membership_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_target_role public.organization_role;
begin
  if p_assignee_membership_id is null then
    return true;
  end if;

  select membership.role
  into v_target_role
  from public.organization_memberships as membership
  where membership.organization_id = p_org_id
    and membership.id = p_assignee_membership_id
    and membership.status = 'active'
    and membership.role <> 'advertiser'
  for key share of membership;

  if not found then
    return false;
  end if;

  return case
    when p_actor_role in ('owner', 'administrator') then true
    when p_actor_role = 'sales_manager' then
      v_target_role in (
        'owner', 'administrator', 'sales_manager', 'salesperson', 'designer'
      )
    when p_actor_role = 'finance' then
      v_target_role in ('owner', 'administrator', 'finance')
    when p_actor_role = 'designer' then
      v_target_role in ('owner', 'administrator', 'designer')
    when p_actor_role = 'salesperson' then
      p_assignee_membership_id = p_actor_membership_id
    else false
  end;
end
$$;

create function public.task_existing_access_permitted(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_created_by_membership_id uuid,
  p_assignee_membership_id uuid,
  p_related_entity_type text,
  p_related_entity_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_actor_role in ('owner', 'administrator') then
    return true;
  end if;

  if p_actor_role = 'salesperson'
    and p_actor_membership_id not in (
      p_created_by_membership_id,
      coalesce(p_assignee_membership_id, p_created_by_membership_id)
    )
  then
    return false;
  end if;

  if p_related_entity_type is null then
    return p_actor_membership_id in (
      p_created_by_membership_id,
      coalesce(p_assignee_membership_id, p_created_by_membership_id)
    );
  end if;

  return public.task_relation_permitted(
    p_org_id, p_actor_membership_id, p_actor_role,
    p_related_entity_type, p_related_entity_id
  );
end
$$;

-- Internal helpers are deliberately unreachable from browser roles.
alter function public.resolve_task_actor_context(uuid) owner to postgres;
alter function public.task_request_fingerprint(jsonb) owner to postgres;
alter function public.claim_task_operation(uuid, uuid, text, text, uuid, public.organization_role) owner to postgres;
alter function public.task_result_snapshot(uuid, uuid) owner to postgres;
alter function public.finish_task_operation(uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb) owner to postgres;
alter function public.task_result_from_snapshot(jsonb, boolean) owner to postgres;
alter function public.task_relation_permitted(uuid, uuid, public.organization_role, text, uuid) owner to postgres;
alter function public.task_assignee_permitted(uuid, uuid, public.organization_role, uuid) owner to postgres;
alter function public.task_existing_access_permitted(uuid, uuid, public.organization_role, uuid, uuid, text, uuid) owner to postgres;

revoke all on function public.resolve_task_actor_context(uuid),
  public.task_request_fingerprint(jsonb),
  public.claim_task_operation(uuid, uuid, text, text, uuid, public.organization_role),
  public.task_result_snapshot(uuid, uuid),
  public.finish_task_operation(uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb),
  public.task_result_from_snapshot(jsonb, boolean),
  public.task_relation_permitted(uuid, uuid, public.organization_role, text, uuid),
  public.task_assignee_permitted(uuid, uuid, public.organization_role, uuid),
  public.task_existing_access_permitted(uuid, uuid, public.organization_role, uuid, uuid, text, uuid)
from public, anon, authenticated, service_role;

create function public.canonical_task_title(p_value text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_value text;
begin
  if p_value is null then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  v_value := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
  if pg_catalog.char_length(v_value) not between 1 and 200
    or v_value ~ '[<>[:cntrl:]]'
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

create function public.canonical_task_description(p_value text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_value text;
begin
  if p_value is null then
    return null;
  end if;
  v_value := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
  if v_value = '' then
    return null;
  end if;
  if pg_catalog.char_length(v_value) > 4000
    or v_value ~ '[<>[:cntrl:]]'
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

alter function public.canonical_task_title(text) owner to postgres;
alter function public.canonical_task_description(text) owner to postgres;
revoke all on function public.canonical_task_title(text),
  public.canonical_task_description(text)
from public, anon, authenticated, service_role;

create function public.create_task(
  p_org_id uuid,
  p_operation_id uuid,
  p_title text,
  p_description text default null,
  p_priority text default 'normal',
  p_assignee_membership_id uuid default null,
  p_due_at timestamptz default null,
  p_related_entity_type text default null,
  p_related_entity_id uuid default null
)
returns table(
  task_id uuid,
  status text,
  priority text,
  assignee_membership_id uuid,
  due_at timestamptz,
  completed_at timestamptz,
  canceled_at timestamptz,
  updated_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_title text;
  v_description text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_task_id uuid;
  v_relation_allowed boolean;
begin
  select * into v_actor
  from public.resolve_task_actor_context(p_org_id);

  if p_operation_id is null
    or p_priority is null
    or p_priority not in ('normal', 'high', 'urgent')
    or (p_related_entity_type is null) <> (p_related_entity_id is null)
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  v_title := public.canonical_task_title(p_title);
  v_description := public.canonical_task_description(p_description);
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1', 'create_task', v_title, v_description,
      p_priority, p_assignee_membership_id,
      case when p_due_at is null then null
        else extract(epoch from p_due_at)::text end,
      p_related_entity_type, p_related_entity_id
    )
  );

  v_snapshot := public.claim_task_operation(
    p_org_id, p_operation_id, 'create_task', v_fingerprint,
    v_actor.actor_membership_id, v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select *
    from public.task_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  v_relation_allowed := public.task_relation_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    p_related_entity_type, p_related_entity_id
  );
  if not v_relation_allowed then
    raise exception using errcode = '22023', message = 'TASK_RELATION_INVALID';
  end if;

  if not public.task_assignee_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    p_assignee_membership_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_ASSIGNEE_INVALID';
  end if;

  -- A non-supervisory unscoped Task must remain personal. A Salesperson may
  -- deliberately leave it unassigned only when the description carries the
  -- explicit operational justification.
  if v_actor.actor_role not in ('owner', 'administrator')
    and p_related_entity_type is null
    and p_assignee_membership_id is distinct from v_actor.actor_membership_id
    and not (
      v_actor.actor_role = 'salesperson'
      and p_assignee_membership_id is null
      and v_description is not null
    )
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  insert into public.tasks(
    organization_id, title, description, priority,
    assignee_membership_id, created_by_membership_id, due_at,
    related_entity_type, related_entity_id, origin, source_attention_key
  ) values (
    p_org_id, v_title, v_description, p_priority,
    p_assignee_membership_id, v_actor.actor_membership_id, p_due_at,
    p_related_entity_type, p_related_entity_id, 'manual', null
  ) returning id into v_task_id;

  v_snapshot := public.finish_task_operation(
    p_org_id, p_operation_id, 'create_task', v_fingerprint,
    v_task_id, v_actor.actor_membership_id, 'created', null,
    pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
      'title', v_title,
      'description', v_description,
      'status', 'open',
      'priority', p_priority,
      'assignee_membership_id', p_assignee_membership_id,
      'due_at', p_due_at,
      'related_entity_type', p_related_entity_type,
      'related_entity_id', p_related_entity_id,
      'origin', 'manual'
    ))
  );

  return query select *
  from public.task_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.create_task_from_attention(
  p_org_id uuid,
  p_operation_id uuid,
  p_attention_key text,
  p_title text,
  p_description text default null,
  p_priority text default 'normal',
  p_assignee_membership_id uuid default null,
  p_due_at timestamptz default null
)
returns table(
  task_id uuid,
  status text,
  priority text,
  assignee_membership_id uuid,
  due_at timestamptz,
  completed_at timestamptz,
  canceled_at timestamptz,
  updated_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_attention record;
  v_title text;
  v_description text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_task_id uuid;
  v_related_entity_type text;
  v_related_entity_id uuid;
begin
  select * into v_actor
  from public.resolve_task_actor_context(p_org_id);

  if p_operation_id is null
    or p_attention_key is null
    or p_attention_key !~ '^oa1_[0-9a-f]{64}$'
    or p_priority is null
    or p_priority not in ('normal', 'high', 'urgent')
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  v_title := public.canonical_task_title(p_title);
  v_description := public.canonical_task_description(p_description);
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1', 'create_task_from_attention',
      p_attention_key, v_title, v_description, p_priority,
      p_assignee_membership_id,
      case when p_due_at is null then null
        else extract(epoch from p_due_at)::text end
    )
  );

  v_snapshot := public.claim_task_operation(
    p_org_id, p_operation_id, 'create_task_from_attention', v_fingerprint,
    v_actor.actor_membership_id, v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select *
    from public.task_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  -- The browser supplies only the opaque stable key. F1 recomputes visibility,
  -- current condition existence, subject, and domain from authoritative state.
  select attention.* into v_attention
  from public.get_operational_attention(p_org_id, 200) as attention
  where attention.attention_key = p_attention_key;

  if not found then
    raise exception using
      errcode = '55000', message = 'TASK_ATTENTION_NOT_AVAILABLE';
  end if;

  if v_attention.subject_type in ('campaign', 'placement') then
    v_related_entity_type := v_attention.subject_type;
    v_related_entity_id := v_attention.subject_id;
  else
    v_related_entity_type := null;
    v_related_entity_id := null;
  end if;

  if not public.task_relation_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_related_entity_type, v_related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_RELATION_INVALID';
  end if;

  if not public.task_assignee_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    p_assignee_membership_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_ASSIGNEE_INVALID';
  end if;

  if exists (
    select 1 from public.tasks as task
    where task.organization_id = p_org_id
      and task.source_attention_key = p_attention_key
      and task.origin = 'from_attention'
      and task.status in ('open', 'in_progress')
  ) then
    raise exception using
      errcode = '55000', message = 'TASK_ATTENTION_ALREADY_ACTIVE';
  end if;

  insert into public.tasks(
    organization_id, title, description, priority,
    assignee_membership_id, created_by_membership_id, due_at,
    related_entity_type, related_entity_id, origin, source_attention_key
  ) values (
    p_org_id, v_title, v_description, p_priority,
    p_assignee_membership_id, v_actor.actor_membership_id, p_due_at,
    v_related_entity_type, v_related_entity_id,
    'from_attention', p_attention_key
  ) returning id into v_task_id;

  v_snapshot := public.finish_task_operation(
    p_org_id, p_operation_id, 'create_task_from_attention', v_fingerprint,
    v_task_id, v_actor.actor_membership_id, 'created', null,
    pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
      'title', v_title,
      'description', v_description,
      'status', 'open',
      'priority', p_priority,
      'assignee_membership_id', p_assignee_membership_id,
      'due_at', p_due_at,
      'related_entity_type', v_related_entity_type,
      'related_entity_id', v_related_entity_id,
      'origin', 'from_attention',
      'source_attention_key', p_attention_key
    ))
  );

  return query select *
  from public.task_result_from_snapshot(v_snapshot, false);
exception
  when unique_violation then
    if exists (
      select 1 from public.tasks as task
      where task.organization_id = p_org_id
        and task.source_attention_key = p_attention_key
        and task.origin = 'from_attention'
        and task.status in ('open', 'in_progress')
    ) then
      raise exception using
        errcode = '55000', message = 'TASK_ATTENTION_ALREADY_ACTIVE';
    end if;
    raise;
end
$$;

create function public.assign_task(
  p_org_id uuid,
  p_task_id uuid,
  p_operation_id uuid,
  p_assignee_membership_id uuid
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if p_task_id is null or p_operation_id is null then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1', 'assign_task', p_task_id,
      p_assignee_membership_id
    )
  );
  v_snapshot := public.claim_task_operation(
    p_org_id, p_operation_id, 'assign_task', v_fingerprint,
    v_actor.actor_membership_id, v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id
  for update;
  if not found or not public.task_existing_access_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_task.created_by_membership_id, v_task.assignee_membership_id,
    v_task.related_entity_type, v_task.related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed', 'canceled') then
    raise exception using errcode = '55000', message = 'TASK_TERMINAL';
  end if;
  if not public.task_assignee_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    p_assignee_membership_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_ASSIGNEE_INVALID';
  end if;
  if v_task.assignee_membership_id is not distinct from p_assignee_membership_id then
    raise exception using errcode = '55000', message = 'TASK_NO_CHANGE';
  end if;

  update public.tasks as task
  set assignee_membership_id = p_assignee_membership_id
  where task.organization_id = p_org_id and task.id = p_task_id;

  v_snapshot := public.finish_task_operation(
    p_org_id, p_operation_id, 'assign_task', v_fingerprint,
    p_task_id, v_actor.actor_membership_id, 'reassigned',
    pg_catalog.jsonb_build_object(
      'assignee_membership_id', v_task.assignee_membership_id
    ),
    pg_catalog.jsonb_build_object(
      'assignee_membership_id', p_assignee_membership_id
    )
  );
  return query select * from public.task_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.update_task_due_at(
  p_org_id uuid,
  p_task_id uuid,
  p_operation_id uuid,
  p_due_at timestamptz
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if p_task_id is null or p_operation_id is null then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1', 'update_task_due_at', p_task_id,
      case when p_due_at is null then null
        else extract(epoch from p_due_at)::text end
    )
  );
  v_snapshot := public.claim_task_operation(
    p_org_id, p_operation_id, 'update_task_due_at', v_fingerprint,
    v_actor.actor_membership_id, v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id
  for update;
  if not found or not public.task_existing_access_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_task.created_by_membership_id, v_task.assignee_membership_id,
    v_task.related_entity_type, v_task.related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed', 'canceled') then
    raise exception using errcode = '55000', message = 'TASK_TERMINAL';
  end if;
  if v_task.due_at is not distinct from p_due_at then
    raise exception using errcode = '55000', message = 'TASK_NO_CHANGE';
  end if;

  update public.tasks as task set due_at = p_due_at
  where task.organization_id = p_org_id and task.id = p_task_id;
  v_snapshot := public.finish_task_operation(
    p_org_id, p_operation_id, 'update_task_due_at', v_fingerprint,
    p_task_id, v_actor.actor_membership_id, 'due_date_changed',
    pg_catalog.jsonb_build_object('due_at', v_task.due_at),
    pg_catalog.jsonb_build_object('due_at', p_due_at)
  );
  return query select * from public.task_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.update_task_priority(
  p_org_id uuid,
  p_task_id uuid,
  p_operation_id uuid,
  p_priority text
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if p_task_id is null or p_operation_id is null
    or p_priority is null or p_priority not in ('normal', 'high', 'urgent')
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1', 'update_task_priority', p_task_id, p_priority
    )
  );
  v_snapshot := public.claim_task_operation(
    p_org_id, p_operation_id, 'update_task_priority', v_fingerprint,
    v_actor.actor_membership_id, v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id
  for update;
  if not found or not public.task_existing_access_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_task.created_by_membership_id, v_task.assignee_membership_id,
    v_task.related_entity_type, v_task.related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed', 'canceled') then
    raise exception using errcode = '55000', message = 'TASK_TERMINAL';
  end if;
  if v_task.priority = p_priority then
    raise exception using errcode = '55000', message = 'TASK_NO_CHANGE';
  end if;

  update public.tasks as task set priority = p_priority
  where task.organization_id = p_org_id and task.id = p_task_id;
  v_snapshot := public.finish_task_operation(
    p_org_id, p_operation_id, 'update_task_priority', v_fingerprint,
    p_task_id, v_actor.actor_membership_id, 'priority_changed',
    pg_catalog.jsonb_build_object('priority', v_task.priority),
    pg_catalog.jsonb_build_object('priority', p_priority)
  );
  return query select * from public.task_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.update_task_details(
  p_org_id uuid,
  p_task_id uuid,
  p_operation_id uuid,
  p_update_title boolean,
  p_title text,
  p_update_description boolean,
  p_description text
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_title text;
  v_description text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_previous jsonb := '{}'::jsonb;
  v_new jsonb := '{}'::jsonb;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if p_task_id is null or p_operation_id is null
    or p_update_title is null or p_update_description is null
    or not (p_update_title or p_update_description)
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  if p_update_title then
    v_title := public.canonical_task_title(p_title);
  end if;
  if p_update_description then
    v_description := public.canonical_task_description(p_description);
  end if;
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1', 'update_task_details', p_task_id,
      p_update_title, case when p_update_title then v_title else null end,
      p_update_description,
      case when p_update_description then v_description else null end
    )
  );
  v_snapshot := public.claim_task_operation(
    p_org_id, p_operation_id, 'update_task_details', v_fingerprint,
    v_actor.actor_membership_id, v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id
  for update;
  if not found or not public.task_existing_access_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_task.created_by_membership_id, v_task.assignee_membership_id,
    v_task.related_entity_type, v_task.related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed', 'canceled') then
    raise exception using errcode = '55000', message = 'TASK_TERMINAL';
  end if;
  if (not p_update_title or v_task.title = v_title)
    and (not p_update_description
      or v_task.description is not distinct from v_description)
  then
    raise exception using errcode = '55000', message = 'TASK_NO_CHANGE';
  end if;

  if p_update_title and v_task.title is distinct from v_title then
    v_previous := v_previous || pg_catalog.jsonb_build_object('title', v_task.title);
    v_new := v_new || pg_catalog.jsonb_build_object('title', v_title);
  end if;
  if p_update_description
    and v_task.description is distinct from v_description
  then
    v_previous := v_previous || pg_catalog.jsonb_build_object(
      'description', v_task.description
    );
    v_new := v_new || pg_catalog.jsonb_build_object(
      'description', v_description
    );
  end if;

  update public.tasks as task
  set title = case when p_update_title then v_title else task.title end,
      description = case when p_update_description
        then v_description else task.description end
  where task.organization_id = p_org_id and task.id = p_task_id;
  v_snapshot := public.finish_task_operation(
    p_org_id, p_operation_id, 'update_task_details', v_fingerprint,
    p_task_id, v_actor.actor_membership_id, 'details_updated',
    v_previous, v_new
  );
  return query select * from public.task_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.update_task_relation(
  p_org_id uuid,
  p_task_id uuid,
  p_operation_id uuid,
  p_related_entity_type text,
  p_related_entity_id uuid
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if p_task_id is null or p_operation_id is null
    or (p_related_entity_type is null) <> (p_related_entity_id is null)
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1', 'update_task_relation', p_task_id,
      p_related_entity_type, p_related_entity_id
    )
  );
  v_snapshot := public.claim_task_operation(
    p_org_id, p_operation_id, 'update_task_relation', v_fingerprint,
    v_actor.actor_membership_id, v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id
  for update;
  if not found or not public.task_existing_access_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_task.created_by_membership_id, v_task.assignee_membership_id,
    v_task.related_entity_type, v_task.related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed', 'canceled') then
    raise exception using errcode = '55000', message = 'TASK_TERMINAL';
  end if;
  if v_task.related_entity_type is not distinct from p_related_entity_type
    and v_task.related_entity_id is not distinct from p_related_entity_id
  then
    raise exception using errcode = '55000', message = 'TASK_NO_CHANGE';
  end if;
  if not public.task_relation_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    p_related_entity_type, p_related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_RELATION_INVALID';
  end if;

  update public.tasks as task
  set related_entity_type = p_related_entity_type,
      related_entity_id = p_related_entity_id
  where task.organization_id = p_org_id and task.id = p_task_id;
  v_snapshot := public.finish_task_operation(
    p_org_id, p_operation_id, 'update_task_relation', v_fingerprint,
    p_task_id, v_actor.actor_membership_id, 'relation_changed',
    pg_catalog.jsonb_build_object(
      'related_entity_type', v_task.related_entity_type,
      'related_entity_id', v_task.related_entity_id
    ),
    pg_catalog.jsonb_build_object(
      'related_entity_type', p_related_entity_type,
      'related_entity_id', p_related_entity_id
    )
  );
  return query select * from public.task_result_from_snapshot(v_snapshot, false);
end
$$;

-- Task events are the authoritative Task audit trail. F3B intentionally does
-- not duplicate fine-grained Task changes into public.audit_events.
alter function public.execute_task_transition(uuid, uuid, uuid, text, text, text)
  owner to postgres;
alter function public.create_task(uuid, uuid, text, text, text, uuid, timestamptz, text, uuid)
  owner to postgres;
alter function public.create_task_from_attention(uuid, uuid, text, text, text, text, uuid, timestamptz)
  owner to postgres;
alter function public.start_task(uuid, uuid, uuid) owner to postgres;
alter function public.return_task_to_open(uuid, uuid, uuid) owner to postgres;
alter function public.complete_task(uuid, uuid, uuid) owner to postgres;
alter function public.cancel_task(uuid, uuid, uuid) owner to postgres;
alter function public.assign_task(uuid, uuid, uuid, uuid) owner to postgres;
alter function public.update_task_due_at(uuid, uuid, uuid, timestamptz)
  owner to postgres;
alter function public.update_task_priority(uuid, uuid, uuid, text)
  owner to postgres;
alter function public.update_task_details(uuid, uuid, uuid, boolean, text, boolean, text)
  owner to postgres;
alter function public.update_task_relation(uuid, uuid, uuid, text, uuid)
  owner to postgres;

revoke all on function
  public.execute_task_transition(uuid, uuid, uuid, text, text, text)
from public, anon, authenticated, service_role;

revoke all on function
  public.create_task(uuid, uuid, text, text, text, uuid, timestamptz, text, uuid),
  public.create_task_from_attention(uuid, uuid, text, text, text, text, uuid, timestamptz),
  public.start_task(uuid, uuid, uuid),
  public.return_task_to_open(uuid, uuid, uuid),
  public.complete_task(uuid, uuid, uuid),
  public.cancel_task(uuid, uuid, uuid),
  public.assign_task(uuid, uuid, uuid, uuid),
  public.update_task_due_at(uuid, uuid, uuid, timestamptz),
  public.update_task_priority(uuid, uuid, uuid, text),
  public.update_task_details(uuid, uuid, uuid, boolean, text, boolean, text),
  public.update_task_relation(uuid, uuid, uuid, text, uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.create_task(uuid, uuid, text, text, text, uuid, timestamptz, text, uuid),
  public.create_task_from_attention(uuid, uuid, text, text, text, text, uuid, timestamptz),
  public.start_task(uuid, uuid, uuid),
  public.return_task_to_open(uuid, uuid, uuid),
  public.complete_task(uuid, uuid, uuid),
  public.cancel_task(uuid, uuid, uuid),
  public.assign_task(uuid, uuid, uuid, uuid),
  public.update_task_due_at(uuid, uuid, uuid, timestamptz),
  public.update_task_priority(uuid, uuid, uuid, text),
  public.update_task_details(uuid, uuid, uuid, boolean, text, boolean, text),
  public.update_task_relation(uuid, uuid, uuid, text, uuid)
to authenticated;

comment on function public.create_task(uuid, uuid, text, text, text, uuid, timestamptz, text, uuid) is
  'Creates one canonical manual Task through selected active Membership authority and immutable operation evidence.';
comment on function public.create_task_from_attention(uuid, uuid, text, text, text, text, uuid, timestamptz) is
  'Deliberately creates one Task only after F1 independently re-resolves the supplied opaque attention key for the current actor.';

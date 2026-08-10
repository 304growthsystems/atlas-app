-- Phase G3B materializes due Service Obligation calendar commitments and
-- records narrow terminal human-resolution evidence. It intentionally adds
-- no Task relation, assignment, attention, automation, delivery adapter, or
-- commercial state.

create table public.service_obligation_occurrences (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  service_obligation_id uuid not null,
  client_service_id uuid not null,
  scheduled_on date not null,
  status text not null default 'open',
  obligation_code_snapshot text not null,
  obligation_title_snapshot text not null,
  schedule_type_snapshot text not null,
  anchor_on_snapshot date not null,
  satisfied_at timestamptz,
  waived_at timestamptz,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_obligation_occurrences_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_obligation_occurrences_obligation_fk
    foreign key (organization_id, service_obligation_id)
    references public.service_obligations(organization_id, id),
  constraint service_obligation_occurrences_client_service_fk
    foreign key (organization_id, client_service_id)
    references public.client_services(organization_id, id),
  constraint service_obligation_occurrences_organization_id_key
    unique (organization_id, id),
  constraint service_obligation_occurrences_schedule_key
    unique (organization_id, service_obligation_id, scheduled_on),
  constraint service_obligation_occurrences_status_check check (
    status in ('open', 'satisfied', 'waived')
  ),
  constraint service_obligation_occurrences_code_snapshot_check check (
    obligation_code_snapshot ~ '^[a-z][a-z0-9_]{0,63}$'
  ),
  constraint service_obligation_occurrences_title_snapshot_check check (
    obligation_title_snapshot = pg_catalog.btrim(
      pg_catalog.normalize(obligation_title_snapshot, 'NFKC')
    )
    and pg_catalog.char_length(obligation_title_snapshot) between 1 and 160
    and obligation_title_snapshot !~ '[<>[:cntrl:]]'
  ),
  constraint service_obligation_occurrences_schedule_snapshot_check check (
    schedule_type_snapshot in ('one_time', 'weekly', 'monthly')
  ),
  constraint service_obligation_occurrences_timestamp_state_check check (
    (status = 'open'
      and satisfied_at is null and waived_at is null)
    or (status = 'satisfied'
      and satisfied_at is not null and waived_at is null)
    or (status = 'waived'
      and satisfied_at is null and waived_at is not null)
  )
);

create index service_obligation_occurrences_status_read_idx
  on public.service_obligation_occurrences(
    organization_id, service_obligation_id, status, scheduled_on, id
  );
create index service_obligation_occurrences_open_read_idx
  on public.service_obligation_occurrences(
    organization_id, service_obligation_id, scheduled_on, id
  ) where status = 'open';
create index service_obligation_occurrences_terminal_read_idx
  on public.service_obligation_occurrences(
    organization_id, service_obligation_id, status,
    (coalesce(satisfied_at, waived_at)) desc, scheduled_on, id
  ) where status <> 'open';

create table public.service_occurrence_resolution_evidence (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  occurrence_id uuid not null,
  actor_membership_id uuid not null,
  resolution_type text not null,
  summary text not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_occurrence_resolution_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_occurrence_resolution_occurrence_fk
    foreign key (organization_id, occurrence_id)
    references public.service_obligation_occurrences(organization_id, id),
  constraint service_occurrence_resolution_actor_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_occurrence_resolution_occurrence_key
    unique (organization_id, occurrence_id),
  constraint service_occurrence_resolution_type_check check (
    resolution_type in ('manual_completion', 'waiver')
  ),
  constraint service_occurrence_resolution_summary_check check (
    summary = pg_catalog.btrim(pg_catalog.normalize(summary, 'NFKC'))
    and pg_catalog.char_length(summary) between 1 and 1000
    and summary !~ '[<>[:cntrl:]]'
  )
);

create table public.service_occurrence_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  service_obligation_id uuid not null,
  occurrence_id uuid,
  command_type text not null,
  request_fingerprint_sha256_checksum text not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_occurrence_operations_pkey
    primary key (organization_id, operation_id),
  constraint service_occurrence_operations_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_occurrence_operations_obligation_fk
    foreign key (organization_id, service_obligation_id)
    references public.service_obligations(organization_id, id),
  constraint service_occurrence_operations_occurrence_fk
    foreign key (organization_id, occurrence_id)
    references public.service_obligation_occurrences(organization_id, id),
  constraint service_occurrence_operations_command_type_check check (
    command_type in ('materialize', 'satisfy', 'waive')
  ),
  constraint service_occurrence_operations_lineage_check check (
    (command_type = 'materialize' and occurrence_id is null)
    or (command_type in ('satisfy', 'waive') and occurrence_id is not null)
  ),
  constraint service_occurrence_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint service_occurrence_operations_result_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  )
);

create index service_occurrence_operations_chronology_idx
  on public.service_occurrence_operations(
    organization_id, service_obligation_id, created_at, operation_id
  );

create table public.service_occurrence_operation_results (
  organization_id uuid not null,
  operation_id uuid not null,
  result_ordinal integer not null,
  occurrence_id uuid not null,
  constraint service_occurrence_operation_results_pkey
    primary key (organization_id, operation_id, result_ordinal),
  constraint service_occurrence_operation_results_operation_fk
    foreign key (organization_id, operation_id)
    references public.service_occurrence_operations(organization_id, operation_id),
  constraint service_occurrence_operation_results_occurrence_fk
    foreign key (organization_id, occurrence_id)
    references public.service_obligation_occurrences(organization_id, id),
  constraint service_occurrence_operation_results_occurrence_key
    unique (organization_id, operation_id, occurrence_id),
  constraint service_occurrence_operation_results_ordinal_check check (
    result_ordinal between 1 and 200
  )
);

alter table public.service_obligation_occurrences owner to postgres;
alter table public.service_occurrence_resolution_evidence owner to postgres;
alter table public.service_occurrence_operations owner to postgres;
alter table public.service_occurrence_operation_results owner to postgres;
alter table public.service_obligation_occurrences enable row level security;
alter table public.service_occurrence_resolution_evidence enable row level security;
alter table public.service_occurrence_operations enable row level security;
alter table public.service_occurrence_operation_results enable row level security;
revoke all on table
  public.service_obligation_occurrences,
  public.service_occurrence_resolution_evidence,
  public.service_occurrence_operations,
  public.service_occurrence_operation_results
from public, anon, authenticated, service_role;

comment on table public.service_obligation_occurrences is
  'One authoritative due calendar commitment under a Service Obligation; materialized only for an eligible Organization-local scheduled date at or before today.';
comment on table public.service_occurrence_resolution_evidence is
  'Immutable human attestation for the one terminal resolution of a Service Obligation Occurrence; manual completion is not external verification.';
comment on table public.service_occurrence_operations is
  'Immutable Organization-scoped materialization and resolution command replay evidence.';
comment on table public.service_occurrence_operation_results is
  'Immutable ordered lineage from a materialization operation to occurrences it created.';

create function public.guard_service_obligation_occurrence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception using
      errcode = '55000', message = 'SERVICE_OCCURRENCE_DELETE_FORBIDDEN';
  end if;
  if new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.service_obligation_id is distinct from old.service_obligation_id
    or new.client_service_id is distinct from old.client_service_id
    or new.scheduled_on is distinct from old.scheduled_on
    or new.obligation_code_snapshot is distinct from old.obligation_code_snapshot
    or new.obligation_title_snapshot is distinct from old.obligation_title_snapshot
    or new.schedule_type_snapshot is distinct from old.schedule_type_snapshot
    or new.anchor_on_snapshot is distinct from old.anchor_on_snapshot
    or new.created_at is distinct from old.created_at
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_OCCURRENCE_IMMUTABLE_FIELD';
  end if;
  if old.status <> 'open'
    or (new.status = 'satisfied'
      and (new.satisfied_at is null or new.waived_at is not null))
    or (new.status = 'waived'
      and (new.satisfied_at is not null or new.waived_at is null))
    or new.status not in ('satisfied', 'waived')
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_OCCURRENCE_INVALID_STATE';
  end if;
  return new;
end
$$;

create function public.reject_service_occurrence_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000', message = 'SERVICE_OCCURRENCE_EVIDENCE_IMMUTABLE';
end
$$;

create trigger service_obligation_occurrences_set_updated_at
before update on public.service_obligation_occurrences
for each row execute function public.set_updated_at();
create trigger service_obligation_occurrences_validate_mutation
before update or delete on public.service_obligation_occurrences
for each row execute function public.guard_service_obligation_occurrence_mutation();
create trigger service_occurrence_resolution_evidence_reject_mutation
before update or delete on public.service_occurrence_resolution_evidence
for each row execute function public.reject_service_occurrence_evidence_mutation();
create trigger service_occurrence_operations_reject_mutation
before update or delete on public.service_occurrence_operations
for each row execute function public.reject_service_occurrence_evidence_mutation();
create trigger service_occurrence_operation_results_reject_mutation
before update or delete on public.service_occurrence_operation_results
for each row execute function public.reject_service_occurrence_evidence_mutation();

create function public.canonical_service_occurrence_summary(p_summary text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_summary text := pg_catalog.btrim(pg_catalog.normalize(p_summary, 'NFKC'));
begin
  if v_summary is null
    or pg_catalog.char_length(v_summary) not between 1 and 1000
    or v_summary ~ '[<>[:cntrl:]]'
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_INVALID_INPUT';
  end if;
  return v_summary;
end
$$;

create function public.claim_service_occurrence_operation(
  p_org_id uuid,
  p_operation_id uuid,
  p_command_type text,
  p_request_fingerprint text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operation public.service_occurrence_operations;
begin
  if p_operation_id is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_INVALID_INPUT';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'atlas_service_occurrence_operation:' || p_org_id::text || ':'
        || p_operation_id::text,
      0
    )
  );
  select operation.* into v_operation
  from public.service_occurrence_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;
  if found then
    if v_operation.command_type is distinct from p_command_type
      or v_operation.request_fingerprint_sha256_checksum
        is distinct from p_request_fingerprint
    then
      raise exception using
        errcode = '55000', message = 'SERVICE_OCCURRENCE_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.service_occurrence_day_eligible(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_client_service_id uuid,
  p_scheduled_on date,
  p_timezone text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_day_start timestamptz;
  v_day_end timestamptz;
  v_obligation_active boolean;
  v_client_service_active boolean;
begin
  if p_scheduled_on is null or p_timezone is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_INVALID_INPUT';
  end if;
  v_day_start := pg_catalog.timezone(p_timezone, p_scheduled_on::timestamp);
  v_day_end := pg_catalog.timezone(
    p_timezone, (p_scheduled_on + 1)::timestamp
  );

  select coalesce((
    select event.event_type = 'activated'
    from public.service_obligation_events as event
    where event.organization_id = p_org_id
      and event.service_obligation_id = p_service_obligation_id
      and event.event_type in ('activated', 'retired')
      and event.created_at <= v_day_start
    order by event.created_at desc, event.id desc
    limit 1
  ), false) or exists (
    select 1
    from public.service_obligation_events as event
    where event.organization_id = p_org_id
      and event.service_obligation_id = p_service_obligation_id
      and event.event_type = 'activated'
      and event.created_at > v_day_start
      and event.created_at < v_day_end
  ) into v_obligation_active;

  if not v_obligation_active then return false; end if;

  select coalesce((
    select event.event_type in ('activated', 'resumed')
    from public.client_service_events as event
    where event.organization_id = p_org_id
      and event.client_service_id = p_client_service_id
      and event.event_type in ('activated', 'paused', 'resumed', 'ended')
      and event.created_at <= v_day_start
    order by event.created_at desc, event.id desc
    limit 1
  ), false) or exists (
    select 1
    from public.client_service_events as event
    where event.organization_id = p_org_id
      and event.client_service_id = p_client_service_id
      and event.event_type in ('activated', 'resumed')
      and event.created_at > v_day_start
      and event.created_at < v_day_end
  ) into v_client_service_active;

  return v_client_service_active;
end
$$;

create function public.service_occurrence_next_schedule_date(
  p_schedule_type text,
  p_anchor_on date,
  p_current date
)
returns date
language plpgsql
immutable
security definer
set search_path = ''
as $$
begin
  if p_schedule_type = 'one_time' then return null; end if;
  return public.next_service_obligation_due_on(
    p_schedule_type, p_anchor_on, p_current + 1
  );
end
$$;

create function public.service_occurrence_materialization_result(
  p_snapshot jsonb,
  p_replayed boolean
)
returns table(
  created_occurrence_ids uuid[],
  created_count integer,
  has_more boolean,
  replayed boolean
)
language sql
immutable
security definer
set search_path = ''
as $$
  select
    coalesce(array(
      select value::uuid
      from pg_catalog.jsonb_array_elements_text(
        p_snapshot -> 'created_occurrence_ids'
      ) with ordinality as item(value, ordinal)
      order by item.ordinal
    ), array[]::uuid[]),
    (p_snapshot ->> 'created_count')::integer,
    (p_snapshot ->> 'has_more')::boolean,
    p_replayed
$$;

create function public.materialize_service_obligation_occurrences(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_operation_id uuid,
  p_limit integer default 100
)
returns table(
  created_occurrence_ids uuid[],
  created_count integer,
  has_more boolean,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_obligation public.service_obligations;
  v_client_service public.client_services;
  v_client_id uuid;
  v_timezone text;
  v_local_today date;
  v_activation_local_on date;
  v_candidate date;
  v_created_id uuid;
  v_created_ids uuid[] := array[]::uuid[];
  v_created_count integer := 0;
  v_has_more boolean := false;
  v_fingerprint text;
  v_snapshot jsonb;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_service_obligation_id is null
    or p_limit is null or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_INVALID_INPUT';
  end if;
  v_fingerprint := public.service_obligation_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-occurrence-command.v1', 'materialize',
      p_service_obligation_id, p_limit
    )
  );
  v_snapshot := public.claim_service_occurrence_operation(
    p_org_id, p_operation_id, 'materialize', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_occurrence_materialization_result(v_snapshot, true);
    return;
  end if;

  select obligation.client_service_id, client_service.client_id
  into v_obligation.client_service_id, v_client_id
  from public.service_obligations as obligation
  join public.client_services as client_service
    on client_service.organization_id = obligation.organization_id
    and client_service.id = obligation.client_service_id
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_NOT_FOUND';
  end if;

  perform 1 from public.clients as client
  where client.organization_id = p_org_id and client.id = v_client_id
  for update;
  select client_service.* into v_client_service
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = v_obligation.client_service_id
  for update;
  select obligation.* into v_obligation
  from public.service_obligations as obligation
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_NOT_FOUND';
  end if;

  v_local_today := public.client_service_effective_date(p_org_id, v_instant);
  select organization.timezone into v_timezone
  from public.organizations as organization
  where organization.id = p_org_id;
  select (pg_catalog.timezone(v_timezone, event.created_at))::date
  into v_activation_local_on
  from public.service_obligation_events as event
  where event.organization_id = p_org_id
    and event.service_obligation_id = p_service_obligation_id
    and event.event_type = 'activated'
  order by event.created_at, event.id
  limit 1;

  if v_activation_local_on is not null then
    v_candidate := public.next_service_obligation_due_on(
      v_obligation.schedule_type,
      v_obligation.anchor_on,
      greatest(v_obligation.anchor_on, v_activation_local_on)
    );
  end if;

  while v_candidate is not null and v_candidate <= v_local_today loop
    if public.service_occurrence_day_eligible(
      p_org_id, p_service_obligation_id, v_obligation.client_service_id,
      v_candidate, v_timezone
    ) and not exists (
      select 1
      from public.service_obligation_occurrences as occurrence
      where occurrence.organization_id = p_org_id
        and occurrence.service_obligation_id = p_service_obligation_id
        and occurrence.scheduled_on = v_candidate
    ) then
      if v_created_count >= p_limit then
        v_has_more := true;
        exit;
      end if;
      insert into public.service_obligation_occurrences(
        organization_id, service_obligation_id, client_service_id,
        scheduled_on, status, obligation_code_snapshot,
        obligation_title_snapshot, schedule_type_snapshot,
        anchor_on_snapshot, created_at, updated_at
      ) values (
        p_org_id, p_service_obligation_id, v_obligation.client_service_id,
        v_candidate, 'open',
        public.canonical_service_obligation_code(v_obligation.code),
        public.canonical_service_obligation_title(v_obligation.title),
        public.canonical_service_obligation_schedule_type(
          v_obligation.schedule_type
        ),
        v_obligation.anchor_on, v_instant, v_instant
      )
      on conflict (organization_id, service_obligation_id, scheduled_on)
      do nothing
      returning id into v_created_id;
      if v_created_id is not null then
        v_created_ids := pg_catalog.array_append(v_created_ids, v_created_id);
        v_created_count := v_created_count + 1;
      end if;
      v_created_id := null;
    end if;
    v_candidate := public.service_occurrence_next_schedule_date(
      v_obligation.schedule_type, v_obligation.anchor_on, v_candidate
    );
  end loop;

  v_snapshot := pg_catalog.jsonb_build_object(
    'created_occurrence_ids', pg_catalog.to_jsonb(v_created_ids),
    'created_count', v_created_count,
    'has_more', v_has_more
  );
  insert into public.service_occurrence_operations(
    organization_id, operation_id, service_obligation_id, occurrence_id,
    command_type, request_fingerprint_sha256_checksum,
    result_snapshot, created_at
  ) values (
    p_org_id, p_operation_id, p_service_obligation_id, null,
    'materialize', v_fingerprint, v_snapshot, v_instant
  );
  insert into public.service_occurrence_operation_results(
    organization_id, operation_id, result_ordinal, occurrence_id
  )
  select p_org_id, p_operation_id, item.ordinality::integer, item.occurrence_id
  from pg_catalog.unnest(v_created_ids) with ordinality
    as item(occurrence_id, ordinality);

  return query select *
  from public.service_occurrence_materialization_result(v_snapshot, false);
end
$$;

create function public.service_occurrence_resolution_result(
  p_snapshot jsonb,
  p_replayed boolean
)
returns table(
  service_obligation_occurrence_id uuid,
  status text,
  satisfied_at timestamptz,
  waived_at timestamptz,
  resolution_summary text,
  replayed boolean
)
language sql
immutable
security definer
set search_path = ''
as $$
  select
    (p_snapshot ->> 'service_obligation_occurrence_id')::uuid,
    p_snapshot ->> 'status',
    (p_snapshot ->> 'satisfied_at')::timestamptz,
    (p_snapshot ->> 'waived_at')::timestamptz,
    p_snapshot ->> 'resolution_summary',
    p_replayed
$$;

create function public.resolve_service_obligation_occurrence(
  p_org_id uuid,
  p_occurrence_id uuid,
  p_operation_id uuid,
  p_summary text,
  p_command_type text
)
returns table(
  service_obligation_occurrence_id uuid,
  status text,
  satisfied_at timestamptz,
  waived_at timestamptz,
  resolution_summary text,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_occurrence public.service_obligation_occurrences;
  v_summary text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_occurrence_id is null or p_command_type not in ('satisfy', 'waive') then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_INVALID_INPUT';
  end if;
  v_summary := public.canonical_service_occurrence_summary(p_summary);
  v_fingerprint := public.service_obligation_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-occurrence-command.v1', p_command_type,
      p_occurrence_id, v_summary
    )
  );
  v_snapshot := public.claim_service_occurrence_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_occurrence_resolution_result(v_snapshot, true);
    return;
  end if;

  select occurrence.* into v_occurrence
  from public.service_obligation_occurrences as occurrence
  where occurrence.organization_id = p_org_id
    and occurrence.id = p_occurrence_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_NOT_FOUND';
  end if;
  if v_occurrence.status <> 'open' then
    raise exception using
      errcode = '55000', message = 'SERVICE_OCCURRENCE_INVALID_STATE';
  end if;

  if p_command_type = 'satisfy' then
    update public.service_obligation_occurrences as occurrence
    set status = 'satisfied', satisfied_at = v_instant
    where occurrence.organization_id = p_org_id
      and occurrence.id = p_occurrence_id;
  else
    update public.service_obligation_occurrences as occurrence
    set status = 'waived', waived_at = v_instant
    where occurrence.organization_id = p_org_id
      and occurrence.id = p_occurrence_id;
  end if;
  insert into public.service_occurrence_resolution_evidence(
    organization_id, occurrence_id, actor_membership_id,
    resolution_type, summary, created_at
  ) values (
    p_org_id, p_occurrence_id, v_actor.actor_membership_id,
    case when p_command_type = 'satisfy'
      then 'manual_completion' else 'waiver' end,
    v_summary, v_instant
  );

  v_snapshot := pg_catalog.jsonb_build_object(
    'service_obligation_occurrence_id', p_occurrence_id,
    'status', case when p_command_type = 'satisfy'
      then 'satisfied' else 'waived' end,
    'satisfied_at', case when p_command_type = 'satisfy'
      then v_instant else null end,
    'waived_at', case when p_command_type = 'waive'
      then v_instant else null end,
    'resolution_summary', v_summary
  );
  insert into public.service_occurrence_operations(
    organization_id, operation_id, service_obligation_id, occurrence_id,
    command_type, request_fingerprint_sha256_checksum,
    result_snapshot, created_at
  ) values (
    p_org_id, p_operation_id, v_occurrence.service_obligation_id,
    p_occurrence_id, p_command_type, v_fingerprint, v_snapshot, v_instant
  );
  return query select *
  from public.service_occurrence_resolution_result(v_snapshot, false);
end
$$;

create function public.satisfy_service_obligation_occurrence(
  p_org_id uuid,
  p_occurrence_id uuid,
  p_operation_id uuid,
  p_summary text
)
returns table(
  service_obligation_occurrence_id uuid,
  status text,
  satisfied_at timestamptz,
  waived_at timestamptz,
  resolution_summary text,
  replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.resolve_service_obligation_occurrence(
    p_org_id, p_occurrence_id, p_operation_id, p_summary, 'satisfy'
  )
$$;

create function public.waive_service_obligation_occurrence(
  p_org_id uuid,
  p_occurrence_id uuid,
  p_operation_id uuid,
  p_summary text
)
returns table(
  service_obligation_occurrence_id uuid,
  status text,
  satisfied_at timestamptz,
  waived_at timestamptz,
  resolution_summary text,
  replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.resolve_service_obligation_occurrence(
    p_org_id, p_occurrence_id, p_operation_id, p_summary, 'waive'
  )
$$;

create function public.get_service_obligation_occurrences(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_scope text default 'open',
  p_limit integer default 100
)
returns table(
  service_obligation_occurrence_id uuid,
  obligation_code text,
  obligation_title text,
  scheduled_on date,
  status text,
  is_overdue boolean,
  satisfied_at timestamptz,
  waived_at timestamptz,
  resolution_summary text,
  created_at timestamptz,
  can_satisfy boolean,
  can_waive boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_local_today date;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);
  if p_service_obligation_id is null
    or p_scope is null or p_scope not in ('open', 'satisfied', 'waived', 'all')
    or p_limit is null or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_INVALID_INPUT';
  end if;
  if v_actor.actor_role in ('finance', 'designer', 'advertiser') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_local_today := public.client_service_effective_date(p_org_id, v_instant);

  return query
  select
    occurrence.id,
    occurrence.obligation_code_snapshot,
    occurrence.obligation_title_snapshot,
    occurrence.scheduled_on,
    occurrence.status,
    occurrence.status = 'open' and occurrence.scheduled_on < v_local_today,
    occurrence.satisfied_at,
    occurrence.waived_at,
    case when v_actor.actor_role = 'salesperson'
      then null else evidence.summary end,
    occurrence.created_at,
    v_actor.actor_role in ('owner', 'administrator')
      and occurrence.status = 'open',
    v_actor.actor_role in ('owner', 'administrator')
      and occurrence.status = 'open'
  from public.service_obligation_occurrences as occurrence
  join public.service_obligations as obligation
    on obligation.organization_id = occurrence.organization_id
    and obligation.id = occurrence.service_obligation_id
  join public.client_services as client_service
    on client_service.organization_id = occurrence.organization_id
    and client_service.id = occurrence.client_service_id
  join public.clients as client
    on client.organization_id = client_service.organization_id
    and client.id = client_service.client_id
  left join public.service_occurrence_resolution_evidence as evidence
    on evidence.organization_id = occurrence.organization_id
    and evidence.occurrence_id = occurrence.id
  where occurrence.organization_id = p_org_id
    and occurrence.service_obligation_id = p_service_obligation_id
    and (p_scope = 'all' or occurrence.status = p_scope)
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id
          = v_actor.actor_membership_id
        and obligation.status = 'active'
      )
    )
  order by
    case when occurrence.status = 'open' then 0 else 1 end,
    case when occurrence.status = 'open' then
      case when occurrence.scheduled_on < v_local_today then 0 else 1 end
    end,
    case when occurrence.status = 'open' then occurrence.scheduled_on end,
    case when occurrence.status <> 'open'
      then coalesce(occurrence.satisfied_at, occurrence.waived_at)
    end desc,
    case when occurrence.status <> 'open' then occurrence.scheduled_on end,
    occurrence.id
  limit p_limit;
end
$$;

alter function public.guard_service_obligation_occurrence_mutation()
  owner to postgres;
alter function public.reject_service_occurrence_evidence_mutation()
  owner to postgres;
alter function public.canonical_service_occurrence_summary(text)
  owner to postgres;
alter function public.claim_service_occurrence_operation(uuid, uuid, text, text)
  owner to postgres;
alter function public.service_occurrence_day_eligible(
  uuid, uuid, uuid, date, text
) owner to postgres;
alter function public.service_occurrence_next_schedule_date(text, date, date)
  owner to postgres;
alter function public.service_occurrence_materialization_result(jsonb, boolean)
  owner to postgres;
alter function public.service_occurrence_resolution_result(jsonb, boolean)
  owner to postgres;
alter function public.resolve_service_obligation_occurrence(
  uuid, uuid, uuid, text, text
) owner to postgres;
alter function public.materialize_service_obligation_occurrences(
  uuid, uuid, uuid, integer
) owner to postgres;
alter function public.satisfy_service_obligation_occurrence(
  uuid, uuid, uuid, text
) owner to postgres;
alter function public.waive_service_obligation_occurrence(
  uuid, uuid, uuid, text
) owner to postgres;
alter function public.get_service_obligation_occurrences(
  uuid, uuid, text, integer
) owner to postgres;

revoke all on function
  public.guard_service_obligation_occurrence_mutation(),
  public.reject_service_occurrence_evidence_mutation(),
  public.canonical_service_occurrence_summary(text),
  public.claim_service_occurrence_operation(uuid, uuid, text, text),
  public.service_occurrence_day_eligible(uuid, uuid, uuid, date, text),
  public.service_occurrence_next_schedule_date(text, date, date),
  public.service_occurrence_materialization_result(jsonb, boolean),
  public.service_occurrence_resolution_result(jsonb, boolean),
  public.resolve_service_obligation_occurrence(uuid, uuid, uuid, text, text)
from public, anon, authenticated, service_role;

revoke all on function
  public.materialize_service_obligation_occurrences(uuid, uuid, uuid, integer),
  public.satisfy_service_obligation_occurrence(uuid, uuid, uuid, text),
  public.waive_service_obligation_occurrence(uuid, uuid, uuid, text),
  public.get_service_obligation_occurrences(uuid, uuid, text, integer)
from public, anon, authenticated, service_role;

grant execute on function
  public.materialize_service_obligation_occurrences(uuid, uuid, uuid, integer),
  public.satisfy_service_obligation_occurrence(uuid, uuid, uuid, text),
  public.waive_service_obligation_occurrence(uuid, uuid, uuid, text),
  public.get_service_obligation_occurrences(uuid, uuid, text, integer)
to authenticated;

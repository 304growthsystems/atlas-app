-- Phase G3A introduces durable delivery commitments and deterministic calendar
-- semantics only. Occurrences, completion evidence, Tasks, assignments,
-- pricing, billing, automation, and external identifiers remain deferred.

create table public.service_obligations (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  client_service_id uuid not null,
  code text not null,
  title text not null,
  description text,
  status text not null default 'draft',
  schedule_type text not null,
  anchor_on date not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_obligations_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_obligations_client_service_fk
    foreign key (organization_id, client_service_id)
    references public.client_services(organization_id, id),
  constraint service_obligations_organization_id_key
    unique (organization_id, id),
  constraint service_obligations_service_code_key
    unique (organization_id, client_service_id, code),
  constraint service_obligations_code_check check (
    code ~ '^[a-z][a-z0-9_]{0,63}$'
  ),
  constraint service_obligations_title_check check (
    title = pg_catalog.btrim(pg_catalog.normalize(title, 'NFKC'))
    and pg_catalog.char_length(title) between 1 and 160
    and title !~ '[<>[:cntrl:]]'
  ),
  constraint service_obligations_description_check check (
    description is null or (
      description = pg_catalog.btrim(
        pg_catalog.normalize(description, 'NFKC')
      )
      and pg_catalog.char_length(description) between 1 and 1000
      and description !~ '[<>[:cntrl:]]'
    )
  ),
  constraint service_obligations_status_check check (
    status in ('draft', 'active', 'retired')
  ),
  constraint service_obligations_schedule_type_check check (
    schedule_type in ('one_time', 'weekly', 'monthly')
  )
);

create index service_obligations_service_status_read_idx
  on public.service_obligations(
    organization_id, client_service_id, status, created_at, id
  );

alter table public.service_obligations owner to postgres;
alter table public.service_obligations enable row level security;
revoke all on table public.service_obligations
  from public, anon, authenticated, service_role;

comment on table public.service_obligations is
  'A repeatable or one-time delivery commitment under one Client Service. It is a schedule definition, not an occurrence, completion record, Task, assignment, or commercial term.';
comment on column public.service_obligations.code is
  'Immutable Client-Service-scoped stable machine identifier.';
comment on column public.service_obligations.anchor_on is
  'Business calendar date interpreted in the Organization authoritative timezone; never a UTC instant.';
comment on column public.service_obligations.schedule_type is
  'Closed G3A taxonomy: one_time, weekly, or monthly.';

create function public.guard_service_obligation_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_DELETE_FORBIDDEN';
  end if;

  if new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.client_service_id is distinct from old.client_service_id
    or new.code is distinct from old.code
    or new.created_at is distinct from old.created_at
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_IMMUTABLE_FIELD';
  end if;

  if old.status = 'retired' then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_INVALID_STATE';
  end if;

  if new.status is distinct from old.status then
    if (old.status, new.status) not in (
      ('draft', 'active'), ('draft', 'retired'), ('active', 'retired')
    ) or new.title is distinct from old.title
      or new.description is distinct from old.description
      or new.schedule_type is distinct from old.schedule_type
      or new.anchor_on is distinct from old.anchor_on
    then
      raise exception using
        errcode = '55000', message = 'SERVICE_OBLIGATION_INVALID_STATE';
    end if;
  elsif old.status = 'active' and (
    new.schedule_type is distinct from old.schedule_type
    or new.anchor_on is distinct from old.anchor_on
  ) then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_SCHEDULE_IMMUTABLE';
  end if;
  return new;
end
$$;

alter function public.guard_service_obligation_mutation() owner to postgres;
revoke all on function public.guard_service_obligation_mutation()
  from public, anon, authenticated, service_role;

create trigger service_obligations_set_updated_at
before update on public.service_obligations
for each row execute function public.set_updated_at();
create trigger service_obligations_validate_mutation
before update or delete on public.service_obligations
for each row execute function public.guard_service_obligation_mutation();

create table public.service_obligation_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  service_obligation_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null,
  previous_values jsonb,
  new_values jsonb,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_obligation_events_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_obligation_events_obligation_fk
    foreign key (organization_id, service_obligation_id)
    references public.service_obligations(organization_id, id),
  constraint service_obligation_events_actor_membership_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_obligation_events_lineage_key
    unique (organization_id, service_obligation_id, id),
  constraint service_obligation_events_event_type_check check (
    event_type in (
      'created', 'details_updated', 'schedule_updated', 'activated', 'retired'
    )
  ),
  constraint service_obligation_events_previous_values_check check (
    previous_values is null
    or pg_catalog.jsonb_typeof(previous_values) = 'object'
  ),
  constraint service_obligation_events_new_values_check check (
    new_values is null
    or pg_catalog.jsonb_typeof(new_values) = 'object'
  )
);

create index service_obligation_events_chronology_idx
  on public.service_obligation_events(
    organization_id, service_obligation_id, created_at, id
  );

create table public.service_obligation_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  service_obligation_id uuid not null,
  command_type text not null,
  request_fingerprint_sha256_checksum text not null,
  service_obligation_event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_obligation_operations_pkey
    primary key (organization_id, operation_id),
  constraint service_obligation_operations_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_obligation_operations_obligation_fk
    foreign key (organization_id, service_obligation_id)
    references public.service_obligations(organization_id, id),
  constraint service_obligation_operations_event_lineage_fk
    foreign key (
      organization_id, service_obligation_id, service_obligation_event_id
    ) references public.service_obligation_events(
      organization_id, service_obligation_id, id
    ),
  constraint service_obligation_operations_command_type_check check (
    command_type in ('create', 'update', 'activate', 'retire')
  ),
  constraint service_obligation_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint service_obligation_operations_result_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  ),
  constraint service_obligation_operations_event_key
    unique (service_obligation_event_id)
);

create index service_obligation_operations_chronology_idx
  on public.service_obligation_operations(
    organization_id, service_obligation_id, created_at, operation_id
  );

alter table public.service_obligation_events owner to postgres;
alter table public.service_obligation_operations owner to postgres;
alter table public.service_obligation_events enable row level security;
alter table public.service_obligation_operations enable row level security;
revoke all on table
  public.service_obligation_events,
  public.service_obligation_operations
from public, anon, authenticated, service_role;

comment on table public.service_obligation_events is
  'Immutable Service Obligation definition, schedule, and lifecycle evidence; never occurrence completion evidence.';
comment on table public.service_obligation_operations is
  'Immutable Organization-scoped Service Obligation command replay evidence.';

create function public.reject_service_obligation_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000', message = 'SERVICE_OBLIGATION_EVIDENCE_IMMUTABLE';
end
$$;

alter function public.reject_service_obligation_evidence_mutation()
  owner to postgres;
revoke all on function public.reject_service_obligation_evidence_mutation()
  from public, anon, authenticated, service_role;

create trigger service_obligation_events_reject_mutation
before update or delete on public.service_obligation_events
for each row execute function public.reject_service_obligation_evidence_mutation();
create trigger service_obligation_operations_reject_mutation
before update or delete on public.service_obligation_operations
for each row execute function public.reject_service_obligation_evidence_mutation();

create function public.resolve_service_obligation_actor_context(p_org_id uuid)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_org_id is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  return query
  select context.actor_user_id, context.actor_membership_id, context.actor_role
  from public.resolve_client_service_actor_context(p_org_id) as context;
end
$$;

create function public.canonical_service_obligation_code(p_code text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
begin
  if p_code is null or p_code !~ '^[a-z][a-z0-9_]{0,63}$' then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  return p_code;
end
$$;

create function public.canonical_service_obligation_title(p_title text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_title text := pg_catalog.btrim(pg_catalog.normalize(p_title, 'NFKC'));
begin
  if v_title is null
    or pg_catalog.char_length(v_title) not between 1 and 160
    or v_title ~ '[<>[:cntrl:]]'
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  return v_title;
end
$$;

create function public.canonical_service_obligation_description(
  p_description text
)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_description text;
begin
  if p_description is null then return null; end if;
  v_description := pg_catalog.btrim(
    pg_catalog.normalize(p_description, 'NFKC')
  );
  if pg_catalog.char_length(v_description) not between 1 and 1000
    or v_description ~ '[<>[:cntrl:]]'
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  return v_description;
end
$$;

create function public.canonical_service_obligation_schedule_type(
  p_schedule_type text
)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
begin
  if p_schedule_type is null
    or p_schedule_type not in ('one_time', 'weekly', 'monthly')
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  return p_schedule_type;
end
$$;

create function public.service_obligation_month_date(
  p_anchor_on date,
  p_month_offset integer
)
returns date
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_month_start date;
  v_last_day integer;
  v_anchor_day integer;
begin
  if p_anchor_on is null or p_month_offset is null or p_month_offset < 0 then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  v_month_start := (
    pg_catalog.date_trunc('month', p_anchor_on::timestamp)
      + (p_month_offset * interval '1 month')
  )::date;
  v_last_day := extract(
    day from (v_month_start + interval '1 month - 1 day')
  )::integer;
  v_anchor_day := extract(day from p_anchor_on)::integer;
  return v_month_start + least(v_anchor_day, v_last_day) - 1;
end
$$;

create function public.is_service_obligation_scheduled_on(
  p_schedule_type text,
  p_anchor_on date,
  p_scheduled_on date
)
returns boolean
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_month_offset integer;
begin
  if p_anchor_on is null or p_scheduled_on is null
    or p_schedule_type is null
    or p_schedule_type not in ('one_time', 'weekly', 'monthly')
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  if p_scheduled_on < p_anchor_on then return false; end if;
  if p_schedule_type = 'one_time' then
    return p_scheduled_on = p_anchor_on;
  elsif p_schedule_type = 'weekly' then
    return (p_scheduled_on - p_anchor_on) % 7 = 0;
  end if;
  v_month_offset :=
    (extract(year from p_scheduled_on)::integer
      - extract(year from p_anchor_on)::integer) * 12
    + extract(month from p_scheduled_on)::integer
    - extract(month from p_anchor_on)::integer;
  return p_scheduled_on = public.service_obligation_month_date(
    p_anchor_on, v_month_offset
  );
end
$$;

create function public.next_service_obligation_due_on(
  p_schedule_type text,
  p_anchor_on date,
  p_on_or_after date
)
returns date
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_month_offset integer;
  v_candidate date;
  v_day_offset integer;
begin
  if p_anchor_on is null or p_on_or_after is null
    or p_schedule_type is null
    or p_schedule_type not in ('one_time', 'weekly', 'monthly')
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  if p_schedule_type = 'one_time' then
    return case when p_on_or_after <= p_anchor_on then p_anchor_on else null end;
  elsif p_schedule_type = 'weekly' then
    if p_on_or_after <= p_anchor_on then return p_anchor_on; end if;
    v_day_offset := p_on_or_after - p_anchor_on;
    return p_anchor_on + (((v_day_offset + 6) / 7) * 7);
  end if;
  if p_on_or_after <= p_anchor_on then return p_anchor_on; end if;
  v_month_offset :=
    (extract(year from p_on_or_after)::integer
      - extract(year from p_anchor_on)::integer) * 12
    + extract(month from p_on_or_after)::integer
    - extract(month from p_anchor_on)::integer;
  v_candidate := public.service_obligation_month_date(
    p_anchor_on, v_month_offset
  );
  if v_candidate < p_on_or_after then
    v_candidate := public.service_obligation_month_date(
      p_anchor_on, v_month_offset + 1
    );
  end if;
  return v_candidate;
end
$$;

create function public.service_obligation_request_fingerprint(p_request jsonb)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(p_request::text, 'UTF8'), 'sha256'
    ),
    'hex'
  )
$$;

create function public.service_obligation_result_snapshot(
  p_org_id uuid,
  p_service_obligation_id uuid
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'service_obligation_id', obligation.id,
    'code', obligation.code,
    'title', obligation.title,
    'description', obligation.description,
    'status', obligation.status,
    'schedule_type', obligation.schedule_type,
    'anchor_on', obligation.anchor_on,
    'created_at', obligation.created_at,
    'updated_at', obligation.updated_at
  )
  from public.service_obligations as obligation
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id
$$;

create function public.service_obligation_result_from_snapshot(
  p_snapshot jsonb,
  p_replayed boolean
)
returns table(
  service_obligation_id uuid,
  code text,
  title text,
  description text,
  status text,
  schedule_type text,
  anchor_on date,
  created_at timestamptz,
  updated_at timestamptz,
  replayed boolean
)
language sql
immutable
security definer
set search_path = ''
as $$
  select
    (p_snapshot ->> 'service_obligation_id')::uuid,
    p_snapshot ->> 'code',
    p_snapshot ->> 'title',
    p_snapshot ->> 'description',
    p_snapshot ->> 'status',
    p_snapshot ->> 'schedule_type',
    (p_snapshot ->> 'anchor_on')::date,
    (p_snapshot ->> 'created_at')::timestamptz,
    (p_snapshot ->> 'updated_at')::timestamptz,
    p_replayed
$$;

create function public.claim_service_obligation_operation(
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
  v_operation public.service_obligation_operations;
begin
  if p_operation_id is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'atlas_service_obligation_operation:' || p_org_id::text || ':'
        || p_operation_id::text,
      0
    )
  );
  select operation.* into v_operation
  from public.service_obligation_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;
  if found then
    if v_operation.command_type is distinct from p_command_type
      or v_operation.request_fingerprint_sha256_checksum
        is distinct from p_request_fingerprint
    then
      raise exception using
        errcode = '55000', message = 'SERVICE_OBLIGATION_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.finish_service_obligation_operation(
  p_org_id uuid,
  p_operation_id uuid,
  p_command_type text,
  p_request_fingerprint text,
  p_service_obligation_id uuid,
  p_actor_membership_id uuid,
  p_event_type text,
  p_previous_values jsonb,
  p_new_values jsonb,
  p_evidence_at timestamptz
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
  insert into public.service_obligation_events(
    organization_id, service_obligation_id, actor_membership_id,
    event_type, previous_values, new_values, created_at
  ) values (
    p_org_id, p_service_obligation_id, p_actor_membership_id,
    p_event_type, p_previous_values, p_new_values, p_evidence_at
  ) returning id into v_event_id;
  v_snapshot := public.service_obligation_result_snapshot(
    p_org_id, p_service_obligation_id
  );
  if v_snapshot is null then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_NOT_FOUND';
  end if;
  insert into public.service_obligation_operations(
    organization_id, operation_id, service_obligation_id, command_type,
    request_fingerprint_sha256_checksum, service_obligation_event_id,
    result_snapshot, created_at
  ) values (
    p_org_id, p_operation_id, p_service_obligation_id, p_command_type,
    p_request_fingerprint, v_event_id, v_snapshot, p_evidence_at
  );
  return v_snapshot;
end
$$;

create function public.get_service_obligations(
  p_org_id uuid,
  p_client_service_id uuid,
  p_scope text default 'current',
  p_limit integer default 100
)
returns table(
  service_obligation_id uuid,
  code text,
  title text,
  description text,
  status text,
  schedule_type text,
  anchor_on date,
  next_due_on date,
  created_at timestamptz,
  updated_at timestamptz,
  can_edit boolean,
  can_activate boolean,
  can_retire boolean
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
  if p_client_service_id is null
    or p_scope is null
    or p_scope not in ('current', 'retired', 'all')
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  if v_actor.actor_role in ('finance', 'designer', 'advertiser') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_local_today := public.client_service_effective_date(p_org_id, v_instant);

  return query
  select
    obligation.id,
    obligation.code,
    obligation.title,
    obligation.description,
    obligation.status,
    obligation.schedule_type,
    obligation.anchor_on,
    case
      when obligation.status = 'retired' then null
      when obligation.schedule_type = 'one_time' then obligation.anchor_on
      else public.next_service_obligation_due_on(
        obligation.schedule_type, obligation.anchor_on, v_local_today
      )
    end,
    obligation.created_at,
    obligation.updated_at,
    (
      v_actor.actor_role in ('owner', 'administrator')
      and obligation.status in ('draft', 'active')
      and client_service.status <> 'ended'
    ) or (
      v_actor.actor_role = 'sales_manager'
      and obligation.status = 'draft'
      and client_service.status <> 'ended'
    ),
    v_actor.actor_role in ('owner', 'administrator')
      and obligation.status = 'draft'
      and client_service.status = 'active'
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator')
      and obligation.status in ('draft', 'active')
  from public.service_obligations as obligation
  join public.client_services as client_service
    on client_service.organization_id = obligation.organization_id
    and client_service.id = obligation.client_service_id
  join public.clients as client
    on client.organization_id = client_service.organization_id
    and client.id = client_service.client_id
  where obligation.organization_id = p_org_id
    and obligation.client_service_id = p_client_service_id
    and (
      p_scope = 'all'
      or (p_scope = 'current' and obligation.status in ('draft', 'active'))
      or (p_scope = 'retired' and obligation.status = 'retired')
    )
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
    case obligation.status
      when 'active' then 1 when 'draft' then 2 else 3
    end,
    pg_catalog.lower(obligation.title) collate "C",
    obligation.code collate "C",
    obligation.created_at,
    obligation.id
  limit p_limit;
end
$$;

create function public.create_service_obligation(
  p_org_id uuid,
  p_operation_id uuid,
  p_client_service_id uuid,
  p_code text,
  p_title text,
  p_description text,
  p_schedule_type text,
  p_anchor_on date
)
returns table(
  service_obligation_id uuid, code text, title text, description text,
  status text, schedule_type text, anchor_on date,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client_service public.client_services;
  v_client_id uuid;
  v_code text;
  v_title text;
  v_description text;
  v_schedule_type text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_obligation_id uuid;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_service_id is null or p_anchor_on is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  v_code := public.canonical_service_obligation_code(p_code);
  v_title := public.canonical_service_obligation_title(p_title);
  v_description := public.canonical_service_obligation_description(
    p_description
  );
  v_schedule_type := public.canonical_service_obligation_schedule_type(
    p_schedule_type
  );
  v_fingerprint := public.service_obligation_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-obligation-command.v1', 'create',
      p_client_service_id, v_code, v_title, v_description,
      v_schedule_type, p_anchor_on
    )
  );
  v_snapshot := public.claim_service_obligation_operation(
    p_org_id, p_operation_id, 'create', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_obligation_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select client_service.client_id into v_client_id
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = p_client_service_id;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_NOT_FOUND';
  end if;
  perform 1 from public.clients as client
  where client.organization_id = p_org_id and client.id = v_client_id
  for update;
  select client_service.* into v_client_service
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = p_client_service_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_NOT_FOUND';
  end if;
  if v_client_service.status = 'ended' then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_PARENT_INVALID_STATE';
  end if;

  begin
    insert into public.service_obligations(
      organization_id, client_service_id, code, title, description,
      schedule_type, anchor_on, created_at, updated_at
    ) values (
      p_org_id, p_client_service_id, v_code, v_title, v_description,
      v_schedule_type, p_anchor_on, v_instant, v_instant
    ) returning id into v_obligation_id;
  exception
    when unique_violation then
      raise exception using
        errcode = '23505', message = 'SERVICE_OBLIGATION_CODE_CONFLICT';
  end;

  v_snapshot := public.finish_service_obligation_operation(
    p_org_id, p_operation_id, 'create', v_fingerprint,
    v_obligation_id, v_actor.actor_membership_id, 'created', null,
    pg_catalog.jsonb_build_object(
      'code', v_code, 'title', v_title, 'description', v_description,
      'status', 'draft', 'schedule_type', v_schedule_type,
      'anchor_on', p_anchor_on
    ),
    v_instant
  );
  return query select *
  from public.service_obligation_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.update_service_obligation(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_operation_id uuid,
  p_title text,
  p_description text,
  p_schedule_type text,
  p_anchor_on date
)
returns table(
  service_obligation_id uuid, code text, title text, description text,
  status text, schedule_type text, anchor_on date,
  created_at timestamptz, updated_at timestamptz, replayed boolean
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
  v_title text;
  v_description text;
  v_schedule_type text;
  v_schedule_changed boolean;
  v_fingerprint text;
  v_snapshot jsonb;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_service_obligation_id is null or p_anchor_on is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  v_title := public.canonical_service_obligation_title(p_title);
  v_description := public.canonical_service_obligation_description(
    p_description
  );
  v_schedule_type := public.canonical_service_obligation_schedule_type(
    p_schedule_type
  );
  v_fingerprint := public.service_obligation_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-obligation-command.v1', 'update',
      p_service_obligation_id, v_title, v_description,
      v_schedule_type, p_anchor_on
    )
  );
  v_snapshot := public.claim_service_obligation_operation(
    p_org_id, p_operation_id, 'update', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_obligation_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select obligation.client_service_id into v_client_service.id
  from public.service_obligations as obligation
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_NOT_FOUND';
  end if;
  select client_service.client_id into v_client_id
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = v_client_service.id;
  perform 1 from public.clients as client
  where client.organization_id = p_org_id and client.id = v_client_id
  for update;
  select client_service.* into v_client_service
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = v_client_service.id
  for update;
  select obligation.* into v_obligation
  from public.service_obligations as obligation
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_NOT_FOUND';
  end if;
  if v_client_service.status = 'ended'
    or v_obligation.status = 'retired'
    or (v_actor.actor_role = 'sales_manager' and v_obligation.status <> 'draft')
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_INVALID_STATE';
  end if;
  v_schedule_changed := v_obligation.schedule_type <> v_schedule_type
    or v_obligation.anchor_on <> p_anchor_on;
  if v_obligation.status = 'active' and v_schedule_changed then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_SCHEDULE_IMMUTABLE';
  end if;
  if v_obligation.title = v_title
    and v_obligation.description is not distinct from v_description
    and not v_schedule_changed
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_NO_CHANGE';
  end if;

  update public.service_obligations as obligation
  set title = v_title,
      description = v_description,
      schedule_type = v_schedule_type,
      anchor_on = p_anchor_on
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id;

  v_snapshot := public.finish_service_obligation_operation(
    p_org_id, p_operation_id, 'update', v_fingerprint,
    p_service_obligation_id, v_actor.actor_membership_id,
    case when v_schedule_changed then 'schedule_updated'
      else 'details_updated' end,
    pg_catalog.jsonb_build_object(
      'title', v_obligation.title,
      'description', v_obligation.description,
      'schedule_type', v_obligation.schedule_type,
      'anchor_on', v_obligation.anchor_on
    ),
    pg_catalog.jsonb_build_object(
      'title', v_title, 'description', v_description,
      'schedule_type', v_schedule_type, 'anchor_on', p_anchor_on
    ),
    v_instant
  );
  return query select *
  from public.service_obligation_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.set_service_obligation_lifecycle(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_operation_id uuid,
  p_command_type text,
  p_target_status text
)
returns table(
  service_obligation_id uuid, code text, title text, description text,
  status text, schedule_type text, anchor_on date,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_obligation public.service_obligations;
  v_client_service public.client_services;
  v_client public.clients;
  v_definition public.service_definitions;
  v_client_service_id uuid;
  v_client_id uuid;
  v_definition_id uuid;
  v_fingerprint text;
  v_snapshot jsonb;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_service_obligation_id is null or (p_command_type, p_target_status)
    not in (('activate', 'active'), ('retire', 'retired'))
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_INVALID_INPUT';
  end if;
  v_fingerprint := public.service_obligation_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-obligation-command.v1', p_command_type,
      p_service_obligation_id
    )
  );
  v_snapshot := public.claim_service_obligation_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_obligation_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select obligation.client_service_id into v_client_service_id
  from public.service_obligations as obligation
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_NOT_FOUND';
  end if;
  select client_service.client_id, client_service.service_definition_id
  into v_client_id, v_definition_id
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = v_client_service_id;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_NOT_FOUND';
  end if;
  select client.* into v_client
  from public.clients as client
  where client.organization_id = p_org_id and client.id = v_client_id
  for update;
  select client_service.* into v_client_service
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = v_client_service_id
  for update;
  select obligation.* into v_obligation
  from public.service_obligations as obligation
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_OBLIGATION_NOT_FOUND';
  end if;

  if p_command_type = 'activate' then
    if v_obligation.status <> 'draft'
      or v_client.status <> 'active'
      or v_client_service.status <> 'active'
    then
      raise exception using
        errcode = '55000', message = 'SERVICE_OBLIGATION_INVALID_STATE';
    end if;
    select definition.* into v_definition
    from public.service_definitions as definition
    where definition.organization_id = p_org_id
      and definition.id = v_definition_id
    for share;
    if not found then
      raise exception using
        errcode = '55000', message = 'SERVICE_OBLIGATION_INVALID_STATE';
    end if;
    perform public.client_service_effective_date(p_org_id, v_instant);
  elsif v_obligation.status not in ('draft', 'active') then
    raise exception using
      errcode = '55000', message = 'SERVICE_OBLIGATION_INVALID_STATE';
  end if;

  update public.service_obligations as obligation
  set status = p_target_status
  where obligation.organization_id = p_org_id
    and obligation.id = p_service_obligation_id;

  v_snapshot := public.finish_service_obligation_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint,
    p_service_obligation_id, v_actor.actor_membership_id,
    case when p_command_type = 'activate' then 'activated' else 'retired' end,
    pg_catalog.jsonb_build_object('status', v_obligation.status),
    pg_catalog.jsonb_build_object('status', p_target_status),
    v_instant
  );
  return query select *
  from public.service_obligation_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.activate_service_obligation(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_operation_id uuid
)
returns table(
  service_obligation_id uuid, code text, title text, description text,
  status text, schedule_type text, anchor_on date,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.set_service_obligation_lifecycle(
    p_org_id, p_service_obligation_id, p_operation_id, 'activate', 'active'
  )
$$;

create function public.retire_service_obligation(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_operation_id uuid
)
returns table(
  service_obligation_id uuid, code text, title text, description text,
  status text, schedule_type text, anchor_on date,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.set_service_obligation_lifecycle(
    p_org_id, p_service_obligation_id, p_operation_id, 'retire', 'retired'
  )
$$;

alter function public.resolve_service_obligation_actor_context(uuid)
  owner to postgres;
alter function public.canonical_service_obligation_code(text)
  owner to postgres;
alter function public.canonical_service_obligation_title(text)
  owner to postgres;
alter function public.canonical_service_obligation_description(text)
  owner to postgres;
alter function public.canonical_service_obligation_schedule_type(text)
  owner to postgres;
alter function public.service_obligation_month_date(date, integer)
  owner to postgres;
alter function public.is_service_obligation_scheduled_on(text, date, date)
  owner to postgres;
alter function public.next_service_obligation_due_on(text, date, date)
  owner to postgres;
alter function public.service_obligation_request_fingerprint(jsonb)
  owner to postgres;
alter function public.service_obligation_result_snapshot(uuid, uuid)
  owner to postgres;
alter function public.service_obligation_result_from_snapshot(jsonb, boolean)
  owner to postgres;
alter function public.claim_service_obligation_operation(uuid, uuid, text, text)
  owner to postgres;
alter function public.finish_service_obligation_operation(
  uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb, timestamptz
) owner to postgres;
alter function public.set_service_obligation_lifecycle(
  uuid, uuid, uuid, text, text
) owner to postgres;
alter function public.get_service_obligations(uuid, uuid, text, integer)
  owner to postgres;
alter function public.create_service_obligation(
  uuid, uuid, uuid, text, text, text, text, date
) owner to postgres;
alter function public.update_service_obligation(
  uuid, uuid, uuid, text, text, text, date
) owner to postgres;
alter function public.activate_service_obligation(uuid, uuid, uuid)
  owner to postgres;
alter function public.retire_service_obligation(uuid, uuid, uuid)
  owner to postgres;

revoke all on function
  public.resolve_service_obligation_actor_context(uuid),
  public.canonical_service_obligation_code(text),
  public.canonical_service_obligation_title(text),
  public.canonical_service_obligation_description(text),
  public.canonical_service_obligation_schedule_type(text),
  public.service_obligation_month_date(date, integer),
  public.is_service_obligation_scheduled_on(text, date, date),
  public.next_service_obligation_due_on(text, date, date),
  public.service_obligation_request_fingerprint(jsonb),
  public.service_obligation_result_snapshot(uuid, uuid),
  public.service_obligation_result_from_snapshot(jsonb, boolean),
  public.claim_service_obligation_operation(uuid, uuid, text, text),
  public.finish_service_obligation_operation(
    uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb, timestamptz
  ),
  public.set_service_obligation_lifecycle(uuid, uuid, uuid, text, text)
from public, anon, authenticated, service_role;

revoke all on function
  public.get_service_obligations(uuid, uuid, text, integer),
  public.create_service_obligation(
    uuid, uuid, uuid, text, text, text, text, date
  ),
  public.update_service_obligation(
    uuid, uuid, uuid, text, text, text, date
  ),
  public.activate_service_obligation(uuid, uuid, uuid),
  public.retire_service_obligation(uuid, uuid, uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_service_obligations(uuid, uuid, text, integer),
  public.create_service_obligation(
    uuid, uuid, uuid, text, text, text, text, date
  ),
  public.update_service_obligation(
    uuid, uuid, uuid, text, text, text, date
  ),
  public.activate_service_obligation(uuid, uuid, uuid),
  public.retire_service_obligation(uuid, uuid, uuid)
to authenticated;

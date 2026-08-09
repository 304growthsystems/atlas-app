-- Phase G2 establishes only the tenant-owned relationship that a Client
-- receives an active Service Definition. It intentionally carries no
-- commercial terms, cadence, obligations, delivery evidence, or Task links.

create table public.client_services (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  client_id uuid not null,
  service_definition_id uuid not null,
  status text not null default 'draft',
  primary_owner_membership_id uuid,
  started_on date,
  ended_on date,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_services_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint client_services_client_fk
    foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint client_services_service_definition_fk
    foreign key (organization_id, service_definition_id)
    references public.service_definitions(organization_id, id),
  constraint client_services_primary_owner_membership_fk
    foreign key (organization_id, primary_owner_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_services_organization_id_key
    unique (organization_id, id),
  constraint client_services_status_check check (
    status in ('draft', 'active', 'paused', 'ended')
  ),
  constraint client_services_date_state_check check (
    (status = 'draft' and started_on is null and ended_on is null)
    or (
      status in ('active', 'paused')
      and started_on is not null
      and ended_on is null
      and primary_owner_membership_id is not null
    )
    or (
      status = 'ended'
      and ended_on is not null
      and (started_on is null or ended_on >= started_on)
    )
  )
);

create unique index client_services_one_current_engagement_idx
  on public.client_services(
    organization_id, client_id, service_definition_id
  )
  where status <> 'ended';
create index client_services_client_status_read_idx
  on public.client_services(
    organization_id, client_id, status, service_definition_id, created_at, id
  );
create index client_services_definition_status_idx
  on public.client_services(
    organization_id, service_definition_id, status, client_id, id
  );
create index client_services_owner_status_idx
  on public.client_services(
    organization_id, primary_owner_membership_id, status, client_id, id
  ) where primary_owner_membership_id is not null;

alter table public.client_services owner to postgres;
alter table public.client_services enable row level security;
revoke all on table public.client_services
  from public, anon, authenticated, service_role;

comment on table public.client_services is
  'Client enrollment in an Organization Service Definition. This is a lifecycle relationship only, without pricing, cadence, obligations, delivery evidence, or Tasks.';
comment on column public.client_services.primary_owner_membership_id is
  'Tenant-safe service-delivery accountability. This is distinct from Client account ownership and future operational work assignment.';
comment on column public.client_services.started_on is
  'Organization-local business-effective date set once by first activation.';
comment on column public.client_services.ended_on is
  'Organization-local business-effective date set by terminal end.';

create function public.guard_client_service_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_DELETE_FORBIDDEN';
  end if;

  if new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.client_id is distinct from old.client_id
    or new.service_definition_id is distinct from old.service_definition_id
    or new.created_at is distinct from old.created_at
  then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_IMMUTABLE_FIELD';
  end if;

  if old.status = 'ended' then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
  end if;

  if new.status is distinct from old.status then
    if (old.status, new.status) not in (
      ('draft', 'active'), ('draft', 'ended'),
      ('active', 'paused'), ('active', 'ended'),
      ('paused', 'active'), ('paused', 'ended')
    ) then
      raise exception using
        errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
    end if;

    if old.status = 'draft' and new.status = 'active' then
      if old.started_on is not null or old.ended_on is not null
        or new.started_on is null or new.ended_on is not null
        or new.primary_owner_membership_id is null
        or new.primary_owner_membership_id
          is distinct from old.primary_owner_membership_id
      then
        raise exception using
          errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
      end if;
    elsif old.status = 'draft' and new.status = 'ended' then
      if new.started_on is not null or new.ended_on is null
        or new.primary_owner_membership_id
          is distinct from old.primary_owner_membership_id
      then
        raise exception using
          errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
      end if;
    elsif new.status = 'ended' then
      if new.started_on is distinct from old.started_on
        or new.ended_on is null
        or new.primary_owner_membership_id
          is distinct from old.primary_owner_membership_id
      then
        raise exception using
          errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
      end if;
    else
      if new.started_on is distinct from old.started_on
        or new.ended_on is distinct from old.ended_on
        or new.primary_owner_membership_id
          is distinct from old.primary_owner_membership_id
      then
        raise exception using
          errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
      end if;
    end if;
  elsif new.started_on is distinct from old.started_on
    or new.ended_on is distinct from old.ended_on
    or new.status is distinct from old.status
  then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
  end if;

  return new;
end
$$;

alter function public.guard_client_service_mutation() owner to postgres;
revoke all on function public.guard_client_service_mutation()
  from public, anon, authenticated, service_role;

create trigger client_services_set_updated_at
before update on public.client_services
for each row execute function public.set_updated_at();
create trigger client_services_validate_mutation
before update or delete on public.client_services
for each row execute function public.guard_client_service_mutation();

create table public.client_service_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  client_service_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null,
  previous_values jsonb,
  new_values jsonb,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_service_events_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint client_service_events_client_service_fk
    foreign key (organization_id, client_service_id)
    references public.client_services(organization_id, id),
  constraint client_service_events_actor_membership_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_service_events_lineage_key
    unique (organization_id, client_service_id, id),
  constraint client_service_events_event_type_check check (
    event_type in (
      'created', 'owner_changed', 'activated', 'paused', 'resumed', 'ended'
    )
  ),
  constraint client_service_events_previous_values_check check (
    previous_values is null
    or pg_catalog.jsonb_typeof(previous_values) = 'object'
  ),
  constraint client_service_events_new_values_check check (
    new_values is null
    or pg_catalog.jsonb_typeof(new_values) = 'object'
  )
);

create index client_service_events_chronology_idx
  on public.client_service_events(
    organization_id, client_service_id, created_at, id
  );

create table public.client_service_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  client_service_id uuid not null,
  command_type text not null,
  request_fingerprint_sha256_checksum text not null,
  client_service_event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_service_operations_pkey
    primary key (organization_id, operation_id),
  constraint client_service_operations_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint client_service_operations_client_service_fk
    foreign key (organization_id, client_service_id)
    references public.client_services(organization_id, id),
  constraint client_service_operations_event_lineage_fk
    foreign key (
      organization_id, client_service_id, client_service_event_id
    ) references public.client_service_events(
      organization_id, client_service_id, id
    ),
  constraint client_service_operations_command_type_check check (
    command_type in ('create', 'set_owner', 'activate', 'pause', 'resume', 'end')
  ),
  constraint client_service_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint client_service_operations_result_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  ),
  constraint client_service_operations_event_key
    unique (client_service_event_id)
);

create index client_service_operations_chronology_idx
  on public.client_service_operations(
    organization_id, client_service_id, created_at, operation_id
  );

alter table public.client_service_events owner to postgres;
alter table public.client_service_operations owner to postgres;
alter table public.client_service_events enable row level security;
alter table public.client_service_operations enable row level security;
revoke all on table
  public.client_service_events,
  public.client_service_operations
from public, anon, authenticated, service_role;

comment on table public.client_service_events is
  'Immutable meaningful Client Service lifecycle and delivery-owner evidence.';
comment on table public.client_service_operations is
  'Immutable Organization-scoped Client Service command replay evidence.';

create function public.reject_client_service_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000', message = 'CLIENT_SERVICE_EVIDENCE_IMMUTABLE';
end
$$;

alter function public.reject_client_service_evidence_mutation()
  owner to postgres;
revoke all on function public.reject_client_service_evidence_mutation()
  from public, anon, authenticated, service_role;

create trigger client_service_events_reject_mutation
before update or delete on public.client_service_events
for each row execute function public.reject_client_service_evidence_mutation();
create trigger client_service_operations_reject_mutation
before update or delete on public.client_service_operations
for each row execute function public.reject_client_service_evidence_mutation();

create function public.resolve_client_service_actor_context(p_org_id uuid)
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
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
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
  for share of membership, organization, profile;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.client_service_owner_permitted(
  p_org_id uuid,
  p_membership_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_membership_id is not null and exists (
    select 1
    from public.organization_memberships as membership
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
    where membership.organization_id = p_org_id
      and membership.id = p_membership_id
      and membership.status = 'active'
      and membership.role in ('owner', 'administrator')
  )
$$;

create function public.client_service_effective_date(
  p_org_id uuid,
  p_instant timestamptz
)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_timezone text;
begin
  if p_org_id is null or p_instant is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
  end if;

  select organization.timezone into v_timezone
  from public.organizations as organization
  where organization.id = p_org_id;

  if not found or v_timezone is null or not exists (
    select 1 from pg_catalog.pg_timezone_names as timezone_name
    where timezone_name.name = v_timezone
  ) then
    raise exception using
      errcode = '22023', message = 'ORGANIZATION_TIMEZONE_INVALID';
  end if;

  return pg_catalog.timezone(v_timezone, p_instant)::date;
exception
  when invalid_parameter_value then
    raise exception using
      errcode = '22023', message = 'ORGANIZATION_TIMEZONE_INVALID';
end
$$;

create function public.client_service_request_fingerprint(p_request jsonb)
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

create function public.client_service_result_snapshot(
  p_org_id uuid,
  p_client_service_id uuid
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'client_service_id', client_service.id,
    'service_definition_id', client_service.service_definition_id,
    'status', client_service.status,
    'started_on', client_service.started_on,
    'ended_on', client_service.ended_on,
    'has_primary_owner',
      client_service.primary_owner_membership_id is not null,
    'created_at', client_service.created_at,
    'updated_at', client_service.updated_at
  )
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = p_client_service_id
$$;

create function public.client_service_result_from_snapshot(
  p_snapshot jsonb,
  p_replayed boolean
)
returns table(
  client_service_id uuid,
  service_definition_id uuid,
  status text,
  started_on date,
  ended_on date,
  has_primary_owner boolean,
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
    (p_snapshot ->> 'client_service_id')::uuid,
    (p_snapshot ->> 'service_definition_id')::uuid,
    p_snapshot ->> 'status',
    (p_snapshot ->> 'started_on')::date,
    (p_snapshot ->> 'ended_on')::date,
    (p_snapshot ->> 'has_primary_owner')::boolean,
    (p_snapshot ->> 'created_at')::timestamptz,
    (p_snapshot ->> 'updated_at')::timestamptz,
    p_replayed
$$;

create function public.claim_client_service_operation(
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
  v_operation public.client_service_operations;
begin
  if p_operation_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'atlas_client_service_operation:' || p_org_id::text || ':'
        || p_operation_id::text,
      0
    )
  );

  select operation.* into v_operation
  from public.client_service_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;

  if found then
    if v_operation.command_type is distinct from p_command_type
      or v_operation.request_fingerprint_sha256_checksum
        is distinct from p_request_fingerprint
    then
      raise exception using
        errcode = '55000', message = 'CLIENT_SERVICE_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.finish_client_service_operation(
  p_org_id uuid,
  p_operation_id uuid,
  p_command_type text,
  p_request_fingerprint text,
  p_client_service_id uuid,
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
  insert into public.client_service_events(
    organization_id, client_service_id, actor_membership_id,
    event_type, previous_values, new_values, created_at
  ) values (
    p_org_id, p_client_service_id, p_actor_membership_id,
    p_event_type, p_previous_values, p_new_values, p_evidence_at
  ) returning id into v_event_id;

  v_snapshot := public.client_service_result_snapshot(
    p_org_id, p_client_service_id
  );
  if v_snapshot is null then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_NOT_FOUND';
  end if;

  insert into public.client_service_operations(
    organization_id, operation_id, client_service_id, command_type,
    request_fingerprint_sha256_checksum, client_service_event_id,
    result_snapshot, created_at
  ) values (
    p_org_id, p_operation_id, p_client_service_id, p_command_type,
    p_request_fingerprint, v_event_id, v_snapshot, p_evidence_at
  );
  return v_snapshot;
end
$$;

create function public.get_client_services(
  p_org_id uuid,
  p_client_id uuid,
  p_scope text default 'current',
  p_limit integer default 100
)
returns table(
  client_service_id uuid,
  service_definition_id uuid,
  service_code text,
  service_name text,
  status text,
  started_on date,
  ended_on date,
  primary_owner_display_name text,
  has_primary_owner boolean,
  primary_owner_inactive boolean,
  created_at timestamptz,
  updated_at timestamptz,
  can_assign_owner boolean,
  can_activate boolean,
  can_pause boolean,
  can_resume boolean,
  can_end boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor
  from public.resolve_client_service_actor_context(p_org_id);
  if p_client_id is null
    or p_scope is null
    or p_scope not in ('current', 'ended', 'all')
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    client_service.id,
    definition.id,
    definition.code,
    definition.name,
    client_service.status,
    client_service.started_on,
    client_service.ended_on,
    owner_profile.display_name,
    client_service.primary_owner_membership_id is not null,
    client_service.primary_owner_membership_id is not null and (
      owner_membership.id is null
      or owner_membership.status <> 'active'
      or owner_membership.role not in ('owner', 'administrator')
      or owner_profile.id is null
      or owner_profile.status <> 'active'
    ),
    client_service.created_at,
    client_service.updated_at,
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status <> 'ended'
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status = 'draft'
      and client.status = 'active'
      and definition.status = 'active'
      and public.client_service_owner_permitted(
        p_org_id, client_service.primary_owner_membership_id
      )
      and exists (
        select 1 from pg_catalog.pg_timezone_names as timezone_name
        join public.organizations as organization
          on organization.id = p_org_id
          and organization.timezone = timezone_name.name
      ),
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status = 'active',
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status = 'paused'
      and client.status = 'active'
      and definition.status = 'active'
      and public.client_service_owner_permitted(
        p_org_id, client_service.primary_owner_membership_id
      ),
    v_actor.actor_role in ('owner', 'administrator')
      and client_service.status <> 'ended'
  from public.client_services as client_service
  join public.clients as client
    on client.organization_id = client_service.organization_id
    and client.id = client_service.client_id
  join public.service_definitions as definition
    on definition.organization_id = client_service.organization_id
    and definition.id = client_service.service_definition_id
  left join public.organization_memberships as owner_membership
    on owner_membership.organization_id = client_service.organization_id
    and owner_membership.id = client_service.primary_owner_membership_id
  left join public.profiles as owner_profile
    on owner_profile.id = owner_membership.user_id
  where client_service.organization_id = p_org_id
    and client_service.client_id = p_client_id
    and (
      p_scope = 'all'
      or (p_scope = 'current' and client_service.status <> 'ended')
      or (p_scope = 'ended' and client_service.status = 'ended')
    )
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'finance'
        and client_service.status in ('active', 'paused', 'ended')
      )
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id
          = v_actor.actor_membership_id
        and client_service.status in ('active', 'paused', 'ended')
      )
    )
  order by
    case client_service.status
      when 'active' then 1 when 'paused' then 2
      when 'draft' then 3 else 4
    end,
    case when client_service.status = 'ended'
      then client_service.ended_on end desc nulls last,
    pg_catalog.lower(definition.name) collate "C",
    client_service.created_at,
    client_service.id
  limit p_limit;
end
$$;

create function public.get_client_service_owner_options(p_org_id uuid)
returns table(
  membership_id uuid,
  display_name text,
  role text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor
  from public.resolve_client_service_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select membership.id, profile.display_name, membership.role::text
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
  where membership.organization_id = p_org_id
    and membership.status = 'active'
    and membership.role in ('owner', 'administrator')
    and nullif(pg_catalog.btrim(profile.display_name), '') is not null
  order by
    pg_catalog.lower(profile.display_name) collate "C",
    membership.role::text collate "C",
    membership.id;
end
$$;

create function public.create_client_service(
  p_org_id uuid,
  p_operation_id uuid,
  p_client_id uuid,
  p_service_definition_id uuid
)
returns table(
  client_service_id uuid, service_definition_id uuid, status text,
  started_on date, ended_on date, has_primary_owner boolean,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_definition public.service_definitions;
  v_fingerprint text;
  v_snapshot jsonb;
  v_client_service_id uuid;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_client_service_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_service_definition_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
  end if;

  v_fingerprint := public.client_service_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-service-command.v1', 'create',
      p_client_id, p_service_definition_id
    )
  );
  v_snapshot := public.claim_client_service_operation(
    p_org_id, p_operation_id, 'create', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_service_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select client.* into v_client
  from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_CLIENT_INACTIVE';
  end if;

  select definition.* into v_definition
  from public.service_definitions as definition
  where definition.organization_id = p_org_id
    and definition.id = p_service_definition_id
  for share;
  if not found or v_definition.status <> 'active' then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_DEFINITION_INACTIVE';
  end if;

  if exists (
    select 1 from public.client_services as client_service
    where client_service.organization_id = p_org_id
      and client_service.client_id = p_client_id
      and client_service.service_definition_id = p_service_definition_id
      and client_service.status <> 'ended'
  ) then
    raise exception using
      errcode = '23505', message = 'CLIENT_SERVICE_ALREADY_CURRENT';
  end if;

  begin
    insert into public.client_services(
      organization_id, client_id, service_definition_id, status,
      primary_owner_membership_id, started_on, ended_on,
      created_at, updated_at
    ) values (
      p_org_id, p_client_id, p_service_definition_id, 'draft',
      null, null, null, v_instant, v_instant
    ) returning id into v_client_service_id;
  exception
    when unique_violation then
      raise exception using
        errcode = '23505', message = 'CLIENT_SERVICE_ALREADY_CURRENT';
  end;

  v_snapshot := public.finish_client_service_operation(
    p_org_id, p_operation_id, 'create', v_fingerprint,
    v_client_service_id, v_actor.actor_membership_id, 'created', null,
    pg_catalog.jsonb_build_object(
      'status', 'draft',
      'client_id', p_client_id,
      'service_definition_id', p_service_definition_id,
      'primary_owner_membership_id', null,
      'started_on', null,
      'ended_on', null
    ),
    v_instant
  );
  return query select *
  from public.client_service_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.set_client_service_owner(
  p_org_id uuid,
  p_client_service_id uuid,
  p_operation_id uuid,
  p_primary_owner_membership_id uuid
)
returns table(
  client_service_id uuid, service_definition_id uuid, status text,
  started_on date, ended_on date, has_primary_owner boolean,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client_service public.client_services;
  v_client public.clients;
  v_fingerprint text;
  v_snapshot jsonb;
  v_client_id uuid;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_client_service_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_service_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
  end if;

  v_fingerprint := public.client_service_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-service-command.v1', 'set_owner',
      p_client_service_id, p_primary_owner_membership_id
    )
  );
  v_snapshot := public.claim_client_service_operation(
    p_org_id, p_operation_id, 'set_owner', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_service_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select client_service.client_id into v_client_id
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = p_client_service_id;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_NOT_FOUND';
  end if;

  select client.* into v_client
  from public.clients as client
  where client.organization_id = p_org_id and client.id = v_client_id
  for update;
  select client_service.* into v_client_service
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = p_client_service_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_NOT_FOUND';
  end if;
  if v_client_service.status = 'ended' then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
  end if;
  if v_client.status <> 'active' then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_CLIENT_INACTIVE';
  end if;
  if p_primary_owner_membership_id is null
    and v_client_service.status <> 'draft'
  then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_OWNER_REQUIRED';
  end if;
  if p_primary_owner_membership_id is not null
    and not public.client_service_owner_permitted(
      p_org_id, p_primary_owner_membership_id
    )
  then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_OWNER_INVALID';
  end if;
  if v_client_service.primary_owner_membership_id
    is not distinct from p_primary_owner_membership_id
  then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_NO_CHANGE';
  end if;

  update public.client_services as client_service
  set primary_owner_membership_id = p_primary_owner_membership_id
  where client_service.organization_id = p_org_id
    and client_service.id = p_client_service_id;

  v_snapshot := public.finish_client_service_operation(
    p_org_id, p_operation_id, 'set_owner', v_fingerprint,
    p_client_service_id, v_actor.actor_membership_id, 'owner_changed',
    pg_catalog.jsonb_build_object(
      'primary_owner_membership_id',
      v_client_service.primary_owner_membership_id
    ),
    pg_catalog.jsonb_build_object(
      'primary_owner_membership_id', p_primary_owner_membership_id
    ),
    v_instant
  );
  return query select *
  from public.client_service_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.set_client_service_lifecycle(
  p_org_id uuid,
  p_client_service_id uuid,
  p_operation_id uuid,
  p_command_type text,
  p_target_status text
)
returns table(
  client_service_id uuid, service_definition_id uuid, status text,
  started_on date, ended_on date, has_primary_owner boolean,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client_service public.client_services;
  v_client public.clients;
  v_definition public.service_definitions;
  v_client_id uuid;
  v_definition_id uuid;
  v_fingerprint text;
  v_snapshot jsonb;
  v_event_type text;
  v_effective_date date;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_client_service_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_service_id is null or (
    p_command_type, p_target_status
  ) not in (
    ('activate', 'active'), ('pause', 'paused'),
    ('resume', 'active'), ('end', 'ended')
  ) then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_INVALID_INPUT';
  end if;

  v_event_type := case p_command_type
    when 'activate' then 'activated'
    when 'pause' then 'paused'
    when 'resume' then 'resumed'
    else 'ended'
  end;
  v_fingerprint := public.client_service_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-service-command.v1', p_command_type,
      p_client_service_id
    )
  );
  v_snapshot := public.claim_client_service_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_service_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select client_service.client_id, client_service.service_definition_id
  into v_client_id, v_definition_id
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = p_client_service_id;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_NOT_FOUND';
  end if;

  select client.* into v_client
  from public.clients as client
  where client.organization_id = p_org_id and client.id = v_client_id
  for update;
  select client_service.* into v_client_service
  from public.client_services as client_service
  where client_service.organization_id = p_org_id
    and client_service.id = p_client_service_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_SERVICE_NOT_FOUND';
  end if;

  if (p_command_type = 'activate' and v_client_service.status <> 'draft')
    or (p_command_type = 'pause' and v_client_service.status <> 'active')
    or (p_command_type = 'resume' and v_client_service.status <> 'paused')
    or (p_command_type = 'end' and v_client_service.status = 'ended')
  then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
  end if;

  if p_command_type in ('activate', 'resume') then
    if v_client.status <> 'active' then
      raise exception using
        errcode = '55000', message = 'CLIENT_SERVICE_CLIENT_INACTIVE';
    end if;
    select definition.* into v_definition
    from public.service_definitions as definition
    where definition.organization_id = p_org_id
      and definition.id = v_definition_id
    for share;
    if not found or v_definition.status <> 'active' then
      raise exception using
        errcode = '55000', message = 'CLIENT_SERVICE_DEFINITION_INACTIVE';
    end if;
    if v_client_service.primary_owner_membership_id is null then
      raise exception using
        errcode = '55000', message = 'CLIENT_SERVICE_OWNER_REQUIRED';
    end if;
    if not public.client_service_owner_permitted(
      p_org_id, v_client_service.primary_owner_membership_id
    ) then
      raise exception using
        errcode = '55000', message = 'CLIENT_SERVICE_OWNER_INVALID';
    end if;
  end if;

  if p_command_type in ('activate', 'end') then
    v_effective_date := public.client_service_effective_date(
      p_org_id, v_instant
    );
  end if;

  if p_command_type = 'activate' then
    update public.client_services as client_service
    set status = 'active', started_on = v_effective_date
    where client_service.organization_id = p_org_id
      and client_service.id = p_client_service_id;
  elsif p_command_type = 'pause' then
    update public.client_services as client_service
    set status = 'paused'
    where client_service.organization_id = p_org_id
      and client_service.id = p_client_service_id;
  elsif p_command_type = 'resume' then
    update public.client_services as client_service
    set status = 'active'
    where client_service.organization_id = p_org_id
      and client_service.id = p_client_service_id;
  else
    if v_client_service.started_on is not null
      and v_effective_date < v_client_service.started_on
    then
      raise exception using
        errcode = '55000', message = 'CLIENT_SERVICE_INVALID_STATE';
    end if;
    update public.client_services as client_service
    set status = 'ended', ended_on = v_effective_date
    where client_service.organization_id = p_org_id
      and client_service.id = p_client_service_id;
  end if;

  v_snapshot := public.finish_client_service_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint,
    p_client_service_id, v_actor.actor_membership_id, v_event_type,
    pg_catalog.jsonb_build_object(
      'status', v_client_service.status,
      'started_on', v_client_service.started_on,
      'ended_on', v_client_service.ended_on
    ),
    pg_catalog.jsonb_build_object(
      'status', p_target_status,
      'started_on', case when p_command_type = 'activate'
        then v_effective_date else v_client_service.started_on end,
      'ended_on', case when p_command_type = 'end'
        then v_effective_date else v_client_service.ended_on end
    ),
    v_instant
  );
  return query select *
  from public.client_service_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.activate_client_service(
  p_org_id uuid, p_client_service_id uuid, p_operation_id uuid
)
returns table(
  client_service_id uuid, service_definition_id uuid, status text,
  started_on date, ended_on date, has_primary_owner boolean,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language sql security definer set search_path = ''
as $$
  select * from public.set_client_service_lifecycle(
    p_org_id, p_client_service_id, p_operation_id, 'activate', 'active'
  )
$$;

create function public.pause_client_service(
  p_org_id uuid, p_client_service_id uuid, p_operation_id uuid
)
returns table(
  client_service_id uuid, service_definition_id uuid, status text,
  started_on date, ended_on date, has_primary_owner boolean,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language sql security definer set search_path = ''
as $$
  select * from public.set_client_service_lifecycle(
    p_org_id, p_client_service_id, p_operation_id, 'pause', 'paused'
  )
$$;

create function public.resume_client_service(
  p_org_id uuid, p_client_service_id uuid, p_operation_id uuid
)
returns table(
  client_service_id uuid, service_definition_id uuid, status text,
  started_on date, ended_on date, has_primary_owner boolean,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language sql security definer set search_path = ''
as $$
  select * from public.set_client_service_lifecycle(
    p_org_id, p_client_service_id, p_operation_id, 'resume', 'active'
  )
$$;

create function public.end_client_service(
  p_org_id uuid, p_client_service_id uuid, p_operation_id uuid
)
returns table(
  client_service_id uuid, service_definition_id uuid, status text,
  started_on date, ended_on date, has_primary_owner boolean,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language sql security definer set search_path = ''
as $$
  select * from public.set_client_service_lifecycle(
    p_org_id, p_client_service_id, p_operation_id, 'end', 'ended'
  )
$$;

-- Replace the accepted G1B insertion point. The Client row lock is also the
-- common serialization lock acquired by every Client Service command.
create or replace function public.set_client_lifecycle_status(
  p_org_id uuid,
  p_client_id uuid,
  p_operation_id uuid,
  p_operation_type text,
  p_target_status public.record_status
)
returns table(
  client_id uuid, name text, status text,
  primary_account_owner_membership_id uuid,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_fingerprint text;
  v_snapshot jsonb;
  v_event_type text;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or (
    p_operation_type, p_target_status
  ) not in (
    ('archive_client', 'archived'::public.record_status),
    ('restore_client', 'active'::public.record_status)
  ) then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  v_event_type := case when p_target_status = 'archived'
    then 'archived' else 'restored' end;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-command.v1', p_operation_type, p_client_id
    )
  );
  v_snapshot := public.claim_client_operation(
    p_org_id, p_operation_id, p_operation_type, v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client
  from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found then
    raise exception using errcode = '22023', message = 'CLIENT_NOT_FOUND';
  end if;
  if v_client.status = p_target_status then
    raise exception using errcode = '55000', message = 'CLIENT_NO_CHANGE';
  end if;
  if p_target_status = 'archived' and exists (
    select 1 from public.client_services as client_service
    where client_service.organization_id = p_org_id
      and client_service.client_id = p_client_id
      and client_service.status <> 'ended'
  ) then
    raise exception using
      errcode = '55000', message = 'CLIENT_ACTIVE_SERVICE_BLOCK';
  end if;
  update public.clients as client set status = p_target_status
  where client.organization_id = p_org_id and client.id = p_client_id;
  v_snapshot := public.finish_client_operation(
    p_org_id, p_operation_id, p_operation_type, v_fingerprint,
    p_client_id, v_actor.actor_membership_id, v_event_type,
    pg_catalog.jsonb_build_object('status', v_client.status),
    pg_catalog.jsonb_build_object('status', p_target_status)
  );
  return query select *
  from public.client_result_from_snapshot(v_snapshot, false);
end
$$;

alter function public.resolve_client_service_actor_context(uuid)
  owner to postgres;
alter function public.client_service_owner_permitted(uuid, uuid)
  owner to postgres;
alter function public.client_service_effective_date(uuid, timestamptz)
  owner to postgres;
alter function public.client_service_request_fingerprint(jsonb)
  owner to postgres;
alter function public.client_service_result_snapshot(uuid, uuid)
  owner to postgres;
alter function public.client_service_result_from_snapshot(jsonb, boolean)
  owner to postgres;
alter function public.claim_client_service_operation(uuid, uuid, text, text)
  owner to postgres;
alter function public.finish_client_service_operation(
  uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb, timestamptz
) owner to postgres;
alter function public.set_client_service_lifecycle(
  uuid, uuid, uuid, text, text
) owner to postgres;
alter function public.get_client_services(uuid, uuid, text, integer)
  owner to postgres;
alter function public.get_client_service_owner_options(uuid)
  owner to postgres;
alter function public.create_client_service(uuid, uuid, uuid, uuid)
  owner to postgres;
alter function public.set_client_service_owner(uuid, uuid, uuid, uuid)
  owner to postgres;
alter function public.activate_client_service(uuid, uuid, uuid)
  owner to postgres;
alter function public.pause_client_service(uuid, uuid, uuid)
  owner to postgres;
alter function public.resume_client_service(uuid, uuid, uuid)
  owner to postgres;
alter function public.end_client_service(uuid, uuid, uuid)
  owner to postgres;
alter function public.set_client_lifecycle_status(
  uuid, uuid, uuid, text, public.record_status
) owner to postgres;

revoke all on function
  public.resolve_client_service_actor_context(uuid),
  public.client_service_owner_permitted(uuid, uuid),
  public.client_service_effective_date(uuid, timestamptz),
  public.client_service_request_fingerprint(jsonb),
  public.client_service_result_snapshot(uuid, uuid),
  public.client_service_result_from_snapshot(jsonb, boolean),
  public.claim_client_service_operation(uuid, uuid, text, text),
  public.finish_client_service_operation(
    uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb, timestamptz
  ),
  public.set_client_service_lifecycle(uuid, uuid, uuid, text, text)
from public, anon, authenticated, service_role;

revoke all on function
  public.get_client_services(uuid, uuid, text, integer),
  public.get_client_service_owner_options(uuid),
  public.create_client_service(uuid, uuid, uuid, uuid),
  public.set_client_service_owner(uuid, uuid, uuid, uuid),
  public.activate_client_service(uuid, uuid, uuid),
  public.pause_client_service(uuid, uuid, uuid),
  public.resume_client_service(uuid, uuid, uuid),
  public.end_client_service(uuid, uuid, uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_client_services(uuid, uuid, text, integer),
  public.get_client_service_owner_options(uuid),
  public.create_client_service(uuid, uuid, uuid, uuid),
  public.set_client_service_owner(uuid, uuid, uuid, uuid),
  public.activate_client_service(uuid, uuid, uuid),
  public.pause_client_service(uuid, uuid, uuid),
  public.resume_client_service(uuid, uuid, uuid),
  public.end_client_service(uuid, uuid, uuid)
to authenticated;

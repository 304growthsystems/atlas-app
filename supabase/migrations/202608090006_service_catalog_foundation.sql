-- Phase G1D introduces only the Organization service catalog. A Service
-- Definition states what the Organization can offer; it never enrolls a
-- Client and carries no pricing, cadence, obligation, delivery, or billing.

create table public.service_definitions (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  code text not null,
  name text not null,
  description text,
  status text not null default 'draft',
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_definitions_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_definitions_organization_id_key
    unique (organization_id, id),
  constraint service_definitions_organization_code_key
    unique (organization_id, code),
  constraint service_definitions_code_check check (
    code ~ '^[a-z][a-z0-9_]{0,63}$'
  ),
  constraint service_definitions_name_check check (
    name = pg_catalog.btrim(pg_catalog.normalize(name, 'NFKC'))
    and pg_catalog.char_length(name) between 1 and 120
    and name !~ '[<>[:cntrl:]]'
  ),
  constraint service_definitions_description_check check (
    description is null or (
      description = pg_catalog.btrim(
        pg_catalog.normalize(description, 'NFKC')
      )
      and pg_catalog.char_length(description) between 1 and 1000
      and description !~ '[<>[:cntrl:]]'
    )
  ),
  constraint service_definitions_status_check check (
    status in ('draft', 'active', 'retired')
  )
);

alter table public.service_definitions owner to postgres;
alter table public.service_definitions enable row level security;
revoke all on table public.service_definitions
  from public, anon, authenticated, service_role;

comment on table public.service_definitions is
  'Organization service catalog only. A row describes an offerable service type, never Client enrollment, commercial terms, obligations, or delivery cadence.';
comment on column public.service_definitions.code is
  'Immutable Organization-scoped stable machine identifier.';
comment on column public.service_definitions.status is
  'Catalog lifecycle: draft, active, or terminal retired.';

create index service_definitions_organization_status_name_code_idx
  on public.service_definitions(
    organization_id,
    status,
    (pg_catalog.lower(name) collate "C"),
    code,
    id
  );

create function public.guard_service_definition_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception using
      errcode = '55000', message = 'SERVICE_DEFINITION_DELETE_FORBIDDEN';
  end if;

  if new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.code is distinct from old.code
    or new.created_at is distinct from old.created_at
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_DEFINITION_IMMUTABLE_FIELD';
  end if;

  if old.status = 'retired' then
    raise exception using
      errcode = '55000', message = 'SERVICE_DEFINITION_RETIRED';
  end if;

  if new.status is distinct from old.status then
    if (old.status, new.status) not in (
      ('draft', 'active'),
      ('draft', 'retired'),
      ('active', 'retired')
    ) or new.name is distinct from old.name
      or new.description is distinct from old.description
    then
      raise exception using
        errcode = '55000', message = 'SERVICE_DEFINITION_INVALID_STATE';
    end if;
  end if;
  return new;
end
$$;

alter function public.guard_service_definition_mutation() owner to postgres;
revoke all on function public.guard_service_definition_mutation()
  from public, anon, authenticated, service_role;

create trigger service_definitions_set_updated_at
before update on public.service_definitions
for each row execute function public.set_updated_at();
create trigger service_definitions_validate_mutation
before update or delete on public.service_definitions
for each row execute function public.guard_service_definition_mutation();

create table public.service_definition_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  service_definition_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null,
  previous_values jsonb,
  new_values jsonb,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_definition_events_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_definition_events_definition_fk
    foreign key (organization_id, service_definition_id)
    references public.service_definitions(organization_id, id),
  constraint service_definition_events_actor_membership_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_definition_events_lineage_key
    unique (organization_id, service_definition_id, id),
  constraint service_definition_events_event_type_check check (
    event_type in ('created', 'details_updated', 'activated', 'retired')
  ),
  constraint service_definition_events_previous_values_check check (
    previous_values is null
    or pg_catalog.jsonb_typeof(previous_values) = 'object'
  ),
  constraint service_definition_events_new_values_check check (
    new_values is null
    or pg_catalog.jsonb_typeof(new_values) = 'object'
  )
);

create index service_definition_events_definition_chronology_idx
  on public.service_definition_events(
    organization_id, service_definition_id, created_at, id
  );

create table public.service_definition_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  service_definition_id uuid not null,
  command_type text not null,
  request_fingerprint_sha256_checksum text not null,
  service_definition_event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_definition_operations_pkey
    primary key (organization_id, operation_id),
  constraint service_definition_operations_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint service_definition_operations_definition_fk
    foreign key (organization_id, service_definition_id)
    references public.service_definitions(organization_id, id),
  constraint service_definition_operations_event_lineage_fk
    foreign key (
      organization_id, service_definition_id, service_definition_event_id
    ) references public.service_definition_events(
      organization_id, service_definition_id, id
    ),
  constraint service_definition_operations_command_type_check check (
    command_type in (
      'create_service_definition', 'update_service_definition',
      'activate_service_definition', 'retire_service_definition'
    )
  ),
  constraint service_definition_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint service_definition_operations_result_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  ),
  constraint service_definition_operations_event_key
    unique (service_definition_event_id)
);

create index service_definition_operations_definition_chronology_idx
  on public.service_definition_operations(
    organization_id, service_definition_id, created_at, operation_id
  );

alter table public.service_definition_events owner to postgres;
alter table public.service_definition_operations owner to postgres;
alter table public.service_definition_events enable row level security;
alter table public.service_definition_operations enable row level security;
revoke all on table
  public.service_definition_events,
  public.service_definition_operations
from public, anon, authenticated, service_role;

comment on table public.service_definition_events is
  'Immutable meaningful Service Definition lifecycle and details evidence.';
comment on table public.service_definition_operations is
  'Immutable Organization-scoped Service Definition command replay evidence.';

create function public.reject_service_definition_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000', message = 'SERVICE_DEFINITION_EVIDENCE_IMMUTABLE';
end
$$;

alter function public.reject_service_definition_evidence_mutation()
  owner to postgres;
revoke all on function public.reject_service_definition_evidence_mutation()
  from public, anon, authenticated, service_role;

create trigger service_definition_events_reject_mutation
before update or delete on public.service_definition_events
for each row execute function public.reject_service_definition_evidence_mutation();
create trigger service_definition_operations_reject_mutation
before update or delete on public.service_definition_operations
for each row execute function public.reject_service_definition_evidence_mutation();

create function public.resolve_service_definition_actor_context(p_org_id uuid)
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
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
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

create function public.canonical_service_definition_code(p_code text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
begin
  if p_code is null or p_code !~ '^[a-z][a-z0-9_]{0,63}$' then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
  end if;
  return p_code;
end
$$;

create function public.canonical_service_definition_name(p_name text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_name text := pg_catalog.btrim(pg_catalog.normalize(p_name, 'NFKC'));
begin
  if v_name is null
    or pg_catalog.char_length(v_name) not between 1 and 120
    or v_name ~ '[<>[:cntrl:]]'
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
  end if;
  return v_name;
end
$$;

create function public.canonical_service_definition_description(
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
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
  end if;
  return v_description;
end
$$;

create function public.service_definition_request_fingerprint(p_request jsonb)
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

create function public.service_definition_result_snapshot(
  p_org_id uuid,
  p_service_definition_id uuid
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'service_definition_id', definition.id,
    'code', definition.code,
    'name', definition.name,
    'description', definition.description,
    'status', definition.status,
    'created_at', definition.created_at,
    'updated_at', definition.updated_at
  )
  from public.service_definitions as definition
  where definition.organization_id = p_org_id
    and definition.id = p_service_definition_id
$$;

create function public.service_definition_result_from_snapshot(
  p_snapshot jsonb,
  p_replayed boolean
)
returns table(
  service_definition_id uuid,
  code text,
  name text,
  description text,
  status text,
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
    (p_snapshot ->> 'service_definition_id')::uuid,
    p_snapshot ->> 'code',
    p_snapshot ->> 'name',
    p_snapshot ->> 'description',
    p_snapshot ->> 'status',
    (p_snapshot ->> 'created_at')::timestamptz,
    (p_snapshot ->> 'updated_at')::timestamptz,
    p_replayed
$$;

create function public.claim_service_definition_operation(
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
  v_operation public.service_definition_operations;
begin
  if p_operation_id is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'atlas_service_definition_operation:' || p_org_id::text || ':'
        || p_operation_id::text,
      0
    )
  );

  select operation.* into v_operation
  from public.service_definition_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;

  if found then
    if v_operation.command_type is distinct from p_command_type
      or v_operation.request_fingerprint_sha256_checksum
        is distinct from p_request_fingerprint
    then
      raise exception using
        errcode = '55000', message = 'SERVICE_DEFINITION_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.finish_service_definition_operation(
  p_org_id uuid,
  p_operation_id uuid,
  p_command_type text,
  p_request_fingerprint text,
  p_service_definition_id uuid,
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
  insert into public.service_definition_events(
    organization_id, service_definition_id, actor_membership_id,
    event_type, previous_values, new_values
  ) values (
    p_org_id, p_service_definition_id, p_actor_membership_id,
    p_event_type, p_previous_values, p_new_values
  ) returning id into v_event_id;

  v_snapshot := public.service_definition_result_snapshot(
    p_org_id, p_service_definition_id
  );
  if v_snapshot is null then
    raise exception using
      errcode = '55000', message = 'SERVICE_DEFINITION_NOT_FOUND';
  end if;

  insert into public.service_definition_operations(
    organization_id, operation_id, service_definition_id, command_type,
    request_fingerprint_sha256_checksum, service_definition_event_id,
    result_snapshot
  ) values (
    p_org_id, p_operation_id, p_service_definition_id, p_command_type,
    p_request_fingerprint, v_event_id, v_snapshot
  );
  return v_snapshot;
end
$$;

create function public.get_service_definitions(
  p_org_id uuid,
  p_status text default 'active',
  p_limit integer default 100
)
returns table(
  service_definition_id uuid,
  code text,
  name text,
  description text,
  status text,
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
begin
  select * into v_actor
  from public.resolve_service_definition_actor_context(p_org_id);
  if p_status is null
    or p_status not in ('draft', 'active', 'retired', 'all')
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    definition.id,
    definition.code,
    definition.name,
    definition.description,
    definition.status,
    definition.created_at,
    definition.updated_at,
    (
      v_actor.actor_role in ('owner', 'administrator')
      and definition.status in ('draft', 'active')
    ) or (
      v_actor.actor_role = 'sales_manager'
      and definition.status = 'draft'
    ),
    v_actor.actor_role in ('owner', 'administrator')
      and definition.status = 'draft',
    v_actor.actor_role in ('owner', 'administrator')
      and definition.status in ('draft', 'active')
  from public.service_definitions as definition
  where definition.organization_id = p_org_id
    and (p_status = 'all' or definition.status = p_status)
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'finance'
        and definition.status in ('active', 'retired')
      )
      or (
        v_actor.actor_role in ('designer', 'salesperson')
        and definition.status = 'active'
      )
    )
  order by
    pg_catalog.lower(definition.name) collate "C",
    definition.code collate "C",
    definition.id
  limit p_limit;
end
$$;

create function public.create_service_definition(
  p_org_id uuid,
  p_operation_id uuid,
  p_code text,
  p_name text,
  p_description text
)
returns table(
  service_definition_id uuid, code text, name text, description text,
  status text, created_at timestamptz, updated_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_code text;
  v_name text;
  v_description text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_definition_id uuid;
begin
  select * into v_actor
  from public.resolve_service_definition_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_code := public.canonical_service_definition_code(p_code);
  v_name := public.canonical_service_definition_name(p_name);
  v_description := public.canonical_service_definition_description(
    p_description
  );
  v_fingerprint := public.service_definition_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-definition-command.v1',
      'create_service_definition', v_code, v_name, v_description
    )
  );
  v_snapshot := public.claim_service_definition_operation(
    p_org_id, p_operation_id, 'create_service_definition', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_definition_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  if exists (
    select 1 from public.service_definitions as definition
    where definition.organization_id = p_org_id
      and definition.code = v_code
  ) then
    raise exception using
      errcode = '23505', message = 'SERVICE_DEFINITION_CODE_CONFLICT';
  end if;

  insert into public.service_definitions(
    organization_id, code, name, description
  ) values (
    p_org_id, v_code, v_name, v_description
  ) returning id into v_definition_id;

  v_snapshot := public.finish_service_definition_operation(
    p_org_id, p_operation_id, 'create_service_definition', v_fingerprint,
    v_definition_id, v_actor.actor_membership_id, 'created', null,
    pg_catalog.jsonb_build_object(
      'code', v_code, 'name', v_name, 'description', v_description,
      'status', 'draft'
    )
  );
  return query select *
  from public.service_definition_result_from_snapshot(v_snapshot, false);
exception
  when unique_violation then
    raise exception using
      errcode = '23505', message = 'SERVICE_DEFINITION_CODE_CONFLICT';
end
$$;

create function public.update_service_definition(
  p_org_id uuid,
  p_service_definition_id uuid,
  p_operation_id uuid,
  p_name text,
  p_description text
)
returns table(
  service_definition_id uuid, code text, name text, description text,
  status text, created_at timestamptz, updated_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_definition public.service_definitions;
  v_name text;
  v_description text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_service_definition_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_service_definition_id is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
  end if;
  v_name := public.canonical_service_definition_name(p_name);
  v_description := public.canonical_service_definition_description(
    p_description
  );
  v_fingerprint := public.service_definition_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-definition-command.v1',
      'update_service_definition', p_service_definition_id,
      v_name, v_description
    )
  );
  v_snapshot := public.claim_service_definition_operation(
    p_org_id, p_operation_id, 'update_service_definition', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_definition_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select definition.* into v_definition
  from public.service_definitions as definition
  where definition.organization_id = p_org_id
    and definition.id = p_service_definition_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_NOT_FOUND';
  end if;
  if v_definition.status = 'retired'
    or (
      v_actor.actor_role = 'sales_manager'
      and v_definition.status <> 'draft'
    )
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_DEFINITION_INVALID_STATE';
  end if;
  if v_definition.name = v_name
    and v_definition.description is not distinct from v_description
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_DEFINITION_NO_CHANGE';
  end if;

  update public.service_definitions as definition
  set name = v_name, description = v_description
  where definition.organization_id = p_org_id
    and definition.id = p_service_definition_id;

  v_snapshot := public.finish_service_definition_operation(
    p_org_id, p_operation_id, 'update_service_definition', v_fingerprint,
    p_service_definition_id, v_actor.actor_membership_id,
    'details_updated',
    pg_catalog.jsonb_build_object(
      'name', v_definition.name,
      'description', v_definition.description
    ),
    pg_catalog.jsonb_build_object(
      'name', v_name, 'description', v_description
    )
  );
  return query select *
  from public.service_definition_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.set_service_definition_lifecycle(
  p_org_id uuid,
  p_service_definition_id uuid,
  p_operation_id uuid,
  p_command_type text,
  p_target_status text
)
returns table(
  service_definition_id uuid, code text, name text, description text,
  status text, created_at timestamptz, updated_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_definition public.service_definitions;
  v_event_type text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_service_definition_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_service_definition_id is null or (
    p_command_type, p_target_status
  ) not in (
    ('activate_service_definition', 'active'),
    ('retire_service_definition', 'retired')
  ) then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
  end if;
  v_event_type := case p_target_status
    when 'active' then 'activated' else 'retired' end;
  v_fingerprint := public.service_definition_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-definition-command.v1',
      p_command_type, p_service_definition_id
    )
  );
  v_snapshot := public.claim_service_definition_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_definition_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select definition.* into v_definition
  from public.service_definitions as definition
  where definition.organization_id = p_org_id
    and definition.id = p_service_definition_id
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_NOT_FOUND';
  end if;
  if (p_target_status = 'active' and v_definition.status <> 'draft')
    or (
      p_target_status = 'retired'
      and v_definition.status not in ('draft', 'active')
    )
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_DEFINITION_INVALID_STATE';
  end if;

  update public.service_definitions as definition
  set status = p_target_status
  where definition.organization_id = p_org_id
    and definition.id = p_service_definition_id;

  v_snapshot := public.finish_service_definition_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint,
    p_service_definition_id, v_actor.actor_membership_id, v_event_type,
    pg_catalog.jsonb_build_object('status', v_definition.status),
    pg_catalog.jsonb_build_object('status', p_target_status)
  );
  return query select *
  from public.service_definition_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.activate_service_definition(
  p_org_id uuid,
  p_service_definition_id uuid,
  p_operation_id uuid
)
returns table(
  service_definition_id uuid, code text, name text, description text,
  status text, created_at timestamptz, updated_at timestamptz,
  replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.set_service_definition_lifecycle(
    p_org_id, p_service_definition_id, p_operation_id,
    'activate_service_definition', 'active'
  )
$$;

create function public.retire_service_definition(
  p_org_id uuid,
  p_service_definition_id uuid,
  p_operation_id uuid
)
returns table(
  service_definition_id uuid, code text, name text, description text,
  status text, created_at timestamptz, updated_at timestamptz,
  replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.set_service_definition_lifecycle(
    p_org_id, p_service_definition_id, p_operation_id,
    'retire_service_definition', 'retired'
  )
$$;

alter function public.resolve_service_definition_actor_context(uuid)
  owner to postgres;
alter function public.canonical_service_definition_code(text)
  owner to postgres;
alter function public.canonical_service_definition_name(text)
  owner to postgres;
alter function public.canonical_service_definition_description(text)
  owner to postgres;
alter function public.service_definition_request_fingerprint(jsonb)
  owner to postgres;
alter function public.service_definition_result_snapshot(uuid, uuid)
  owner to postgres;
alter function public.service_definition_result_from_snapshot(jsonb, boolean)
  owner to postgres;
alter function public.claim_service_definition_operation(uuid, uuid, text, text)
  owner to postgres;
alter function public.finish_service_definition_operation(
  uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb
) owner to postgres;
alter function public.set_service_definition_lifecycle(
  uuid, uuid, uuid, text, text
) owner to postgres;
alter function public.get_service_definitions(uuid, text, integer)
  owner to postgres;
alter function public.create_service_definition(uuid, uuid, text, text, text)
  owner to postgres;
alter function public.update_service_definition(uuid, uuid, uuid, text, text)
  owner to postgres;
alter function public.activate_service_definition(uuid, uuid, uuid)
  owner to postgres;
alter function public.retire_service_definition(uuid, uuid, uuid)
  owner to postgres;

revoke all on function
  public.resolve_service_definition_actor_context(uuid),
  public.canonical_service_definition_code(text),
  public.canonical_service_definition_name(text),
  public.canonical_service_definition_description(text),
  public.service_definition_request_fingerprint(jsonb),
  public.service_definition_result_snapshot(uuid, uuid),
  public.service_definition_result_from_snapshot(jsonb, boolean),
  public.claim_service_definition_operation(uuid, uuid, text, text),
  public.finish_service_definition_operation(
    uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb
  ),
  public.set_service_definition_lifecycle(uuid, uuid, uuid, text, text)
from public, anon, authenticated, service_role;

revoke all on function
  public.get_service_definitions(uuid, text, integer),
  public.create_service_definition(uuid, uuid, text, text, text),
  public.update_service_definition(uuid, uuid, uuid, text, text),
  public.activate_service_definition(uuid, uuid, uuid),
  public.retire_service_definition(uuid, uuid, uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_service_definitions(uuid, text, integer),
  public.create_service_definition(uuid, uuid, text, text, text),
  public.update_service_definition(uuid, uuid, uuid, text, text),
  public.activate_service_definition(uuid, uuid, uuid),
  public.retire_service_definition(uuid, uuid, uuid)
to authenticated;

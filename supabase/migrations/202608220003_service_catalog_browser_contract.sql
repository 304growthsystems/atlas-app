-- Browser-facing Service Catalog reads and commands use the immutable
-- Organization-scoped Service code, never the private Definition UUID. Mutations
-- also compare the rendered version after exact operation replay is resolved.

create function public.service_catalog_result_from_snapshot(
  p_snapshot jsonb,
  p_replayed boolean
)
returns table(
  service_code text,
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
    p_snapshot ->> 'code',
    p_snapshot ->> 'name',
    p_snapshot ->> 'description',
    p_snapshot ->> 'status',
    (p_snapshot ->> 'created_at')::timestamptz,
    (p_snapshot ->> 'updated_at')::timestamptz,
    p_replayed
$$;

create function public.get_service_catalog(
  p_org_id uuid,
  p_status text default 'active',
  p_limit integer default 100
)
returns table(
  service_code text,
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
volatile
security definer
set search_path = ''
as $$
begin
  return query select
    definition.code,
    definition.name,
    definition.description,
    definition.status,
    definition.created_at,
    definition.updated_at,
    definition.can_edit and definition.code <> 'community_connect',
    definition.can_activate and definition.code <> 'community_connect',
    definition.can_retire and definition.code <> 'community_connect'
  from public.get_service_definitions(p_org_id, p_status, p_limit)
    as definition;
end
$$;

create function public.create_service_catalog_entry(
  p_org_id uuid,
  p_operation_id uuid,
  p_code text,
  p_name text,
  p_description text
)
returns table(
  service_code text,
  name text,
  description text,
  status text,
  created_at timestamptz,
  updated_at timestamptz,
  replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select
    definition.code,
    definition.name,
    definition.description,
    definition.status,
    definition.created_at,
    definition.updated_at,
    definition.replayed
  from public.create_service_definition(
    p_org_id, p_operation_id, p_code, p_name, p_description
  ) as definition
$$;

create function public.update_service_catalog_entry(
  p_org_id uuid,
  p_service_code text,
  p_expected_updated_at timestamptz,
  p_operation_id uuid,
  p_name text,
  p_description text
)
returns table(
  service_code text,
  name text,
  description text,
  status text,
  created_at timestamptz,
  updated_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_definition public.service_definitions;
  v_code text;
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

  v_code := public.canonical_service_definition_code(p_service_code);
  v_name := public.canonical_service_definition_name(p_name);
  v_description := public.canonical_service_definition_description(p_description);
  if p_expected_updated_at is null then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_INVALID_INPUT';
  end if;

  v_fingerprint := public.service_definition_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.service-catalog-command.v1', 'update_service_definition',
      v_code, p_expected_updated_at, v_name, v_description
    )
  );
  v_snapshot := public.claim_service_definition_operation(
    p_org_id, p_operation_id, 'update_service_definition', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_catalog_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select definition.* into v_definition
  from public.service_definitions as definition
  where definition.organization_id = p_org_id
    and definition.code = v_code
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_NOT_FOUND';
  end if;
  if v_definition.updated_at is distinct from p_expected_updated_at then
    raise exception using
      errcode = '40001', message = 'SERVICE_DEFINITION_STALE';
  end if;
  if v_definition.status = 'retired'
    or (v_actor.actor_role = 'sales_manager' and v_definition.status <> 'draft')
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
    and definition.id = v_definition.id;

  v_snapshot := public.finish_service_definition_operation(
    p_org_id, p_operation_id, 'update_service_definition', v_fingerprint,
    v_definition.id, v_actor.actor_membership_id, 'details_updated',
    pg_catalog.jsonb_build_object(
      'name', v_definition.name, 'description', v_definition.description
    ),
    pg_catalog.jsonb_build_object('name', v_name, 'description', v_description)
  );
  return query select *
  from public.service_catalog_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.set_service_catalog_lifecycle(
  p_org_id uuid,
  p_service_code text,
  p_expected_updated_at timestamptz,
  p_operation_id uuid,
  p_command_type text,
  p_target_status text
)
returns table(
  service_code text,
  name text,
  description text,
  status text,
  created_at timestamptz,
  updated_at timestamptz,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_definition public.service_definitions;
  v_code text;
  v_event_type text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_service_definition_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  v_code := public.canonical_service_definition_code(p_service_code);
  if p_expected_updated_at is null or (p_command_type, p_target_status) not in (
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
      'atlas.service-catalog-command.v1', p_command_type,
      v_code, p_expected_updated_at
    )
  );
  v_snapshot := public.claim_service_definition_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.service_catalog_result_from_snapshot(v_snapshot, true);
    return;
  end if;

  select definition.* into v_definition
  from public.service_definitions as definition
  where definition.organization_id = p_org_id
    and definition.code = v_code
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'SERVICE_DEFINITION_NOT_FOUND';
  end if;
  if v_definition.updated_at is distinct from p_expected_updated_at then
    raise exception using
      errcode = '40001', message = 'SERVICE_DEFINITION_STALE';
  end if;
  if (p_target_status = 'active' and v_definition.status <> 'draft')
    or (p_target_status = 'retired' and v_definition.status not in ('draft', 'active'))
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_DEFINITION_INVALID_STATE';
  end if;

  update public.service_definitions as definition
  set status = p_target_status
  where definition.organization_id = p_org_id
    and definition.id = v_definition.id;

  v_snapshot := public.finish_service_definition_operation(
    p_org_id, p_operation_id, p_command_type, v_fingerprint,
    v_definition.id, v_actor.actor_membership_id, v_event_type,
    pg_catalog.jsonb_build_object('status', v_definition.status),
    pg_catalog.jsonb_build_object('status', p_target_status)
  );
  return query select *
  from public.service_catalog_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.activate_service_catalog_entry(
  p_org_id uuid,
  p_service_code text,
  p_expected_updated_at timestamptz,
  p_operation_id uuid
)
returns table(
  service_code text, name text, description text, status text,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.set_service_catalog_lifecycle(
    p_org_id, p_service_code, p_expected_updated_at, p_operation_id,
    'activate_service_definition', 'active'
  )
$$;

create function public.retire_service_catalog_entry(
  p_org_id uuid,
  p_service_code text,
  p_expected_updated_at timestamptz,
  p_operation_id uuid
)
returns table(
  service_code text, name text, description text, status text,
  created_at timestamptz, updated_at timestamptz, replayed boolean
)
language sql
security definer
set search_path = ''
as $$
  select * from public.set_service_catalog_lifecycle(
    p_org_id, p_service_code, p_expected_updated_at, p_operation_id,
    'retire_service_definition', 'retired'
  )
$$;

create function public.create_client_service_from_catalog(
  p_org_id uuid,
  p_operation_id uuid,
  p_client_id uuid,
  p_service_code text
)
returns table(
  service_code text,
  status text,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_operation public.client_service_operations;
  v_service_definition_id uuid;
begin
  select * into v_actor
  from public.resolve_client_service_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_operation_id is null
    or p_client_id is null
    or p_service_code is null
    or p_service_code !~ '^[a-z][a-z0-9_]{0,63}$'
  then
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
    if v_operation.command_type is distinct from 'create'
      or not exists (
        select 1
        from public.client_services as client_service
        join public.service_definitions as definition
          on definition.organization_id = client_service.organization_id
          and definition.id = client_service.service_definition_id
        where client_service.organization_id = p_org_id
          and client_service.id = v_operation.client_service_id
          and client_service.client_id = p_client_id
          and definition.code = p_service_code
      )
    then
      raise exception using
        errcode = '55000', message = 'CLIENT_SERVICE_OPERATION_CONFLICT';
    end if;
    return query select
      p_service_code,
      v_operation.result_snapshot ->> 'status',
      true;
    return;
  end if;

  select definition.id into v_service_definition_id
  from public.service_definitions as definition
  where definition.organization_id = p_org_id
    and definition.code = p_service_code;
  if not found then
    raise exception using
      errcode = '55000', message = 'CLIENT_SERVICE_DEFINITION_INACTIVE';
  end if;

  return query
  select p_service_code, result.status, result.replayed
  from public.create_client_service(
    p_org_id, p_operation_id, p_client_id, v_service_definition_id
  ) as result;
end
$$;

alter function public.service_catalog_result_from_snapshot(jsonb, boolean)
  owner to postgres;
alter function public.get_service_catalog(uuid, text, integer)
  owner to postgres;
alter function public.create_service_catalog_entry(uuid, uuid, text, text, text)
  owner to postgres;
alter function public.update_service_catalog_entry(
  uuid, text, timestamptz, uuid, text, text
) owner to postgres;
alter function public.set_service_catalog_lifecycle(
  uuid, text, timestamptz, uuid, text, text
) owner to postgres;
alter function public.activate_service_catalog_entry(
  uuid, text, timestamptz, uuid
) owner to postgres;
alter function public.retire_service_catalog_entry(
  uuid, text, timestamptz, uuid
) owner to postgres;
alter function public.create_client_service_from_catalog(uuid, uuid, uuid, text)
  owner to postgres;

revoke all on function
  public.service_catalog_result_from_snapshot(jsonb, boolean),
  public.set_service_catalog_lifecycle(
    uuid, text, timestamptz, uuid, text, text
  )
from public, anon, authenticated, service_role;

revoke all on function
  public.get_service_catalog(uuid, text, integer),
  public.create_service_catalog_entry(uuid, uuid, text, text, text),
  public.update_service_catalog_entry(
    uuid, text, timestamptz, uuid, text, text
  ),
  public.activate_service_catalog_entry(uuid, text, timestamptz, uuid),
  public.retire_service_catalog_entry(uuid, text, timestamptz, uuid),
  public.create_client_service_from_catalog(uuid, uuid, uuid, text)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_service_catalog(uuid, text, integer),
  public.create_service_catalog_entry(uuid, uuid, text, text, text),
  public.update_service_catalog_entry(
    uuid, text, timestamptz, uuid, text, text
  ),
  public.activate_service_catalog_entry(uuid, text, timestamptz, uuid),
  public.retire_service_catalog_entry(uuid, text, timestamptz, uuid),
  public.create_client_service_from_catalog(uuid, uuid, uuid, text)
to authenticated;

comment on function public.get_service_catalog(uuid, text, integer) is
  'Role-projected Service Catalog read without browser-visible UUID identity.';
comment on function public.update_service_catalog_entry(
  uuid, text, timestamptz, uuid, text, text
) is
  'Stale-safe Service Catalog details command using Organization-scoped Service code.';

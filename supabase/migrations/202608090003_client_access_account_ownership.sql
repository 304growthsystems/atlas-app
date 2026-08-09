-- Phase G1B establishes Client account ownership, role-projected reads, and
-- idempotent controlled Client lifecycle commands. Client remains the
-- canonical shared identity; Advertiser is a same-ID compatibility subtype.

alter table public.clients
  add column primary_account_owner_membership_id uuid,
  add constraint clients_primary_account_owner_membership_fk
    foreign key (organization_id, primary_account_owner_membership_id)
    references public.organization_memberships(organization_id, id);

create index clients_organization_account_owner_status_name_idx
  on public.clients(
    organization_id,
    primary_account_owner_membership_id,
    status,
    normalized_name,
    id
  );

comment on column public.clients.primary_account_owner_membership_id is
  'Historical tenant-safe relationship/sales owner. Assignment requires a currently active eligible internal Membership and Profile; later inactivity does not erase lineage.';

create table public.client_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  client_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null,
  previous_values jsonb,
  new_values jsonb,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_events_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint client_events_client_fk
    foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint client_events_actor_membership_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_events_organization_client_id_key
    unique (organization_id, client_id, id),
  constraint client_events_event_type_check check (
    event_type in (
      'created', 'identity_updated', 'account_owner_changed',
      'archived', 'restored'
    )
  ),
  constraint client_events_previous_values_check check (
    previous_values is null
    or pg_catalog.jsonb_typeof(previous_values) = 'object'
  ),
  constraint client_events_new_values_check check (
    new_values is null
    or pg_catalog.jsonb_typeof(new_values) = 'object'
  )
);

create index client_events_organization_client_created_at_idx
  on public.client_events(organization_id, client_id, created_at, id);
create index client_events_organization_actor_idx
  on public.client_events(organization_id, actor_membership_id);

create table public.client_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  client_id uuid not null,
  operation_type text not null,
  request_fingerprint_sha256_checksum text not null,
  client_event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_operations_pkey primary key (organization_id, operation_id),
  constraint client_operations_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint client_operations_client_fk
    foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint client_operations_event_lineage_fk
    foreign key (organization_id, client_id, client_event_id)
    references public.client_events(organization_id, client_id, id),
  constraint client_operations_operation_type_check check (
    operation_type in (
      'create_client', 'update_client_identity',
      'set_client_account_owner', 'archive_client', 'restore_client'
    )
  ),
  constraint client_operations_request_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint client_operations_result_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  )
);

create index client_operations_organization_client_idx
  on public.client_operations(organization_id, client_id, created_at);
create unique index client_operations_client_event_key
  on public.client_operations(client_event_id);

comment on table public.client_events is
  'Immutable authoritative Client lifecycle and material-change evidence.';
comment on table public.client_operations is
  'Immutable organization-scoped Client command evidence for exact replay and changed-request conflict detection.';

create function public.reject_client_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using errcode = '55000', message = 'CLIENT_EVIDENCE_IMMUTABLE';
end
$$;

alter function public.reject_client_evidence_mutation() owner to postgres;
revoke all on function public.reject_client_evidence_mutation()
  from public, anon, authenticated, service_role;

create trigger client_events_reject_mutation
before update or delete on public.client_events
for each row execute function public.reject_client_evidence_mutation();
create trigger client_operations_reject_mutation
before update or delete on public.client_operations
for each row execute function public.reject_client_evidence_mutation();

alter table public.client_events owner to postgres;
alter table public.client_operations owner to postgres;
alter table public.client_events enable row level security;
alter table public.client_operations enable row level security;
revoke all on public.client_events, public.client_operations
  from public, anon, authenticated, service_role;

create function public.resolve_client_actor_context(p_org_id uuid)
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
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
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

create function public.canonical_client_name(p_name text)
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
    or pg_catalog.char_length(v_name) not between 1 and 160
    or v_name ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(pg_catalog.lower(v_name)) > 160
  then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  return v_name;
end
$$;

create function public.client_request_fingerprint(p_request jsonb)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select pg_catalog.encode(
    extensions.digest(pg_catalog.convert_to(p_request::text, 'UTF8'), 'sha256'),
    'hex'
  )
$$;

create function public.client_account_owner_permitted(
  p_org_id uuid,
  p_membership_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_membership_id is null or exists (
    select 1
    from public.organization_memberships as membership
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
    where membership.organization_id = p_org_id
      and membership.id = p_membership_id
      and membership.status = 'active'
      and membership.role in (
        'owner', 'administrator', 'sales_manager', 'salesperson'
      )
  )
$$;

create function public.client_result_snapshot(
  p_org_id uuid,
  p_client_id uuid
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'client_id', client.id,
    'name', client.name,
    'status', client.status,
    'primary_account_owner_membership_id',
      client.primary_account_owner_membership_id,
    'updated_at', client.updated_at
  )
  from public.clients as client
  where client.organization_id = p_org_id
    and client.id = p_client_id
$$;

create function public.client_result_from_snapshot(
  p_snapshot jsonb,
  p_replayed boolean
)
returns table(
  client_id uuid,
  name text,
  status text,
  primary_account_owner_membership_id uuid,
  updated_at timestamptz,
  replayed boolean
)
language sql
immutable
security definer
set search_path = ''
as $$
  select
    (p_snapshot ->> 'client_id')::uuid,
    p_snapshot ->> 'name',
    p_snapshot ->> 'status',
    (p_snapshot ->> 'primary_account_owner_membership_id')::uuid,
    (p_snapshot ->> 'updated_at')::timestamptz,
    p_replayed
$$;

create function public.claim_client_operation(
  p_org_id uuid,
  p_operation_id uuid,
  p_operation_type text,
  p_request_fingerprint text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operation public.client_operations;
begin
  if p_operation_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'atlas_client_operation:' || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select operation.* into v_operation
  from public.client_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;

  if found then
    if v_operation.operation_type is distinct from p_operation_type
      or v_operation.request_fingerprint_sha256_checksum
        is distinct from p_request_fingerprint
    then
      raise exception using
        errcode = '55000', message = 'CLIENT_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.finish_client_operation(
  p_org_id uuid,
  p_operation_id uuid,
  p_operation_type text,
  p_request_fingerprint text,
  p_client_id uuid,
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
  insert into public.client_events(
    organization_id, client_id, actor_membership_id, event_type,
    previous_values, new_values
  ) values (
    p_org_id, p_client_id, p_actor_membership_id, p_event_type,
    p_previous_values, p_new_values
  ) returning id into v_event_id;

  v_snapshot := public.client_result_snapshot(p_org_id, p_client_id);
  if v_snapshot is null then
    raise exception using errcode = '55000', message = 'CLIENT_NOT_FOUND';
  end if;

  insert into public.client_operations(
    organization_id, operation_id, client_id, operation_type,
    request_fingerprint_sha256_checksum, client_event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, p_client_id, p_operation_type,
    p_request_fingerprint, v_event_id, v_snapshot
  );
  return v_snapshot;
end
$$;

-- G1A protected Client identity from generic writes. G1B permits only the
-- canonical Client command to cross that guard and teaches the Advertiser
-- compatibility trigger to mirror, rather than recursively write Client.
create or replace function public.protect_linked_client_identity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if pg_catalog.pg_trigger_depth() = 1
    and pg_catalog.current_setting('atlas.client_identity_command', true)
      is distinct from old.id::text
    and (
      new.id is distinct from old.id
      or new.organization_id is distinct from old.organization_id
      or new.name is distinct from old.name
      or new.normalized_name is distinct from old.normalized_name
    )
    and exists (
      select 1 from public.advertisers as advertiser
      where advertiser.id = old.id
        and advertiser.organization_id = old.organization_id
    )
  then
    raise exception using
      errcode = '55000', message = 'CLIENT_IDENTITY_UPDATE_RPC_REQUIRED';
  end if;
  return new;
end
$$;

create or replace function public.synchronize_advertiser_client_identity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_client public.clients;
  v_canonical_name text;
begin
  if tg_op = 'UPDATE' and (
    new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
  ) then
    raise exception using errcode = '55000', message = 'ADVERTISER_IDENTITY_IMMUTABLE';
  end if;

  if pg_catalog.current_setting('atlas.client_identity_command', true)
      = new.id::text
  then
    select client.* into v_client
    from public.clients as client
    where client.organization_id = new.organization_id
      and client.id = new.id;
    if not found then
      raise exception using errcode = '55000', message = 'CLIENT_NOT_FOUND';
    end if;
    new.name := v_client.name;
    new.normalized_name := v_client.normalized_name;
    return new;
  end if;

  v_canonical_name := pg_catalog.btrim(pg_catalog.normalize(new.name, 'NFKC'));
  if v_canonical_name is null
    or pg_catalog.char_length(v_canonical_name) not between 1 and 160
    or v_canonical_name ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(pg_catalog.lower(v_canonical_name)) > 160
  then
    raise exception using errcode = '23514', message = 'INVALID_ADVERTISER_NAME';
  end if;
  new.name := v_canonical_name;
  new.normalized_name := pg_catalog.lower(v_canonical_name);

  if tg_op = 'INSERT' then
    select client.* into v_client
    from public.clients as client
    where client.id = new.id;
    if found then
      if v_client.organization_id is distinct from new.organization_id then
        raise exception using errcode = '23503', message = 'ADVERTISER_CLIENT_TENANT_MISMATCH';
      end if;
      new.name := v_client.name;
      new.normalized_name := v_client.normalized_name;
    else
      insert into public.clients(
        id, organization_id, name, normalized_name, status,
        created_at, updated_at
      ) values (
        new.id, new.organization_id, new.name, new.normalized_name, 'active',
        new.created_at, new.updated_at
      );
    end if;
  elsif new.name is distinct from old.name
    or new.normalized_name is distinct from old.normalized_name
  then
    update public.clients as client
    set name = new.name, normalized_name = new.normalized_name
    where client.id = new.id
      and client.organization_id = new.organization_id;
    if not found then
      insert into public.clients(
        id, organization_id, name, normalized_name, status,
        created_at, updated_at
      ) values (
        new.id, new.organization_id, new.name, new.normalized_name, 'active',
        new.created_at, new.updated_at
      );
    end if;
  end if;
  return new;
end
$$;

create function public.get_clients(
  p_org_id uuid,
  p_status text default 'active',
  p_limit integer default 100
)
returns table(
  client_id uuid,
  name text,
  status text,
  primary_account_owner_display_name text,
  has_account_owner boolean,
  is_advertiser boolean,
  advertiser_status text,
  created_at timestamptz,
  updated_at timestamptz,
  can_edit boolean,
  can_assign_owner boolean,
  can_archive boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if p_status is null or p_status not in ('active', 'archived', 'all')
    or p_limit is null or p_limit not between 1 and 200
  then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    client.id,
    client.name,
    client.status::text,
    case when owner_membership.id is null then null
      else nullif(pg_catalog.btrim(owner_profile.display_name), '') end,
    client.primary_account_owner_membership_id is not null,
    advertiser.id is not null,
    advertiser.status::text,
    client.created_at,
    client.updated_at,
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator')
      and client.status = 'active'
  from public.clients as client
  left join public.organization_memberships as owner_membership
    on owner_membership.organization_id = client.organization_id
    and owner_membership.id = client.primary_account_owner_membership_id
  left join public.profiles as owner_profile
    on owner_profile.id = owner_membership.user_id
  left join public.advertisers as advertiser
    on advertiser.organization_id = client.organization_id
    and advertiser.id = client.id
  where client.organization_id = p_org_id
    and (p_status = 'all' or client.status::text = p_status)
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id = v_actor.actor_membership_id
      )
    )
  order by client.normalized_name, client.id
  limit p_limit;
end
$$;

create function public.get_client_account_owner_options(p_org_id uuid)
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
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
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
    and membership.role in (
      'owner', 'administrator', 'sales_manager', 'salesperson'
    )
    and nullif(pg_catalog.btrim(profile.display_name), '') is not null
  order by pg_catalog.lower(profile.display_name), membership.id;
end
$$;

create function public.create_client(
  p_org_id uuid,
  p_operation_id uuid,
  p_name text,
  p_primary_account_owner_membership_id uuid default null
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
  v_name text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_client_id uuid;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_name := public.canonical_client_name(p_name);
  if not public.client_account_owner_permitted(
    p_org_id, p_primary_account_owner_membership_id
  ) then
    raise exception using errcode = '22023', message = 'CLIENT_ACCOUNT_OWNER_INVALID';
  end if;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-command.v1', 'create_client', v_name,
      p_primary_account_owner_membership_id
    )
  );
  v_snapshot := public.claim_client_operation(
    p_org_id, p_operation_id, 'create_client', v_fingerprint
  );
  if v_snapshot is not null then
    return query select * from public.client_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  if exists (
    select 1 from public.clients as client
    where client.organization_id = p_org_id
      and client.normalized_name = pg_catalog.lower(v_name)
  ) then
    raise exception using errcode = '23505', message = 'CLIENT_NAME_CONFLICT';
  end if;
  insert into public.clients(
    organization_id, name, normalized_name,
    primary_account_owner_membership_id
  ) values (
    p_org_id, v_name, pg_catalog.lower(v_name),
    p_primary_account_owner_membership_id
  ) returning id into v_client_id;
  v_snapshot := public.finish_client_operation(
    p_org_id, p_operation_id, 'create_client', v_fingerprint,
    v_client_id, v_actor.actor_membership_id, 'created', null,
    pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
      'name', v_name, 'status', 'active',
      'primary_account_owner_membership_id',
        p_primary_account_owner_membership_id
    ))
  );
  return query select * from public.client_result_from_snapshot(v_snapshot, false);
exception
  when unique_violation then
    raise exception using errcode = '23505', message = 'CLIENT_NAME_CONFLICT';
end
$$;

create function public.update_client_identity(
  p_org_id uuid,
  p_client_id uuid,
  p_operation_id uuid,
  p_name text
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
  v_name text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  v_name := public.canonical_client_name(p_name);
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-command.v1', 'update_client_identity', p_client_id, v_name
    )
  );
  v_snapshot := public.claim_client_operation(
    p_org_id, p_operation_id, 'update_client_identity', v_fingerprint
  );
  if v_snapshot is not null then
    return query select * from public.client_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  -- Linked identity writers share Advertiser -> Client lock order with the
  -- compatibility command, preventing rename deadlocks and last-write drift.
  perform 1
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and advertiser.id = p_client_id
  for update;
  select client.* into v_client
  from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using errcode = '22023', message = 'CLIENT_NOT_FOUND';
  end if;
  if v_client.name = v_name then
    raise exception using errcode = '55000', message = 'CLIENT_NO_CHANGE';
  end if;
  if exists (
    select 1 from public.clients as client
    where client.organization_id = p_org_id
      and client.normalized_name = pg_catalog.lower(v_name)
      and client.id <> p_client_id
  ) then
    raise exception using errcode = '23505', message = 'CLIENT_NAME_CONFLICT';
  end if;

  perform pg_catalog.set_config('atlas.client_identity_command', p_client_id::text, true);
  update public.clients as client
  set name = v_name, normalized_name = pg_catalog.lower(v_name)
  where client.organization_id = p_org_id and client.id = p_client_id;
  update public.advertisers as advertiser
  set name = v_name, normalized_name = pg_catalog.lower(v_name)
  where advertiser.organization_id = p_org_id and advertiser.id = p_client_id;

  v_snapshot := public.finish_client_operation(
    p_org_id, p_operation_id, 'update_client_identity', v_fingerprint,
    p_client_id, v_actor.actor_membership_id, 'identity_updated',
    pg_catalog.jsonb_build_object('name', v_client.name),
    pg_catalog.jsonb_build_object('name', v_name)
  );
  return query select * from public.client_result_from_snapshot(v_snapshot, false);
exception
  when unique_violation then
    raise exception using errcode = '23505', message = 'CLIENT_NAME_CONFLICT';
end
$$;

create function public.set_client_account_owner(
  p_org_id uuid,
  p_client_id uuid,
  p_operation_id uuid,
  p_primary_account_owner_membership_id uuid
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
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  if not public.client_account_owner_permitted(
    p_org_id, p_primary_account_owner_membership_id
  ) then
    raise exception using errcode = '22023', message = 'CLIENT_ACCOUNT_OWNER_INVALID';
  end if;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-command.v1', 'set_client_account_owner', p_client_id,
      p_primary_account_owner_membership_id
    )
  );
  v_snapshot := public.claim_client_operation(
    p_org_id, p_operation_id, 'set_client_account_owner', v_fingerprint
  );
  if v_snapshot is not null then
    return query select * from public.client_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client
  from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using errcode = '22023', message = 'CLIENT_NOT_FOUND';
  end if;
  if v_client.primary_account_owner_membership_id
      is not distinct from p_primary_account_owner_membership_id
  then
    raise exception using errcode = '55000', message = 'CLIENT_NO_CHANGE';
  end if;
  update public.clients as client
  set primary_account_owner_membership_id = p_primary_account_owner_membership_id
  where client.organization_id = p_org_id and client.id = p_client_id;
  v_snapshot := public.finish_client_operation(
    p_org_id, p_operation_id, 'set_client_account_owner', v_fingerprint,
    p_client_id, v_actor.actor_membership_id, 'account_owner_changed',
    pg_catalog.jsonb_build_object(
      'primary_account_owner_membership_id',
      v_client.primary_account_owner_membership_id
    ),
    pg_catalog.jsonb_build_object(
      'primary_account_owner_membership_id',
      p_primary_account_owner_membership_id
    )
  );
  return query select * from public.client_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.set_client_lifecycle_status(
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
    return query select * from public.client_result_from_snapshot(v_snapshot, true);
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
  -- G2 adds its authoritative active-service blocker at this point before the
  -- state update; the command shape and evidence do not need redesign.
  update public.clients as client set status = p_target_status
  where client.organization_id = p_org_id and client.id = p_client_id;
  v_snapshot := public.finish_client_operation(
    p_org_id, p_operation_id, p_operation_type, v_fingerprint,
    p_client_id, v_actor.actor_membership_id, v_event_type,
    pg_catalog.jsonb_build_object('status', v_client.status),
    pg_catalog.jsonb_build_object('status', p_target_status)
  );
  return query select * from public.client_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.archive_client(
  p_org_id uuid, p_client_id uuid, p_operation_id uuid
)
returns table(
  client_id uuid, name text, status text,
  primary_account_owner_membership_id uuid,
  updated_at timestamptz, replayed boolean
)
language sql security definer set search_path = ''
as $$
  select * from public.set_client_lifecycle_status(
    p_org_id, p_client_id, p_operation_id,
    'archive_client', 'archived'
  )
$$;

create function public.restore_client(
  p_org_id uuid, p_client_id uuid, p_operation_id uuid
)
returns table(
  client_id uuid, name text, status text,
  primary_account_owner_membership_id uuid,
  updated_at timestamptz, replayed boolean
)
language sql security definer set search_path = ''
as $$
  select * from public.set_client_lifecycle_status(
    p_org_id, p_client_id, p_operation_id,
    'restore_client', 'active'
  )
$$;

alter function public.resolve_client_actor_context(uuid) owner to postgres;
alter function public.canonical_client_name(text) owner to postgres;
alter function public.client_request_fingerprint(jsonb) owner to postgres;
alter function public.client_account_owner_permitted(uuid, uuid) owner to postgres;
alter function public.client_result_snapshot(uuid, uuid) owner to postgres;
alter function public.client_result_from_snapshot(jsonb, boolean) owner to postgres;
alter function public.claim_client_operation(uuid, uuid, text, text) owner to postgres;
alter function public.finish_client_operation(uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb) owner to postgres;
alter function public.set_client_lifecycle_status(uuid, uuid, uuid, text, public.record_status) owner to postgres;

revoke all on function
  public.resolve_client_actor_context(uuid),
  public.canonical_client_name(text),
  public.client_request_fingerprint(jsonb),
  public.client_account_owner_permitted(uuid, uuid),
  public.client_result_snapshot(uuid, uuid),
  public.client_result_from_snapshot(jsonb, boolean),
  public.claim_client_operation(uuid, uuid, text, text),
  public.finish_client_operation(uuid, uuid, text, text, uuid, uuid, text, jsonb, jsonb),
  public.set_client_lifecycle_status(uuid, uuid, uuid, text, public.record_status)
from public, anon, authenticated, service_role;

revoke all on function
  public.get_clients(uuid, text, integer),
  public.get_client_account_owner_options(uuid),
  public.create_client(uuid, uuid, text, uuid),
  public.update_client_identity(uuid, uuid, uuid, text),
  public.set_client_account_owner(uuid, uuid, uuid, uuid),
  public.archive_client(uuid, uuid, uuid),
  public.restore_client(uuid, uuid, uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_clients(uuid, text, integer),
  public.get_client_account_owner_options(uuid),
  public.create_client(uuid, uuid, text, uuid),
  public.update_client_identity(uuid, uuid, uuid, text),
  public.set_client_account_owner(uuid, uuid, uuid, uuid),
  public.archive_client(uuid, uuid, uuid),
  public.restore_client(uuid, uuid, uuid)
to authenticated;

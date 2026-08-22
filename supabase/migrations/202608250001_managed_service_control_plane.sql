-- Managed Service Control Plane V1. Provider authority is explicit, individually
-- delegated, scope-bounded, and never represented by an active client Membership.

create type public.managed_service_scope as enum (
  'client_core',
  'sales',
  'service_delivery',
  'client_requests',
  'reporting',
  'financial_read'
);

create type public.managed_service_relationship_status as enum (
  'active', 'revoked'
);

create type public.managed_service_assignment_status as enum (
  'active', 'revoked'
);

create function public.canonical_managed_service_scopes(
  p_scopes public.managed_service_scope[]
)
returns public.managed_service_scope[]
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_scopes public.managed_service_scope[];
begin
  if p_scopes is null
    or pg_catalog.cardinality(p_scopes) not between 1 and 6
    or pg_catalog.array_position(p_scopes, null) is not null
  then
    raise exception using
      errcode = '22023', message = 'MANAGED_SERVICE_INVALID_INPUT';
  end if;

  select pg_catalog.array_agg(scope order by scope::text)
  into v_scopes
  from (
    select distinct requested.scope
    from pg_catalog.unnest(p_scopes) as requested(scope)
  ) as canonical;

  return v_scopes;
end
$$;

create function public.managed_service_role_permitted(
  p_provider_role public.organization_role,
  p_effective_role public.organization_role
)
returns boolean
language sql
immutable
security definer
set search_path = ''
as $$
  select case p_provider_role
    when 'owner' then p_effective_role in (
      'administrator', 'sales_manager', 'salesperson', 'designer', 'finance'
    )
    when 'administrator' then p_effective_role in (
      'administrator', 'sales_manager', 'salesperson', 'designer', 'finance'
    )
    when 'sales_manager' then p_effective_role in (
      'sales_manager', 'salesperson'
    )
    when 'salesperson' then p_effective_role = 'salesperson'
    when 'designer' then p_effective_role = 'designer'
    when 'finance' then p_effective_role = 'finance'
    else false
  end
$$;

create function public.managed_service_opaque_key(
  p_domain text,
  p_user_id uuid,
  p_entity_id uuid,
  p_related_id uuid default null
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select 'msp1_' || pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'atlas.managed-service-control-plane.v1',
          p_domain,
          p_user_id::text,
          p_entity_id::text,
          p_related_id::text
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$$;

create function public.managed_service_request_fingerprint(p_request jsonb)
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

alter function public.canonical_managed_service_scopes(public.managed_service_scope[])
  owner to postgres;
alter function public.managed_service_role_permitted(
  public.organization_role, public.organization_role
) owner to postgres;
alter function public.managed_service_opaque_key(text, uuid, uuid, uuid)
  owner to postgres;
alter function public.managed_service_request_fingerprint(jsonb)
  owner to postgres;

revoke all on function
  public.canonical_managed_service_scopes(public.managed_service_scope[]),
  public.managed_service_role_permitted(
    public.organization_role, public.organization_role
  ),
  public.managed_service_opaque_key(text, uuid, uuid, uuid),
  public.managed_service_request_fingerprint(jsonb)
from public, anon, authenticated, service_role;

create unique index organization_memberships_managed_lineage_idx
  on public.organization_memberships(organization_id, id, user_id);

create table public.managed_service_relationships (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  provider_organization_id uuid not null
    references public.organizations(id),
  client_organization_id uuid not null
    references public.organizations(id),
  scopes public.managed_service_scope[] not null,
  status public.managed_service_relationship_status not null default 'active',
  version bigint not null default 1 check (version > 0),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  revoked_at timestamptz,
  constraint managed_service_relationships_distinct_orgs_check check (
    provider_organization_id <> client_organization_id
  ),
  constraint managed_service_relationships_scopes_check check (
    scopes = public.canonical_managed_service_scopes(scopes)
  ),
  constraint managed_service_relationships_status_check check (
    (status = 'active' and revoked_at is null)
    or (status = 'revoked' and revoked_at is not null)
  ),
  constraint managed_service_relationships_lineage_key unique (
    id, provider_organization_id, client_organization_id
  )
);

create table public.managed_service_operator_assignments (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  relationship_id uuid not null,
  provider_organization_id uuid not null,
  client_organization_id uuid not null,
  operator_user_id uuid not null references auth.users(id),
  provider_membership_id uuid not null,
  execution_membership_id uuid not null,
  effective_role public.organization_role not null,
  scopes public.managed_service_scope[] not null,
  status public.managed_service_assignment_status not null default 'active',
  version bigint not null default 1 check (version > 0),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  revoked_at timestamptz,
  constraint managed_service_assignments_relationship_fk
    foreign key (
      relationship_id, provider_organization_id, client_organization_id
    ) references public.managed_service_relationships(
      id, provider_organization_id, client_organization_id
    ),
  constraint managed_service_assignments_provider_membership_fk
    foreign key (
      provider_organization_id, provider_membership_id, operator_user_id
    ) references public.organization_memberships(
      organization_id, id, user_id
    ),
  constraint managed_service_assignments_execution_membership_fk
    foreign key (
      client_organization_id, execution_membership_id, operator_user_id
    ) references public.organization_memberships(
      organization_id, id, user_id
    ),
  constraint managed_service_assignments_effective_role_check check (
    effective_role in (
      'administrator', 'sales_manager', 'salesperson', 'designer', 'finance'
    )
  ),
  constraint managed_service_assignments_scopes_check check (
    scopes = public.canonical_managed_service_scopes(scopes)
  ),
  constraint managed_service_assignments_status_check check (
    (status = 'active' and revoked_at is null)
    or (status = 'revoked' and revoked_at is not null)
  ),
  constraint managed_service_assignments_relationship_operator_key unique (
    relationship_id, operator_user_id
  ),
  constraint managed_service_assignments_lineage_key unique (
    id, relationship_id, provider_organization_id, client_organization_id
  )
);

alter table public.profiles
  add column active_managed_service_assignment_id uuid,
  add constraint profiles_active_managed_service_assignment_fk
    foreign key (active_managed_service_assignment_id)
    references public.managed_service_operator_assignments(id);

comment on column public.profiles.active_managed_service_assignment_id is
  'Private lineage marker for a provider-mediated selected client context. Null means ordinary direct Organization selection.';

create table public.managed_service_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  event_kind text not null,
  actor_user_id uuid references auth.users(id),
  provider_organization_id uuid not null references public.organizations(id),
  client_organization_id uuid not null references public.organizations(id),
  relationship_id uuid not null,
  assignment_id uuid,
  scope public.managed_service_scope,
  action text not null,
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint managed_service_events_relationship_fk
    foreign key (
      relationship_id, provider_organization_id, client_organization_id
    ) references public.managed_service_relationships(
      id, provider_organization_id, client_organization_id
    ),
  constraint managed_service_events_assignment_fk
    foreign key (
      assignment_id, relationship_id,
      provider_organization_id, client_organization_id
    ) references public.managed_service_operator_assignments(
      id, relationship_id, provider_organization_id, client_organization_id
    ),
  constraint managed_service_events_kind_check check (
    event_kind in ('control', 'delegated_mutation')
  ),
  constraint managed_service_events_action_check check (
    action ~ '^[a-z][a-z0-9_]{0,127}$'
  ),
  constraint managed_service_events_delegated_lineage_check check (
    event_kind <> 'delegated_mutation'
    or (
      actor_user_id is not null
      and assignment_id is not null
      and scope is not null
    )
  )
);

create table public.managed_service_control_operations (
  operation_id uuid primary key,
  actor_user_id uuid references auth.users(id),
  relationship_id uuid not null references public.managed_service_relationships(id),
  assignment_id uuid references public.managed_service_operator_assignments(id),
  command_type text not null,
  request_fingerprint_sha256_checksum text not null,
  event_id uuid not null unique references public.managed_service_events(id),
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint managed_service_control_operations_command_check check (
    command_type in (
      'provision_relationship', 'assign_operator',
      'revoke_operator', 'revoke_relationship'
    )
  ),
  constraint managed_service_control_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint managed_service_control_operations_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  )
);

create index managed_service_relationships_provider_status_idx
  on public.managed_service_relationships(
    provider_organization_id, status, client_organization_id, id
  );
create unique index managed_service_relationships_one_active_pair_idx
  on public.managed_service_relationships(
    provider_organization_id, client_organization_id
  ) where status = 'active';
create index managed_service_relationships_client_status_idx
  on public.managed_service_relationships(
    client_organization_id, status, provider_organization_id, id
  );
create index managed_service_assignments_operator_status_idx
  on public.managed_service_operator_assignments(
    operator_user_id, status, relationship_id, id
  );
create index managed_service_assignments_relationship_status_idx
  on public.managed_service_operator_assignments(
    relationship_id, status, operator_user_id, id
  );
create index managed_service_events_relationship_chronology_idx
  on public.managed_service_events(relationship_id, occurred_at, id);
create index managed_service_events_assignment_chronology_idx
  on public.managed_service_events(assignment_id, occurred_at, id)
  where assignment_id is not null;

alter table public.managed_service_relationships owner to postgres;
alter table public.managed_service_operator_assignments owner to postgres;
alter table public.managed_service_events owner to postgres;
alter table public.managed_service_control_operations owner to postgres;

alter table public.managed_service_relationships enable row level security;
alter table public.managed_service_operator_assignments enable row level security;
alter table public.managed_service_events enable row level security;
alter table public.managed_service_control_operations enable row level security;

revoke all on table
  public.managed_service_relationships,
  public.managed_service_operator_assignments,
  public.managed_service_events,
  public.managed_service_control_operations
from public, anon, authenticated, service_role;

comment on table public.managed_service_relationships is
  'Private immutable-lineage provider-to-client authority. Revocation is terminal.';
comment on table public.managed_service_operator_assignments is
  'Private individual delegated authority backed only by an archived client execution Membership.';
comment on table public.managed_service_events is
  'Immutable provider, client, relationship, assignment, scope, action, actor, and timestamp evidence.';
comment on table public.managed_service_control_operations is
  'Immutable exact-replay evidence for Managed Service control-plane commands.';

create function public.guard_managed_service_relationship_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception using
      errcode = '55000', message = 'MANAGED_SERVICE_RELATIONSHIP_IMMUTABLE';
  end if;
  if new.id is distinct from old.id
    or new.provider_organization_id is distinct from old.provider_organization_id
    or new.client_organization_id is distinct from old.client_organization_id
    or new.scopes is distinct from old.scopes
    or new.created_at is distinct from old.created_at
    or old.status <> 'active'
    or new.version <> old.version + 1
    or not (
      (
        new.status = 'active'
        and new.revoked_at is null
        and old.revoked_at is null
      )
      or (
        new.status = 'revoked'
        and new.revoked_at is not null
        and old.revoked_at is null
      )
    )
  then
    raise exception using
      errcode = '55000', message = 'MANAGED_SERVICE_RELATIONSHIP_IMMUTABLE';
  end if;
  return new;
end
$$;

create function public.guard_managed_service_assignment_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception using
      errcode = '55000', message = 'MANAGED_SERVICE_ASSIGNMENT_IMMUTABLE';
  end if;
  if new.id is distinct from old.id
    or new.relationship_id is distinct from old.relationship_id
    or new.provider_organization_id is distinct from old.provider_organization_id
    or new.client_organization_id is distinct from old.client_organization_id
    or new.operator_user_id is distinct from old.operator_user_id
    or new.provider_membership_id is distinct from old.provider_membership_id
    or new.execution_membership_id is distinct from old.execution_membership_id
    or new.effective_role is distinct from old.effective_role
    or new.scopes is distinct from old.scopes
    or new.created_at is distinct from old.created_at
    or old.status <> 'active'
    or new.status <> 'revoked'
    or new.version <> old.version + 1
    or new.revoked_at is null
  then
    raise exception using
      errcode = '55000', message = 'MANAGED_SERVICE_ASSIGNMENT_IMMUTABLE';
  end if;
  return new;
end
$$;

create function public.reject_managed_service_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000', message = 'MANAGED_SERVICE_EVIDENCE_IMMUTABLE';
end
$$;

create function public.guard_profile_managed_service_marker()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.active_managed_service_assignment_id
      is distinct from old.active_managed_service_assignment_id
    and current_user <> 'postgres'
  then
    raise exception using
      errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  return new;
end
$$;

alter function public.guard_managed_service_relationship_mutation()
  owner to postgres;
alter function public.guard_managed_service_assignment_mutation()
  owner to postgres;
alter function public.reject_managed_service_evidence_mutation()
  owner to postgres;
alter function public.guard_profile_managed_service_marker()
  owner to postgres;

revoke all on function
  public.guard_managed_service_relationship_mutation(),
  public.guard_managed_service_assignment_mutation(),
  public.reject_managed_service_evidence_mutation(),
  public.guard_profile_managed_service_marker()
from public, anon, authenticated, service_role;

create trigger managed_service_relationships_guard_mutation
before update or delete on public.managed_service_relationships
for each row execute function public.guard_managed_service_relationship_mutation();
create trigger managed_service_assignments_guard_mutation
before update or delete on public.managed_service_operator_assignments
for each row execute function public.guard_managed_service_assignment_mutation();
create trigger managed_service_events_reject_mutation
before update or delete on public.managed_service_events
for each row execute function public.reject_managed_service_evidence_mutation();
create trigger managed_service_operations_reject_mutation
before update or delete on public.managed_service_control_operations
for each row execute function public.reject_managed_service_evidence_mutation();
create trigger profiles_guard_managed_service_marker
before update of active_managed_service_assignment_id on public.profiles
for each row execute function public.guard_profile_managed_service_marker();

create function public.resolve_direct_managed_service_admin_context()
returns table(
  actor_user_id uuid,
  organization_id uuid,
  membership_id uuid,
  membership_role public.organization_role
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  return query
  select profile.id, organization.id, membership.id, membership.role
  from public.profiles as profile
  join public.organizations as organization
    on organization.id = profile.active_organization_id
    and organization.status = 'active'
  join public.organization_memberships as membership
    on membership.organization_id = organization.id
    and membership.user_id = profile.id
    and membership.status = 'active'
    and membership.role in ('owner', 'administrator')
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_managed_service_assignment_id is null;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.resolve_active_managed_service_context(
  p_org_id uuid,
  p_required_scope public.managed_service_scope default null
)
returns table(
  actor_user_id uuid,
  execution_membership_id uuid,
  effective_role public.organization_role,
  provider_organization_id uuid,
  client_organization_id uuid,
  relationship_id uuid,
  assignment_id uuid,
  assignment_scopes public.managed_service_scope[]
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
    execution_membership.id as execution_membership_id,
    assignment.effective_role as effective_role,
    relationship.provider_organization_id as provider_organization_id,
    relationship.client_organization_id as client_organization_id,
    relationship.id as relationship_id,
    assignment.id as assignment_id,
    assignment.scopes as assignment_scopes
  into v_context
  from public.profiles as profile
  join public.managed_service_operator_assignments as assignment
    on assignment.id = profile.active_managed_service_assignment_id
    and assignment.operator_user_id = profile.id
    and assignment.status = 'active'
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.provider_organization_id = assignment.provider_organization_id
    and relationship.client_organization_id = assignment.client_organization_id
    and relationship.status = 'active'
  join public.organizations as provider
    on provider.id = relationship.provider_organization_id
    and provider.status = 'active'
  join public.organizations as client
    on client.id = relationship.client_organization_id
    and client.status = 'active'
  join public.organization_memberships as provider_membership
    on provider_membership.id = assignment.provider_membership_id
    and provider_membership.organization_id = relationship.provider_organization_id
    and provider_membership.user_id = profile.id
    and provider_membership.status = 'active'
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = relationship.client_organization_id
    and execution_membership.user_id = profile.id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_organization_id = relationship.client_organization_id
    and relationship.client_organization_id = p_org_id
    and assignment.scopes <@ relationship.scopes
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
    and (
      p_required_scope is null
      or p_required_scope = any(assignment.scopes)
    )
  for share of assignment, relationship, provider, client,
    provider_membership, execution_membership, profile;

  if v_context.assignment_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  perform pg_catalog.set_config(
    'atlas.managed_service_assignment_id',
    v_context.assignment_id::text,
    true
  );
  perform pg_catalog.set_config(
    'atlas.managed_service_scope',
    p_required_scope::text,
    true
  );
  return query select
    v_context.actor_user_id::uuid,
    v_context.execution_membership_id::uuid,
    v_context.effective_role::public.organization_role,
    v_context.provider_organization_id::uuid,
    v_context.client_organization_id::uuid,
    v_context.relationship_id::uuid,
    v_context.assignment_id::uuid,
    v_context.assignment_scopes::public.managed_service_scope[];
end
$$;

alter function public.resolve_direct_managed_service_admin_context()
  owner to postgres;
alter function public.resolve_active_managed_service_context(
  uuid, public.managed_service_scope
) owner to postgres;
revoke all on function
  public.resolve_direct_managed_service_admin_context(),
  public.resolve_active_managed_service_context(
    uuid, public.managed_service_scope
  )
from public, anon, authenticated, service_role;

create function public.provision_managed_service_relationship(
  p_provider_organization_id uuid,
  p_client_organization_id uuid,
  p_scopes public.managed_service_scope[],
  p_operation_id uuid
)
returns table(
  relationship_key text,
  relationship_status public.managed_service_relationship_status,
  relationship_version bigint
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_scopes public.managed_service_scope[];
  v_fingerprint text;
  v_existing public.managed_service_control_operations;
  v_relationship public.managed_service_relationships;
  v_event_id uuid;
  v_snapshot jsonb;
begin
  if auth.role() <> 'service_role'
    or p_provider_organization_id is null
    or p_client_organization_id is null
    or p_provider_organization_id = p_client_organization_id
    or p_operation_id is null
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_scopes := public.canonical_managed_service_scopes(p_scopes);
  v_fingerprint := public.managed_service_request_fingerprint(
    pg_catalog.jsonb_build_object(
      'command', 'provision_relationship',
      'provider', p_provider_organization_id,
      'client', p_client_organization_id,
      'scopes', v_scopes
    )
  );

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing
  from public.managed_service_control_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing.command_type <> 'provision_relationship'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using
        errcode = '23505', message = 'MANAGED_SERVICE_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing.result_snapshot->>'relationship_key',
      (v_existing.result_snapshot->>'relationship_status')
        ::public.managed_service_relationship_status,
      (v_existing.result_snapshot->>'relationship_version')::bigint;
    return;
  end if;

  perform 1
  from public.organizations as organization
  where organization.id in (
    p_provider_organization_id, p_client_organization_id
  )
    and organization.status = 'active'
  order by organization.id
  for update;
  if (select pg_catalog.count(*)
      from public.organizations as organization
      where organization.id in (
        p_provider_organization_id, p_client_organization_id
      ) and organization.status = 'active') <> 2
  then
    raise exception using
      errcode = '42501', message = 'MANAGED_SERVICE_INVALID_TARGET';
  end if;

  if exists (
    select 1 from public.managed_service_relationships as relationship
    where relationship.provider_organization_id = p_provider_organization_id
      and relationship.client_organization_id = p_client_organization_id
      and relationship.status = 'active'
  ) then
    raise exception using
      errcode = '23505', message = 'MANAGED_SERVICE_RELATIONSHIP_EXISTS';
  end if;

  insert into public.managed_service_relationships(
    provider_organization_id, client_organization_id, scopes
  ) values (
    p_provider_organization_id, p_client_organization_id, v_scopes
  ) returning * into v_relationship;

  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, action
  ) values (
    'control', auth.uid(), p_provider_organization_id,
    p_client_organization_id, v_relationship.id, 'relationship_provisioned'
  ) returning id into v_event_id;

  v_snapshot := pg_catalog.jsonb_build_object(
    'relationship_key', public.managed_service_opaque_key(
      'platform-relationship', null, v_relationship.id, null
    ),
    'relationship_status', v_relationship.status,
    'relationship_version', v_relationship.version
  );
  insert into public.managed_service_control_operations(
    operation_id, actor_user_id, relationship_id, command_type,
    request_fingerprint_sha256_checksum, event_id, result_snapshot
  ) values (
    p_operation_id, auth.uid(), v_relationship.id, 'provision_relationship',
    v_fingerprint, v_event_id, v_snapshot
  );

  return query select
    v_snapshot->>'relationship_key',
    (v_snapshot->>'relationship_status')
      ::public.managed_service_relationship_status,
    (v_snapshot->>'relationship_version')::bigint;
end
$$;

alter function public.provision_managed_service_relationship(
  uuid, uuid, public.managed_service_scope[], uuid
) owner to postgres;
revoke all on function public.provision_managed_service_relationship(
  uuid, uuid, public.managed_service_scope[], uuid
) from public, anon, authenticated;
grant execute on function public.provision_managed_service_relationship(
  uuid, uuid, public.managed_service_scope[], uuid
) to service_role;

create or replace function public.get_my_organization_choices()
returns table(
  organization_key text,
  organization_name text,
  membership_role public.organization_role
)
language sql
stable
security definer
set search_path = ''
as $$
  select choice.organization_key, choice.organization_name,
    choice.membership_role
  from (
    select
      public.organization_choice_key(membership.user_id, organization.id)
        as organization_key,
      organization.name as organization_name,
      membership.role as membership_role
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    left join public.profiles as profile
      on profile.id = membership.user_id
    where membership.user_id = auth.uid()
      and membership.status = 'active'
      and auth.uid() is not null
      and (profile.id is null or profile.status = 'active')

    union all

    select
      public.managed_service_opaque_key(
        'assignment-selection', assignment.operator_user_id,
        assignment.id, assignment.relationship_id
      ),
      client.name,
      assignment.effective_role
    from public.managed_service_operator_assignments as assignment
    join public.managed_service_relationships as relationship
      on relationship.id = assignment.relationship_id
      and relationship.status = 'active'
    join public.organizations as provider
      on provider.id = relationship.provider_organization_id
      and provider.status = 'active'
    join public.organizations as client
      on client.id = relationship.client_organization_id
      and client.status = 'active'
    join public.organization_memberships as provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = relationship.provider_organization_id
      and provider_membership.user_id = assignment.operator_user_id
      and provider_membership.status = 'active'
    join public.organization_memberships as execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = relationship.client_organization_id
      and execution_membership.user_id = assignment.operator_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    join public.profiles as profile
      on profile.id = assignment.operator_user_id
      and profile.status = 'active'
    where assignment.operator_user_id = auth.uid()
      and assignment.status = 'active'
      and assignment.scopes <@ relationship.scopes
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role
      )
  ) as choice
  order by pg_catalog.lower(choice.organization_name), choice.organization_key
$$;

create or replace function public.get_current_membership_context()
returns table(
  membership_id uuid,
  organization_id uuid,
  organization_name text,
  membership_role public.organization_role,
  membership_status public.record_status
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    membership.id,
    organization.id,
    organization.name,
    membership.role,
    membership.status
  from public.profiles as profile
  join public.organizations as organization
    on organization.id = profile.active_organization_id
    and organization.status = 'active'
  join public.organization_memberships as membership
    on membership.organization_id = organization.id
    and membership.user_id = profile.id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager',
      'salesperson', 'designer', 'finance'
    )
  where profile.id = auth.uid()
    and profile.status = 'active'
    and profile.active_managed_service_assignment_id is null
    and auth.uid() is not null

  union all

  select
    execution_membership.id,
    client.id,
    client.name,
    assignment.effective_role,
    'active'::public.record_status
  from public.profiles as profile
  join public.managed_service_operator_assignments as assignment
    on assignment.id = profile.active_managed_service_assignment_id
    and assignment.operator_user_id = profile.id
    and assignment.status = 'active'
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.status = 'active'
  join public.organizations as provider
    on provider.id = relationship.provider_organization_id
    and provider.status = 'active'
  join public.organizations as client
    on client.id = relationship.client_organization_id
    and client.status = 'active'
    and client.id = profile.active_organization_id
  join public.organization_memberships as provider_membership
    on provider_membership.id = assignment.provider_membership_id
    and provider_membership.organization_id = relationship.provider_organization_id
    and provider_membership.user_id = profile.id
    and provider_membership.status = 'active'
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = relationship.client_organization_id
    and execution_membership.user_id = profile.id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  where profile.id = auth.uid()
    and profile.status = 'active'
    and assignment.scopes <@ relationship.scopes
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
    and auth.uid() is not null
$$;

create or replace function public.set_active_organization_by_key(
  p_organization_key text
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_membership_id uuid;
  v_organization_id uuid;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_organization_key is null
    or p_organization_key !~ '^org1_[0-9a-f]{64}$'
  then
    raise exception using
      errcode = '22023', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  insert into public.profiles(
    id, display_name, normalized_email, active_organization_id
  )
  select
    actor.id,
    pg_catalog.left(
      case
        when pg_catalog.btrim(actor.raw_user_meta_data->>'display_name') <> ''
          then pg_catalog.btrim(actor.raw_user_meta_data->>'display_name')
        else pg_catalog.split_part(actor.email, '@', 1)
      end,
      160
    ),
    pg_catalog.lower(actor.email),
    null
  from auth.users as actor
  where actor.id = v_user_id
  on conflict (id) do nothing;

  perform 1 from public.profiles as profile
  where profile.id = v_user_id and profile.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  select membership.id, organization.id
  into v_membership_id, v_organization_id
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  where membership.user_id = v_user_id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager',
      'salesperson', 'designer', 'finance'
    )
    and public.organization_choice_key(v_user_id, organization.id)
      = p_organization_key
  limit 1;
  if v_membership_id is null or v_organization_id is null then
    raise exception using
      errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  perform 1 from public.organizations as organization
  where organization.id = v_organization_id
    and organization.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  perform 1 from public.organization_memberships as membership
  where membership.id = v_membership_id
    and membership.organization_id = v_organization_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager',
      'salesperson', 'designer', 'finance'
    )
  for update;
  if not found then
    raise exception using
      errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  update public.profiles
  set active_organization_id = v_organization_id,
      active_managed_service_assignment_id = null,
      updated_at = pg_catalog.now()
  where id = v_user_id and status = 'active';
  return true;
end
$$;

create function public.set_active_managed_organization_by_key(
  p_assignment_key text
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_provider_organization_id uuid;
  v_provider_membership_id uuid;
  v_assignment public.managed_service_operator_assignments;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_assignment_key is null
    or p_assignment_key !~ '^msp1_[0-9a-f]{64}$'
  then
    raise exception using
      errcode = '22023', message = 'INVALID_ACTIVE_ORGANIZATION';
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
      errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  select assignment.* into v_assignment
  from public.managed_service_operator_assignments as assignment
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.provider_organization_id = v_provider_organization_id
    and relationship.client_organization_id = assignment.client_organization_id
    and relationship.status = 'active'
  join public.organizations as client
    on client.id = relationship.client_organization_id
    and client.status = 'active'
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = relationship.client_organization_id
    and execution_membership.user_id = v_user_id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  join public.organization_memberships as provider_membership
    on provider_membership.id = assignment.provider_membership_id
    and provider_membership.id = v_provider_membership_id
    and provider_membership.organization_id = relationship.provider_organization_id
    and provider_membership.user_id = v_user_id
    and provider_membership.status = 'active'
  where assignment.operator_user_id = v_user_id
    and assignment.status = 'active'
    and assignment.scopes <@ relationship.scopes
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
    and public.managed_service_opaque_key(
      'assignment-selection', v_user_id,
      assignment.id, assignment.relationship_id
    ) = p_assignment_key
  for update of assignment, relationship, client,
    execution_membership, provider_membership;
  if not found then
    raise exception using
      errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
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
      errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;
  return true;
end
$$;

create function public.return_to_managed_service_provider()
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_provider_organization_id uuid;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select relationship.provider_organization_id
  into v_provider_organization_id
  from public.profiles as profile
  join public.managed_service_operator_assignments as assignment
    on assignment.id = profile.active_managed_service_assignment_id
    and assignment.operator_user_id = profile.id
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
  join public.organizations as provider
    on provider.id = relationship.provider_organization_id
    and provider.status = 'active'
  join public.organization_memberships as membership
    on membership.id = assignment.provider_membership_id
    and membership.organization_id = provider.id
    and membership.user_id = profile.id
    and membership.status = 'active'
  where profile.id = v_user_id
    and profile.status = 'active'
  for update of profile, provider, membership;
  if not found then
    raise exception using
      errcode = '42501', message = 'INVALID_ACTIVE_ORGANIZATION';
  end if;

  update public.profiles
  set active_organization_id = v_provider_organization_id,
      active_managed_service_assignment_id = null,
      updated_at = pg_catalog.now()
  where id = v_user_id and status = 'active';
  return true;
end
$$;

create function public.get_current_managed_service_context()
returns table(
  provider_name text,
  client_name text,
  effective_role public.organization_role,
  scopes public.managed_service_scope[]
)
language sql
stable
security definer
set search_path = ''
as $$
  select provider.name, client.name, assignment.effective_role,
    assignment.scopes
  from public.profiles as profile
  join public.managed_service_operator_assignments as assignment
    on assignment.id = profile.active_managed_service_assignment_id
    and assignment.operator_user_id = profile.id
    and assignment.status = 'active'
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.status = 'active'
  join public.organizations as provider
    on provider.id = relationship.provider_organization_id
    and provider.status = 'active'
  join public.organizations as client
    on client.id = relationship.client_organization_id
    and client.status = 'active'
    and client.id = profile.active_organization_id
  join public.organization_memberships as provider_membership
    on provider_membership.id = assignment.provider_membership_id
    and provider_membership.organization_id = provider.id
    and provider_membership.user_id = profile.id
    and provider_membership.status = 'active'
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = client.id
    and execution_membership.user_id = profile.id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  where profile.id = auth.uid()
    and profile.status = 'active'
    and assignment.scopes <@ relationship.scopes
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
$$;

alter function public.get_my_organization_choices() owner to postgres;
alter function public.get_current_membership_context() owner to postgres;
alter function public.set_active_organization_by_key(text) owner to postgres;
alter function public.set_active_managed_organization_by_key(text)
  owner to postgres;
alter function public.return_to_managed_service_provider() owner to postgres;
alter function public.get_current_managed_service_context() owner to postgres;

revoke all on function
  public.get_my_organization_choices(),
  public.get_current_membership_context(),
  public.set_active_organization_by_key(text),
  public.set_active_managed_organization_by_key(text),
  public.return_to_managed_service_provider(),
  public.get_current_managed_service_context()
from public, anon, service_role;
grant execute on function
  public.get_my_organization_choices(),
  public.get_current_membership_context(),
  public.set_active_organization_by_key(text),
  public.set_active_managed_organization_by_key(text),
  public.return_to_managed_service_provider(),
  public.get_current_managed_service_context()
to authenticated;

create function public.get_provider_managed_relationships()
returns table(
  relationship_key text,
  client_name text,
  relationship_status public.managed_service_relationship_status,
  scopes public.managed_service_scope[],
  relationship_version bigint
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
  from public.resolve_direct_managed_service_admin_context();
  return query
  select
    public.managed_service_opaque_key(
      'provider-relationship', v_actor.actor_user_id,
      relationship.id, relationship.provider_organization_id
    ),
    client.name,
    relationship.status,
    relationship.scopes,
    relationship.version
  from public.managed_service_relationships as relationship
  join public.organizations as client
    on client.id = relationship.client_organization_id
  where relationship.provider_organization_id = v_actor.organization_id
  order by pg_catalog.lower(client.name), relationship.id;
end
$$;

create function public.get_provider_managed_operator_candidates(
  p_relationship_key text
)
returns table(
  operator_key text,
  operator_name text,
  provider_role public.organization_role
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_relationship public.managed_service_relationships;
begin
  select * into v_actor
  from public.resolve_direct_managed_service_admin_context();
  if p_relationship_key is null
    or p_relationship_key !~ '^msp1_[0-9a-f]{64}$'
  then
    raise exception using errcode = '22023', message = 'MANAGED_SERVICE_INVALID_INPUT';
  end if;
  select relationship.* into v_relationship
  from public.managed_service_relationships as relationship
  where relationship.provider_organization_id = v_actor.organization_id
    and relationship.status = 'active'
    and public.managed_service_opaque_key(
      'provider-relationship', v_actor.actor_user_id,
      relationship.id, relationship.provider_organization_id
    ) = p_relationship_key;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    public.managed_service_opaque_key(
      'provider-operator', v_actor.actor_user_id,
      membership.id, v_relationship.id
    ),
    coalesce(nullif(pg_catalog.btrim(profile.display_name), ''), 'Operator'),
    membership.role
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  where membership.organization_id = v_relationship.provider_organization_id
    and membership.status = 'active'
    and membership.role <> 'advertiser'
    and not exists (
      select 1
      from public.managed_service_operator_assignments as assignment
      where assignment.relationship_id = v_relationship.id
        and assignment.operator_user_id = membership.user_id
    )
    and not exists (
      select 1
      from public.organization_memberships as client_membership
      where client_membership.organization_id = v_relationship.client_organization_id
        and client_membership.user_id = membership.user_id
        and client_membership.status = 'active'
    )
  order by pg_catalog.lower(coalesce(profile.display_name, '')), membership.id;
end
$$;

create function public.get_provider_managed_operator_assignments(
  p_relationship_key text
)
returns table(
  assignment_key text,
  operator_name text,
  effective_role public.organization_role,
  scopes public.managed_service_scope[],
  assignment_status public.managed_service_assignment_status,
  assignment_version bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_relationship public.managed_service_relationships;
begin
  select * into v_actor
  from public.resolve_direct_managed_service_admin_context();
  select relationship.* into v_relationship
  from public.managed_service_relationships as relationship
  where relationship.provider_organization_id = v_actor.organization_id
    and public.managed_service_opaque_key(
      'provider-relationship', v_actor.actor_user_id,
      relationship.id, relationship.provider_organization_id
    ) = p_relationship_key;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    public.managed_service_opaque_key(
      'provider-assignment', v_actor.actor_user_id,
      assignment.id, assignment.relationship_id
    ),
    coalesce(nullif(pg_catalog.btrim(profile.display_name), ''), 'Operator'),
    assignment.effective_role,
    assignment.scopes,
    assignment.status,
    assignment.version
  from public.managed_service_operator_assignments as assignment
  join public.profiles as profile on profile.id = assignment.operator_user_id
  where assignment.relationship_id = v_relationship.id
  order by pg_catalog.lower(coalesce(profile.display_name, '')), assignment.id;
end
$$;

create function public.get_client_managed_relationships()
returns table(
  relationship_key text,
  provider_name text,
  relationship_status public.managed_service_relationship_status,
  scopes public.managed_service_scope[],
  relationship_version bigint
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
  from public.resolve_direct_managed_service_admin_context();
  return query
  select
    public.managed_service_opaque_key(
      'client-relationship', v_actor.actor_user_id,
      relationship.id, relationship.client_organization_id
    ),
    provider.name,
    relationship.status,
    relationship.scopes,
    relationship.version
  from public.managed_service_relationships as relationship
  join public.organizations as provider
    on provider.id = relationship.provider_organization_id
  where relationship.client_organization_id = v_actor.organization_id
  order by pg_catalog.lower(provider.name), relationship.id;
end
$$;

alter function public.get_provider_managed_relationships() owner to postgres;
alter function public.get_provider_managed_operator_candidates(text)
  owner to postgres;
alter function public.get_provider_managed_operator_assignments(text)
  owner to postgres;
alter function public.get_client_managed_relationships() owner to postgres;

revoke all on function
  public.get_provider_managed_relationships(),
  public.get_provider_managed_operator_candidates(text),
  public.get_provider_managed_operator_assignments(text),
  public.get_client_managed_relationships()
from public, anon, service_role;
grant execute on function
  public.get_provider_managed_relationships(),
  public.get_provider_managed_operator_candidates(text),
  public.get_provider_managed_operator_assignments(text),
  public.get_client_managed_relationships()
to authenticated;

create function public.assign_managed_service_operator(
  p_relationship_key text,
  p_operator_key text,
  p_effective_role public.organization_role,
  p_scopes public.managed_service_scope[],
  p_operation_id uuid,
  p_expected_version bigint
)
returns table(
  assignment_key text,
  assignment_status public.managed_service_assignment_status,
  assignment_version bigint
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_relationship public.managed_service_relationships;
  v_operator_membership public.organization_memberships;
  v_execution_membership public.organization_memberships;
  v_assignment public.managed_service_operator_assignments;
  v_scopes public.managed_service_scope[];
  v_fingerprint text;
  v_existing public.managed_service_control_operations;
  v_event_id uuid;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_direct_managed_service_admin_context();
  if p_relationship_key is null
    or p_relationship_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operator_key is null
    or p_operator_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operation_id is null
    or p_expected_version is null
    or p_effective_role is null
  then
    raise exception using errcode = '22023', message = 'MANAGED_SERVICE_INVALID_INPUT';
  end if;
  v_scopes := public.canonical_managed_service_scopes(p_scopes);
  v_fingerprint := public.managed_service_request_fingerprint(
    pg_catalog.jsonb_build_object(
      'command', 'assign_operator', 'relationship_key', p_relationship_key,
      'operator_key', p_operator_key, 'effective_role', p_effective_role,
      'scopes', v_scopes, 'expected_version', p_expected_version
    )
  );
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing
  from public.managed_service_control_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id is distinct from v_actor.actor_user_id
      or v_existing.command_type <> 'assign_operator'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using
        errcode = '23505', message = 'MANAGED_SERVICE_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing.result_snapshot->>'assignment_key',
      (v_existing.result_snapshot->>'assignment_status')
        ::public.managed_service_assignment_status,
      (v_existing.result_snapshot->>'assignment_version')::bigint;
    return;
  end if;

  select relationship.* into v_relationship
  from public.managed_service_relationships as relationship
  where relationship.provider_organization_id = v_actor.organization_id
    and public.managed_service_opaque_key(
      'provider-relationship', v_actor.actor_user_id,
      relationship.id, relationship.provider_organization_id
    ) = p_relationship_key
  for update;
  if not found or v_relationship.status <> 'active' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_relationship.version <> p_expected_version then
    raise exception using
      errcode = '40001', message = 'MANAGED_SERVICE_STALE_VERSION';
  end if;
  if not v_scopes <@ v_relationship.scopes then
    raise exception using
      errcode = '42501', message = 'MANAGED_SERVICE_SCOPE_NOT_PERMITTED';
  end if;

  select membership.* into v_operator_membership
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  where membership.organization_id = v_relationship.provider_organization_id
    and membership.status = 'active'
    and public.managed_service_opaque_key(
      'provider-operator', v_actor.actor_user_id,
      membership.id, v_relationship.id
    ) = p_operator_key
  for update of membership, profile;
  if not found or not public.managed_service_role_permitted(
    v_operator_membership.role, p_effective_role
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if exists (
    select 1 from public.managed_service_operator_assignments as assignment
    where assignment.relationship_id = v_relationship.id
      and assignment.operator_user_id = v_operator_membership.user_id
  ) then
    raise exception using
      errcode = '23505', message = 'MANAGED_SERVICE_ASSIGNMENT_EXISTS';
  end if;

  select membership.* into v_execution_membership
  from public.organization_memberships as membership
  where membership.organization_id = v_relationship.client_organization_id
    and membership.user_id = v_operator_membership.user_id
  for update;
  if found then
    if v_execution_membership.status <> 'archived'
      or v_execution_membership.role <> p_effective_role
    then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
  else
    insert into public.organization_memberships(
      organization_id, user_id, role, status
    ) values (
      v_relationship.client_organization_id,
      v_operator_membership.user_id,
      p_effective_role,
      'archived'
    ) returning * into v_execution_membership;
  end if;

  insert into public.managed_service_operator_assignments(
    relationship_id, provider_organization_id, client_organization_id,
    operator_user_id, provider_membership_id, execution_membership_id,
    effective_role, scopes
  ) values (
    v_relationship.id, v_relationship.provider_organization_id,
    v_relationship.client_organization_id, v_operator_membership.user_id,
    v_operator_membership.id, v_execution_membership.id,
    p_effective_role, v_scopes
  ) returning * into v_assignment;

  update public.managed_service_relationships
  set version = version + 1
  where id = v_relationship.id
  returning * into v_relationship;

  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id, action
  ) values (
    'control', v_actor.actor_user_id, v_relationship.provider_organization_id,
    v_relationship.client_organization_id, v_relationship.id,
    v_assignment.id, 'operator_assigned'
  ) returning id into v_event_id;

  v_snapshot := pg_catalog.jsonb_build_object(
    'assignment_key', public.managed_service_opaque_key(
      'provider-assignment', v_actor.actor_user_id,
      v_assignment.id, v_assignment.relationship_id
    ),
    'assignment_status', v_assignment.status,
    'assignment_version', v_assignment.version
  );
  insert into public.managed_service_control_operations(
    operation_id, actor_user_id, relationship_id, assignment_id,
    command_type, request_fingerprint_sha256_checksum,
    event_id, result_snapshot
  ) values (
    p_operation_id, v_actor.actor_user_id, v_relationship.id, v_assignment.id,
    'assign_operator', v_fingerprint, v_event_id, v_snapshot
  );

  return query select
    v_snapshot->>'assignment_key',
    (v_snapshot->>'assignment_status')
      ::public.managed_service_assignment_status,
    (v_snapshot->>'assignment_version')::bigint;
end
$$;

create function public.revoke_managed_service_operator(
  p_assignment_key text,
  p_operation_id uuid,
  p_expected_version bigint
)
returns table(
  assignment_key text,
  assignment_status public.managed_service_assignment_status,
  assignment_version bigint
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_relationship public.managed_service_relationships;
  v_assignment public.managed_service_operator_assignments;
  v_fingerprint text;
  v_existing public.managed_service_control_operations;
  v_event_id uuid;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_direct_managed_service_admin_context();
  if p_assignment_key is null
    or p_assignment_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operation_id is null
    or p_expected_version is null
  then
    raise exception using errcode = '22023', message = 'MANAGED_SERVICE_INVALID_INPUT';
  end if;
  v_fingerprint := public.managed_service_request_fingerprint(
    pg_catalog.jsonb_build_object(
      'command', 'revoke_operator', 'assignment_key', p_assignment_key,
      'expected_version', p_expected_version
    )
  );
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing
  from public.managed_service_control_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id is distinct from v_actor.actor_user_id
      or v_existing.command_type <> 'revoke_operator'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using
        errcode = '23505', message = 'MANAGED_SERVICE_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing.result_snapshot->>'assignment_key',
      (v_existing.result_snapshot->>'assignment_status')
        ::public.managed_service_assignment_status,
      (v_existing.result_snapshot->>'assignment_version')::bigint;
    return;
  end if;

  select assignment.* into v_assignment
  from public.managed_service_operator_assignments as assignment
  where assignment.provider_organization_id = v_actor.organization_id
    and public.managed_service_opaque_key(
      'provider-assignment', v_actor.actor_user_id,
      assignment.id, assignment.relationship_id
    ) = p_assignment_key
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into strict v_relationship
  from public.managed_service_relationships
  where id = v_assignment.relationship_id
  for update;
  if v_assignment.status <> 'active' or v_relationship.status <> 'active' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_assignment.version <> p_expected_version then
    raise exception using
      errcode = '40001', message = 'MANAGED_SERVICE_STALE_VERSION';
  end if;

  update public.managed_service_operator_assignments
  set status = 'revoked', version = version + 1,
      revoked_at = pg_catalog.transaction_timestamp()
  where id = v_assignment.id
  returning * into v_assignment;
  update public.managed_service_relationships
  set version = version + 1
  where id = v_relationship.id
  returning * into v_relationship;

  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id, action
  ) values (
    'control', v_actor.actor_user_id, v_relationship.provider_organization_id,
    v_relationship.client_organization_id, v_relationship.id,
    v_assignment.id, 'operator_revoked'
  ) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object(
    'assignment_key', p_assignment_key,
    'assignment_status', v_assignment.status,
    'assignment_version', v_assignment.version
  );
  insert into public.managed_service_control_operations(
    operation_id, actor_user_id, relationship_id, assignment_id,
    command_type, request_fingerprint_sha256_checksum,
    event_id, result_snapshot
  ) values (
    p_operation_id, v_actor.actor_user_id, v_relationship.id, v_assignment.id,
    'revoke_operator', v_fingerprint, v_event_id, v_snapshot
  );
  return query select p_assignment_key, v_assignment.status, v_assignment.version;
end
$$;

create function public.revoke_managed_service_relationship(
  p_relationship_key text,
  p_operation_id uuid,
  p_expected_version bigint
)
returns table(
  relationship_key text,
  relationship_status public.managed_service_relationship_status,
  relationship_version bigint
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_relationship public.managed_service_relationships;
  v_fingerprint text;
  v_existing public.managed_service_control_operations;
  v_event_id uuid;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_direct_managed_service_admin_context();
  if p_relationship_key is null
    or p_relationship_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operation_id is null
    or p_expected_version is null
  then
    raise exception using errcode = '22023', message = 'MANAGED_SERVICE_INVALID_INPUT';
  end if;
  v_fingerprint := public.managed_service_request_fingerprint(
    pg_catalog.jsonb_build_object(
      'command', 'revoke_relationship',
      'relationship_key', p_relationship_key,
      'expected_version', p_expected_version
    )
  );
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing
  from public.managed_service_control_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id is distinct from v_actor.actor_user_id
      or v_existing.command_type <> 'revoke_relationship'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using
        errcode = '23505', message = 'MANAGED_SERVICE_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing.result_snapshot->>'relationship_key',
      (v_existing.result_snapshot->>'relationship_status')
        ::public.managed_service_relationship_status,
      (v_existing.result_snapshot->>'relationship_version')::bigint;
    return;
  end if;

  select relationship.* into v_relationship
  from public.managed_service_relationships as relationship
  where relationship.client_organization_id = v_actor.organization_id
    and public.managed_service_opaque_key(
      'client-relationship', v_actor.actor_user_id,
      relationship.id, relationship.client_organization_id
    ) = p_relationship_key
  for update;
  if not found or v_relationship.status <> 'active' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_relationship.version <> p_expected_version then
    raise exception using
      errcode = '40001', message = 'MANAGED_SERVICE_STALE_VERSION';
  end if;

  update public.managed_service_operator_assignments
  set status = 'revoked', version = version + 1,
      revoked_at = pg_catalog.transaction_timestamp()
  where relationship_id = v_relationship.id and status = 'active';
  update public.managed_service_relationships
  set status = 'revoked', version = version + 1,
      revoked_at = pg_catalog.transaction_timestamp()
  where id = v_relationship.id
  returning * into v_relationship;

  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, action
  ) values (
    'control', v_actor.actor_user_id, v_relationship.provider_organization_id,
    v_relationship.client_organization_id, v_relationship.id,
    'relationship_revoked'
  ) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object(
    'relationship_key', p_relationship_key,
    'relationship_status', v_relationship.status,
    'relationship_version', v_relationship.version
  );
  insert into public.managed_service_control_operations(
    operation_id, actor_user_id, relationship_id, command_type,
    request_fingerprint_sha256_checksum, event_id, result_snapshot
  ) values (
    p_operation_id, v_actor.actor_user_id, v_relationship.id,
    'revoke_relationship', v_fingerprint, v_event_id, v_snapshot
  );
  return query select p_relationship_key, v_relationship.status,
    v_relationship.version;
end
$$;

alter function public.assign_managed_service_operator(
  text, text, public.organization_role,
  public.managed_service_scope[], uuid, bigint
) owner to postgres;
alter function public.revoke_managed_service_operator(text, uuid, bigint)
  owner to postgres;
alter function public.revoke_managed_service_relationship(text, uuid, bigint)
  owner to postgres;

revoke all on function
  public.assign_managed_service_operator(
    text, text, public.organization_role,
    public.managed_service_scope[], uuid, bigint
  ),
  public.revoke_managed_service_operator(text, uuid, bigint),
  public.revoke_managed_service_relationship(text, uuid, bigint)
from public, anon, service_role;
grant execute on function
  public.assign_managed_service_operator(
    text, text, public.organization_role,
    public.managed_service_scope[], uuid, bigint
  ),
  public.revoke_managed_service_operator(text, uuid, bigint),
  public.revoke_managed_service_relationship(text, uuid, bigint)
to authenticated;

create or replace function public.resolve_client_actor_context(p_org_id uuid)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_managed record;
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
    and profile.active_managed_service_assignment_id is null
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
  for share of membership, organization, profile;
  if found then
    perform pg_catalog.set_config('atlas.managed_service_assignment_id', '', true);
    perform pg_catalog.set_config('atlas.managed_service_scope', '', true);
    return;
  end if;

  select * into v_managed
  from public.resolve_active_managed_service_context(
    p_org_id, 'client_core'
  );
  return query select v_managed.actor_user_id,
    v_managed.execution_membership_id, v_managed.effective_role;
end
$$;

create or replace function public.resolve_service_definition_actor_context(
  p_org_id uuid
)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_managed record;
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
    and profile.active_managed_service_assignment_id is null
  join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = membership.organization_id
    and entitlement.enabled
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
  for share of membership, organization, profile, entitlement;
  if found then
    perform pg_catalog.set_config('atlas.managed_service_assignment_id', '', true);
    perform pg_catalog.set_config('atlas.managed_service_scope', '', true);
    return;
  end if;

  if not exists (
    select 1 from public.organization_client_operations_entitlements
    where organization_id = p_org_id and enabled
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into v_managed
  from public.resolve_active_managed_service_context(
    p_org_id, 'service_delivery'
  );
  return query select v_managed.actor_user_id,
    v_managed.execution_membership_id, v_managed.effective_role;
end
$$;

create or replace function public.resolve_client_service_actor_context(
  p_org_id uuid
)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_managed record;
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
    and profile.active_managed_service_assignment_id is null
  join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = membership.organization_id
    and entitlement.enabled
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
  for share of membership, organization, profile, entitlement;
  if found then
    perform pg_catalog.set_config('atlas.managed_service_assignment_id', '', true);
    perform pg_catalog.set_config('atlas.managed_service_scope', '', true);
    return;
  end if;

  if not exists (
    select 1 from public.organization_client_operations_entitlements
    where organization_id = p_org_id and enabled
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into v_managed
  from public.resolve_active_managed_service_context(
    p_org_id, 'service_delivery'
  );
  return query select v_managed.actor_user_id,
    v_managed.execution_membership_id, v_managed.effective_role;
end
$$;

create or replace function public.has_selected_service_delivery_access(
  p_org_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and (
    exists (
      select 1
      from public.profiles as profile
      join public.organization_memberships as membership
        on membership.user_id = profile.id
        and membership.organization_id = profile.active_organization_id
        and membership.status = 'active'
      join public.organizations as organization
        on organization.id = membership.organization_id
        and organization.status = 'active'
      join public.organization_client_operations_entitlements as entitlement
        on entitlement.organization_id = organization.id
        and entitlement.enabled
      where profile.id = auth.uid()
        and profile.status = 'active'
        and profile.active_organization_id = p_org_id
        and profile.active_managed_service_assignment_id is null
        and membership.role <> 'advertiser'
    )
    or exists (
      select 1
      from public.profiles as profile
      join public.managed_service_operator_assignments as assignment
        on assignment.id = profile.active_managed_service_assignment_id
        and assignment.operator_user_id = profile.id
        and assignment.status = 'active'
        and 'service_delivery' = any(assignment.scopes)
      join public.managed_service_relationships as relationship
        on relationship.id = assignment.relationship_id
        and relationship.status = 'active'
        and 'service_delivery' = any(relationship.scopes)
      join public.organizations as provider
        on provider.id = relationship.provider_organization_id
        and provider.status = 'active'
      join public.organizations as client
        on client.id = relationship.client_organization_id
        and client.status = 'active'
      join public.organization_memberships as provider_membership
        on provider_membership.id = assignment.provider_membership_id
        and provider_membership.organization_id = provider.id
        and provider_membership.user_id = profile.id
        and provider_membership.status = 'active'
      join public.organization_memberships as execution_membership
        on execution_membership.id = assignment.execution_membership_id
        and execution_membership.organization_id = client.id
        and execution_membership.user_id = profile.id
        and execution_membership.status = 'archived'
        and execution_membership.role = assignment.effective_role
      join public.organization_client_operations_entitlements as entitlement
        on entitlement.organization_id = client.id and entitlement.enabled
      where profile.id = auth.uid()
        and profile.status = 'active'
        and profile.active_organization_id = p_org_id
        and client.id = p_org_id
        and public.managed_service_role_permitted(
          provider_membership.role, assignment.effective_role
        )
    )
  )
$$;

create or replace function public.get_selected_organization_module_access(
  p_org_id uuid
)
returns table(
  client_operations_enabled boolean,
  direct_mail_enabled boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.profiles as profile
    where profile.id = auth.uid()
      and profile.status = 'active'
      and profile.active_organization_id = p_org_id
      and profile.active_managed_service_assignment_id is not null
  ) then
    return query select
      public.has_selected_service_delivery_access(p_org_id), false;
    return;
  end if;

  perform public.resolve_task_reader_context(p_org_id);
  return query
  select
    coalesce(client_operations.enabled, false),
    public.has_selected_direct_mail_access(p_org_id)
  from public.organizations as organization
  left join public.organization_client_operations_entitlements as client_operations
    on client_operations.organization_id = organization.id
  where organization.id = p_org_id
    and organization.status = 'active';
end
$$;

create or replace function public.get_command_center_service_attention(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  attention_key text,
  correlation_key text,
  urgency_window text,
  condition_code text,
  severity text,
  queue_scope text,
  subject_type text,
  subject_id uuid,
  client_id uuid,
  client_service_id uuid,
  service_obligation_id uuid,
  display_title text,
  display_detail text,
  context_label text,
  scheduled_on date,
  days_relative integer,
  has_active_task_handoff boolean,
  active_task_handoff_status text,
  active_task_handoff_title text,
  active_task_handoff_assignee_display_name text,
  action_code text,
  can_act boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_managed boolean;
  v_timezone_confirmed boolean;
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);

  select profile.active_managed_service_assignment_id is not null
  into v_managed
  from public.profiles as profile
  where profile.id = auth.uid();
  v_managed := coalesce(v_managed, false);

  select organization.timezone_confirmed
  into v_timezone_confirmed
  from public.organizations as organization
  where organization.id = p_org_id
    and organization.status = 'active';
  if not coalesce(v_timezone_confirmed, false) then
    return;
  end if;

  return query
  select
    attention.attention_key,
    public.command_center_key(
      p_org_id, 'service_occurrence', attention.subject_id::text
    ),
    'immediate'::text,
    attention.condition_code,
    attention.severity,
    attention.queue_scope,
    attention.subject_type,
    attention.subject_id,
    attention.client_id,
    attention.client_service_id,
    attention.service_obligation_id,
    attention.display_title,
    attention.display_detail,
    public.command_center_safe_label(client.name),
    attention.scheduled_on,
    attention.days_relative,
    attention.has_active_task_handoff,
    attention.active_task_handoff_status,
    case
      when not attention.has_active_task_handoff then null
      when v_managed or v_actor.actor_role not in ('owner', 'administrator')
        then 'Restricted Task follow-up'
      else coalesce(
        public.command_center_safe_label(attention.active_task_handoff_title),
        'Restricted Task follow-up'
      )
    end,
    case
      when not attention.has_active_task_handoff
        or v_managed
        or v_actor.actor_role not in ('owner', 'administrator')
        then null
      else attention.active_task_handoff_assignee_display_name
    end,
    attention.action_code,
    attention.can_act
  from public.get_service_operational_attention_unclassified_internal(
    p_org_id, p_limit
  ) as attention
  left join public.clients as client
    on client.organization_id = p_org_id
    and client.id = attention.client_id
  where attention.condition_code <> 'service_operational_timezone_invalid'
  order by
    attention.days_relative asc nulls last,
    attention.attention_key collate pg_catalog."C"
  limit p_limit;
end
$$;

alter function public.resolve_client_actor_context(uuid) owner to postgres;
alter function public.resolve_service_definition_actor_context(uuid)
  owner to postgres;
alter function public.resolve_client_service_actor_context(uuid)
  owner to postgres;
alter function public.has_selected_service_delivery_access(uuid)
  owner to postgres;
alter function public.get_selected_organization_module_access(uuid)
  owner to postgres;
alter function public.get_command_center_service_attention(uuid, integer)
  owner to postgres;

revoke all on function
  public.resolve_client_actor_context(uuid),
  public.resolve_service_definition_actor_context(uuid),
  public.resolve_client_service_actor_context(uuid),
  public.has_selected_service_delivery_access(uuid)
from public, anon, authenticated, service_role;
revoke all on function public.get_selected_organization_module_access(uuid)
from public, anon, service_role;
grant execute on function public.get_selected_organization_module_access(uuid)
to authenticated;

create function public.capture_managed_service_delegated_mutation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_assignment_id uuid;
  v_scope public.managed_service_scope;
  v_assignment public.managed_service_operator_assignments;
  v_action text;
begin
  v_assignment_id := nullif(
    pg_catalog.current_setting(
      'atlas.managed_service_assignment_id', true
    ), ''
  )::uuid;
  if v_assignment_id is null then
    return new;
  end if;
  v_scope := nullif(
    pg_catalog.current_setting('atlas.managed_service_scope', true), ''
  )::public.managed_service_scope;
  select * into v_assignment
  from public.managed_service_operator_assignments as assignment
  where assignment.id = v_assignment_id
    and assignment.operator_user_id = auth.uid()
    and assignment.status = 'active';
  if not found
    or v_scope is null
    or not v_scope = any(v_assignment.scopes)
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  v_action := coalesce(
    pg_catalog.to_jsonb(new)->>'command_type',
    pg_catalog.to_jsonb(new)->>'operation_type'
  );
  if v_action is null or v_action !~ '^[a-z][a-z0-9_]{0,127}$' then
    raise exception using
      errcode = '55000', message = 'MANAGED_SERVICE_AUDIT_REQUIRED';
  end if;
  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id,
    scope, action
  ) values (
    'delegated_mutation', auth.uid(), v_assignment.provider_organization_id,
    v_assignment.client_organization_id, v_assignment.relationship_id,
    v_assignment.id, v_scope, v_action
  );
  return new;
end
$$;

alter function public.capture_managed_service_delegated_mutation()
  owner to postgres;
revoke all on function public.capture_managed_service_delegated_mutation()
from public, anon, authenticated, service_role;

create trigger client_operations_capture_managed_service_lineage
after insert on public.client_operations
for each row execute function public.capture_managed_service_delegated_mutation();
create trigger client_contact_operations_capture_managed_service_lineage
after insert on public.client_contact_operations
for each row execute function public.capture_managed_service_delegated_mutation();
create trigger client_location_operations_capture_managed_service_lineage
after insert on public.client_location_operations
for each row execute function public.capture_managed_service_delegated_mutation();
create trigger service_definition_operations_capture_managed_service_lineage
after insert on public.service_definition_operations
for each row execute function public.capture_managed_service_delegated_mutation();
create trigger client_service_operations_capture_managed_service_lineage
after insert on public.client_service_operations
for each row execute function public.capture_managed_service_delegated_mutation();
create trigger service_obligation_operations_capture_managed_service_lineage
after insert on public.service_obligation_operations
for each row execute function public.capture_managed_service_delegated_mutation();
create trigger service_occurrence_operations_capture_managed_service_lineage
after insert on public.service_occurrence_operations
for each row execute function public.capture_managed_service_delegated_mutation();

comment on function public.get_current_managed_service_context() is
  'Returns only safe names, effective role, and scopes for a currently valid managed client context.';
comment on function public.get_my_organization_choices() is
  'Returns caller direct Organizations plus active managed assignments through distinct caller-bound opaque keys.';
comment on function public.get_current_membership_context() is
  'Preserves the exact five-column Membership context and synthesizes active authority only for a currently valid managed assignment.';

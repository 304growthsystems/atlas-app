-- Managed Client Provisioning V1. Platform authority is individual and explicit;
-- ordinary Organization roles never imply provisioning authority.

create type public.managed_client_module as enum (
  'atlas_core', 'client_operations', 'sales', 'client_requests', 'reporting'
);

create function public.canonical_managed_client_modules(
  p_modules public.managed_client_module[]
)
returns public.managed_client_module[]
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_modules public.managed_client_module[];
begin
  if p_modules is null
    or pg_catalog.cardinality(p_modules) not between 1 and 5
    or pg_catalog.array_position(p_modules, null) is not null
  then
    raise exception using errcode = '22023', message = 'MANAGED_CLIENT_PROVISIONING_INVALID';
  end if;
  select pg_catalog.array_agg(module order by module::text)
  into v_modules
  from (select distinct requested.module from pg_catalog.unnest(p_modules) requested(module)) canonical;
  return v_modules;
end
$$;

alter function public.canonical_managed_client_modules(public.managed_client_module[])
  owner to postgres;
revoke all on function public.canonical_managed_client_modules(public.managed_client_module[])
from public, anon, authenticated, service_role;

create table public.platform_managed_client_provisioners (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  provider_organization_id uuid not null references public.organizations(id),
  status public.record_status not null default 'active',
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  revoked_at timestamptz,
  constraint platform_managed_client_provisioners_status_check check (
    (status = 'active' and revoked_at is null)
    or (status = 'archived' and revoked_at is not null)
  ),
  constraint platform_managed_client_provisioners_lineage_key unique (
    id, user_id, provider_organization_id
  )
);

create unique index platform_managed_client_provisioners_active_user_idx
  on public.platform_managed_client_provisioners(user_id)
  where status = 'active';

create table public.managed_client_provisionings (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  actor_user_id uuid not null references auth.users(id),
  provisioner_id uuid not null,
  provider_organization_id uuid not null references public.organizations(id),
  client_organization_id uuid not null references public.organizations(id),
  relationship_id uuid not null references public.managed_service_relationships(id),
  assignment_id uuid not null references public.managed_service_operator_assignments(id),
  organization_was_created boolean not null,
  modules public.managed_client_module[] not null,
  initial_owner_normalized_email text not null,
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint managed_client_provisionings_provisioner_fk foreign key (
    provisioner_id, actor_user_id, provider_organization_id
  ) references public.platform_managed_client_provisioners(
    id, user_id, provider_organization_id
  ),
  constraint managed_client_provisionings_distinct_orgs_check check (
    provider_organization_id <> client_organization_id
  ),
  constraint managed_client_provisionings_modules_check check (
    modules = public.canonical_managed_client_modules(modules)
    and 'atlas_core'::public.managed_client_module = any(modules)
  ),
  constraint managed_client_provisionings_email_check check (
    initial_owner_normalized_email = pg_catalog.lower(
      pg_catalog.btrim(pg_catalog.normalize(initial_owner_normalized_email, 'NFKC'))
    )
    and pg_catalog.char_length(initial_owner_normalized_email) between 3 and 320
    and initial_owner_normalized_email ~ '^[^[:space:]@]+@[^[:space:]@]+$'
  )
);

create table public.managed_client_provisioning_operations (
  operation_id uuid primary key,
  actor_user_id uuid not null references auth.users(id),
  provisioning_id uuid not null unique references public.managed_client_provisionings(id),
  request_fingerprint_sha256_checksum text not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint managed_client_provisioning_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint managed_client_provisioning_operations_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
    and result_snapshot ?& array[
      'client_key', 'client_name', 'relationship_status', 'replayed'
    ]
    and result_snapshot - 'client_key' - 'client_name'
      - 'relationship_status' - 'replayed' = '{}'::jsonb
  )
);

alter table public.platform_managed_client_provisioners owner to postgres;
alter table public.managed_client_provisionings owner to postgres;
alter table public.managed_client_provisioning_operations owner to postgres;
alter table public.platform_managed_client_provisioners enable row level security;
alter table public.managed_client_provisionings enable row level security;
alter table public.managed_client_provisioning_operations enable row level security;
revoke all on table public.platform_managed_client_provisioners,
  public.managed_client_provisionings,
  public.managed_client_provisioning_operations
from public, anon, authenticated, service_role;

comment on table public.platform_managed_client_provisioners is
  'Private platform-granted capability for one provider operator; Organization role alone never grants it.';
comment on table public.managed_client_provisionings is
  'Immutable atomic evidence for managed Client Organization, modules, relationship, first assignment, and initial Owner invitation preparation.';
comment on table public.managed_client_provisioning_operations is
  'Immutable exact-replay evidence for managed Client provisioning.';

create function public.reject_managed_client_provisioning_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using errcode = '55000', message = 'MANAGED_CLIENT_PROVISIONING_IMMUTABLE';
end
$$;

create function public.guard_platform_managed_client_provisioner_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'DELETE'
    or old.status <> 'active'
    or new.id is distinct from old.id
    or new.user_id is distinct from old.user_id
    or new.provider_organization_id is distinct from old.provider_organization_id
    or new.created_at is distinct from old.created_at
    or new.status <> 'archived'
    or old.revoked_at is not null
    or new.revoked_at is null
  then
    raise exception using errcode = '55000', message = 'MANAGED_CLIENT_PROVISIONER_IMMUTABLE';
  end if;
  return new;
end
$$;

alter function public.reject_managed_client_provisioning_evidence_mutation() owner to postgres;
alter function public.guard_platform_managed_client_provisioner_mutation() owner to postgres;
revoke all on function public.reject_managed_client_provisioning_evidence_mutation()
from public, anon, authenticated, service_role;
revoke all on function public.guard_platform_managed_client_provisioner_mutation()
from public, anon, authenticated, service_role;

create trigger managed_client_provisioners_reject_mutation
before update or delete on public.platform_managed_client_provisioners
for each row execute function public.guard_platform_managed_client_provisioner_mutation();
create trigger managed_client_provisionings_reject_mutation
before update or delete on public.managed_client_provisionings
for each row execute function public.reject_managed_client_provisioning_evidence_mutation();
create trigger managed_client_provisioning_operations_reject_mutation
before update or delete on public.managed_client_provisioning_operations
for each row execute function public.reject_managed_client_provisioning_evidence_mutation();

create function public.managed_client_provisioning_key(
  p_domain text,
  p_actor_user_id uuid,
  p_entity_id uuid,
  p_version_material text
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select 'mcp1_' || pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'atlas.managed-client-provisioning.v1', p_domain,
          p_actor_user_id::text, p_entity_id::text, p_version_material
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$$;

create function public.resolve_managed_client_provisioner()
returns table(
  actor_user_id uuid,
  provisioner_id uuid,
  provider_organization_id uuid,
  provider_name text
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
  select profile.id, provisioner.id, provider.id, provider.name
  from public.profiles as profile
  join public.platform_managed_client_provisioners as provisioner
    on provisioner.user_id = profile.id
    and provisioner.status = 'active'
  join public.organizations as provider
    on provider.id = provisioner.provider_organization_id
    and provider.status = 'active'
  join public.organization_memberships as membership
    on membership.organization_id = provider.id
    and membership.user_id = profile.id
    and membership.status = 'active'
    and membership.role in ('owner', 'administrator')
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_organization_id = provider.id
    and profile.active_managed_service_assignment_id is null;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

alter function public.managed_client_provisioning_key(text, uuid, uuid, text) owner to postgres;
alter function public.resolve_managed_client_provisioner() owner to postgres;
revoke all on function public.managed_client_provisioning_key(text, uuid, uuid, text),
  public.resolve_managed_client_provisioner()
from public, anon, authenticated, service_role;

create function public.get_managed_client_provisioning_context()
returns table(provider_name text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  return query select v_actor.provider_name::text;
end
$$;

create function public.get_managed_client_provisioning_organization_candidates()
returns table(organization_key text, organization_name text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  return query
  select public.managed_client_provisioning_key(
      'eligible-organization', v_actor.actor_user_id, organization.id,
      pg_catalog.jsonb_build_array(
        organization.name, organization.timezone,
        organization.timezone_confirmed, organization.status
      )::text
    ),
    organization.name
  from public.organizations as organization
  where organization.status = 'active'
    and organization.id <> v_actor.provider_organization_id
    and not exists (
      select 1 from public.managed_service_relationships as relationship
      where relationship.client_organization_id = organization.id
        and relationship.status = 'active'
    )
  order by pg_catalog.lower(organization.name), organization.id
  limit 200;
end
$$;

create function public.get_managed_client_provisioning_operator_candidates()
returns table(operator_key text, operator_name text, provider_role public.organization_role)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  return query
  select public.managed_client_provisioning_key(
      'provider-operator', v_actor.actor_user_id, membership.id,
      v_actor.provisioner_id::text
    ),
    coalesce(nullif(pg_catalog.btrim(profile.display_name), ''), 'Operator'),
    membership.role
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  where membership.organization_id = v_actor.provider_organization_id
    and membership.status = 'active'
    and membership.role <> 'advertiser'
  order by pg_catalog.lower(coalesce(profile.display_name, '')), membership.id
  limit 200;
end
$$;

alter function public.get_managed_client_provisioning_context() owner to postgres;
alter function public.get_managed_client_provisioning_organization_candidates() owner to postgres;
alter function public.get_managed_client_provisioning_operator_candidates() owner to postgres;
revoke all on function public.get_managed_client_provisioning_context(),
  public.get_managed_client_provisioning_organization_candidates(),
  public.get_managed_client_provisioning_operator_candidates()
from public, anon, service_role;
grant execute on function public.get_managed_client_provisioning_context(),
  public.get_managed_client_provisioning_organization_candidates(),
  public.get_managed_client_provisioning_operator_candidates()
to authenticated;

create function public.provision_managed_client(
  p_mode text,
  p_existing_organization_key text,
  p_organization_name text,
  p_timezone text,
  p_modules public.managed_client_module[],
  p_relationship_scopes public.managed_service_scope[],
  p_operator_key text,
  p_effective_role public.organization_role,
  p_assignment_scopes public.managed_service_scope[],
  p_initial_owner_email text,
  p_operation_id uuid
)
returns table(
  client_key text,
  client_name text,
  relationship_status public.managed_service_relationship_status,
  replayed boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_existing_operation public.managed_client_provisioning_operations;
  v_client public.organizations;
  v_operator_membership public.organization_memberships;
  v_execution_membership public.organization_memberships;
  v_relationship public.managed_service_relationships;
  v_assignment public.managed_service_operator_assignments;
  v_provisioning_id uuid;
  v_relationship_event_id uuid;
  v_assignment_event_id uuid;
  v_modules public.managed_client_module[];
  v_relationship_scopes public.managed_service_scope[];
  v_assignment_scopes public.managed_service_scope[];
  v_name text := pg_catalog.btrim(pg_catalog.normalize(p_organization_name, 'NFKC'));
  v_timezone text := pg_catalog.btrim(p_timezone);
  v_email text := pg_catalog.lower(
    pg_catalog.btrim(pg_catalog.normalize(p_initial_owner_email, 'NFKC'))
  );
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();

  if p_mode not in ('create', 'existing')
    or p_operation_id is null
    or v_name is null
    or pg_catalog.char_length(v_name) not between 1 and 160
    or v_name ~ '[<>[:cntrl:]]'
    or v_timezone is null
    or v_timezone is distinct from p_timezone
    or pg_catalog.char_length(v_timezone) not between 1 and 100
    or not exists (
      select 1 from pg_catalog.pg_timezone_names as accepted
      where accepted.name = v_timezone
    )
    or v_email is null
    or pg_catalog.char_length(v_email) not between 3 and 320
    or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+$'
    or p_operator_key is null
    or p_operator_key !~ '^mcp1_[0-9a-f]{64}$'
    or p_effective_role is null
    or p_effective_role = 'advertiser'
  then
    raise exception using errcode = '22023', message = 'MANAGED_CLIENT_PROVISIONING_INVALID';
  end if;

  v_modules := public.canonical_managed_client_modules(p_modules);
  v_relationship_scopes := public.canonical_managed_service_scopes(p_relationship_scopes);
  v_assignment_scopes := public.canonical_managed_service_scopes(p_assignment_scopes);

  if v_modules is null
    or 'atlas_core'::public.managed_client_module <> all(v_modules)
    or not v_assignment_scopes <@ v_relationship_scopes
    or 'financial_read' = any(v_relationship_scopes)
    or ('client_core' = any(v_relationship_scopes) and not ('atlas_core' = any(v_modules)))
    or ('sales' = any(v_relationship_scopes) and not ('sales' = any(v_modules)))
    or ('service_delivery' = any(v_relationship_scopes) and not ('client_operations' = any(v_modules)))
    or ('client_requests' = any(v_relationship_scopes) and not ('client_requests' = any(v_modules)))
    or ('reporting' = any(v_relationship_scopes) and not ('reporting' = any(v_modules)))
  then
    raise exception using errcode = '42501', message = 'MANAGED_CLIENT_PROVISIONING_SCOPE_CONFLICT';
  end if;

  v_fingerprint := public.managed_service_request_fingerprint(
    pg_catalog.jsonb_build_object(
      'mode', p_mode, 'existing_key', p_existing_organization_key,
      'name', v_name, 'timezone', v_timezone, 'modules', v_modules,
      'relationship_scopes', v_relationship_scopes,
      'operator_key', p_operator_key, 'effective_role', p_effective_role,
      'assignment_scopes', v_assignment_scopes, 'owner_email', v_email
    )
  );
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text, 0));
  select * into v_existing_operation
  from public.managed_client_provisioning_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing_operation.actor_user_id <> v_actor.actor_user_id
      or v_existing_operation.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'MANAGED_CLIENT_PROVISIONING_CONFLICT';
    end if;
    return query select
      v_existing_operation.result_snapshot->>'client_key',
      v_existing_operation.result_snapshot->>'client_name',
      (v_existing_operation.result_snapshot->>'relationship_status')::public.managed_service_relationship_status,
      true;
    return;
  end if;

  select membership.* into v_operator_membership
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  where membership.organization_id = v_actor.provider_organization_id
    and membership.status = 'active'
    and public.managed_client_provisioning_key(
      'provider-operator', v_actor.actor_user_id, membership.id,
      v_actor.provisioner_id::text
    ) = p_operator_key
  for update of membership, profile;
  if not found or not public.managed_service_role_permitted(
    v_operator_membership.role, p_effective_role
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if p_mode = 'create' then
    if p_existing_organization_key is not null then
      raise exception using errcode = '22023', message = 'MANAGED_CLIENT_PROVISIONING_INVALID';
    end if;
    insert into public.organizations(name, timezone, timezone_confirmed)
    values (v_name, v_timezone, true)
    returning * into v_client;
  else
    if p_existing_organization_key is null
      or p_existing_organization_key !~ '^mcp1_[0-9a-f]{64}$'
    then
      raise exception using errcode = '22023', message = 'MANAGED_CLIENT_PROVISIONING_INVALID';
    end if;
    select organization.* into v_client
    from public.organizations as organization
    where organization.status = 'active'
      and organization.id <> v_actor.provider_organization_id
      and organization.name = v_name
      and public.managed_client_provisioning_key(
        'eligible-organization', v_actor.actor_user_id, organization.id,
        pg_catalog.jsonb_build_array(
          organization.name, organization.timezone,
          organization.timezone_confirmed, organization.status
        )::text
      ) = p_existing_organization_key
    for update;
    if not found or exists (
      select 1 from public.managed_service_relationships as relationship
      where relationship.client_organization_id = v_client.id
        and relationship.status = 'active'
    ) then
      raise exception using errcode = '40001', message = 'MANAGED_CLIENT_PROVISIONING_STALE';
    end if;
    update public.organizations set timezone = v_timezone where id = v_client.id;
    update public.organizations set timezone_confirmed = true
    where id = v_client.id returning * into v_client;
  end if;

  update public.organization_client_operations_entitlements
  set enabled = 'client_operations'::public.managed_client_module = any(v_modules)
  where organization_id = v_client.id;

  insert into public.managed_service_relationships(
    provider_organization_id, client_organization_id, scopes
  ) values (
    v_actor.provider_organization_id, v_client.id, v_relationship_scopes
  ) returning * into v_relationship;

  select membership.* into v_execution_membership
  from public.organization_memberships as membership
  where membership.organization_id = v_client.id
    and membership.user_id = v_operator_membership.user_id
  for update;
  if found then
    raise exception using errcode = '42501', message = 'MANAGED_CLIENT_PROVISIONING_MEMBER_CONFLICT';
  end if;
  insert into public.organization_memberships(organization_id, user_id, role, status)
  values (v_client.id, v_operator_membership.user_id, p_effective_role, 'archived')
  returning * into v_execution_membership;

  insert into public.managed_service_operator_assignments(
    relationship_id, provider_organization_id, client_organization_id,
    operator_user_id, provider_membership_id, execution_membership_id,
    effective_role, scopes
  ) values (
    v_relationship.id, v_actor.provider_organization_id, v_client.id,
    v_operator_membership.user_id, v_operator_membership.id,
    v_execution_membership.id, p_effective_role, v_assignment_scopes
  ) returning * into v_assignment;

  update public.managed_service_relationships
  set version = version + 1
  where id = v_relationship.id
  returning * into v_relationship;

  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, action
  ) values (
    'control', v_actor.actor_user_id, v_actor.provider_organization_id,
    v_client.id, v_relationship.id, 'relationship_provisioned'
  ) returning id into v_relationship_event_id;
  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id, action
  ) values (
    'control', v_actor.actor_user_id, v_actor.provider_organization_id,
    v_client.id, v_relationship.id, v_assignment.id, 'operator_assigned'
  ) returning id into v_assignment_event_id;

  insert into public.managed_client_provisionings(
    actor_user_id, provisioner_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id,
    organization_was_created, modules, initial_owner_normalized_email
  ) values (
    v_actor.actor_user_id, v_actor.provisioner_id, v_actor.provider_organization_id,
    v_client.id, v_relationship.id, v_assignment.id,
    p_mode = 'create', v_modules, v_email
  ) returning id into v_provisioning_id;

  v_snapshot := pg_catalog.jsonb_build_object(
    'client_key', public.managed_client_provisioning_key(
      'provisioned-client', v_actor.actor_user_id, v_client.id, v_provisioning_id::text
    ),
    'client_name', v_client.name,
    'relationship_status', v_relationship.status,
    'replayed', false
  );
  insert into public.managed_client_provisioning_operations(
    operation_id, actor_user_id, provisioning_id,
    request_fingerprint_sha256_checksum, result_snapshot
  ) values (
    p_operation_id, v_actor.actor_user_id, v_provisioning_id,
    v_fingerprint, v_snapshot
  );

  return query select
    v_snapshot->>'client_key', v_snapshot->>'client_name',
    (v_snapshot->>'relationship_status')::public.managed_service_relationship_status,
    false;
end
$$;

alter function public.provision_managed_client(
  text, text, text, text, public.managed_client_module[],
  public.managed_service_scope[], text, public.organization_role,
  public.managed_service_scope[], text, uuid
) owner to postgres;
revoke all on function public.provision_managed_client(
  text, text, text, text, public.managed_client_module[],
  public.managed_service_scope[], text, public.organization_role,
  public.managed_service_scope[], text, uuid
) from public, anon, service_role;
grant execute on function public.provision_managed_client(
  text, text, text, text, public.managed_client_module[],
  public.managed_service_scope[], text, public.organization_role,
  public.managed_service_scope[], text, uuid
) to authenticated;

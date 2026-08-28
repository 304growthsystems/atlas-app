-- Initial Client Access Invitations V1. The acceptance secret is returned once,
-- while only its SHA-256 checksum is retained as private server-side evidence.

create type public.client_access_invitation_status as enum (
  'pending', 'accepted', 'revoked'
);

alter table public.managed_client_provisionings
  add constraint managed_client_provisionings_invitation_lineage_key unique (
    id, actor_user_id, provider_organization_id, client_organization_id
  );

create table public.client_access_invitations (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  provisioning_id uuid not null references public.managed_client_provisionings(id),
  organization_id uuid not null references public.organizations(id),
  provider_organization_id uuid not null references public.organizations(id),
  issued_by_user_id uuid not null references auth.users(id),
  provisioner_id uuid not null,
  invited_role public.organization_role not null,
  invited_normalized_email text not null,
  acceptance_secret_sha256_checksum text not null unique,
  status public.client_access_invitation_status not null default 'pending',
  version bigint not null default 1,
  issued_at timestamptz not null default pg_catalog.transaction_timestamp(),
  expires_at timestamptz not null,
  accepted_at timestamptz,
  accepted_by_user_id uuid references auth.users(id),
  revoked_at timestamptz,
  constraint client_access_invitations_provisioning_lineage_fk foreign key (
    provisioning_id, issued_by_user_id, provider_organization_id, organization_id
  ) references public.managed_client_provisionings(
    id, actor_user_id, provider_organization_id, client_organization_id
  ),
  constraint client_access_invitations_provisioner_lineage_fk foreign key (
    provisioner_id, issued_by_user_id, provider_organization_id
  ) references public.platform_managed_client_provisioners(
    id, user_id, provider_organization_id
  ),
  constraint client_access_invitations_role_check check (
    invited_role in ('owner', 'administrator')
  ),
  constraint client_access_invitations_email_check check (
    invited_normalized_email = pg_catalog.lower(
      pg_catalog.btrim(pg_catalog.normalize(invited_normalized_email, 'NFKC'))
    )
    and pg_catalog.char_length(invited_normalized_email) between 3 and 320
    and invited_normalized_email ~ '^[^[:space:]@]+@[^[:space:]@]+$'
  ),
  constraint client_access_invitations_secret_check check (
    acceptance_secret_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint client_access_invitations_expiration_check check (
    expires_at > issued_at and expires_at <= issued_at + interval '7 days'
  ),
  constraint client_access_invitations_version_check check (version >= 1),
  constraint client_access_invitations_state_check check (
    (status = 'pending' and accepted_at is null and accepted_by_user_id is null and revoked_at is null)
    or (status = 'accepted' and accepted_at is not null and accepted_by_user_id is not null and revoked_at is null)
    or (status = 'revoked' and accepted_at is null and accepted_by_user_id is null and revoked_at is not null)
  )
);

create index client_access_invitations_provisioning_idx
  on public.client_access_invitations(provisioning_id, invited_role, issued_at desc);

create table public.client_access_invitation_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  invitation_id uuid not null references public.client_access_invitations(id),
  organization_id uuid not null references public.organizations(id),
  actor_user_id uuid not null references auth.users(id),
  action text not null,
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_access_invitation_events_action_check check (
    action in ('issued', 'accepted', 'revoked')
  )
);

create table public.client_access_invitation_issue_operations (
  operation_id uuid primary key,
  actor_user_id uuid not null references auth.users(id),
  invitation_id uuid not null unique references public.client_access_invitations(id),
  request_fingerprint_sha256_checksum text not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_access_invitation_issue_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint client_access_invitation_issue_operations_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
    and result_snapshot ?& array[
      'invitation_key', 'organization_name', 'invited_role', 'expires_at', 'replayed'
    ]
    and result_snapshot - 'invitation_key' - 'organization_name'
      - 'invited_role' - 'expires_at' - 'replayed' = '{}'::jsonb
  )
);

create table public.client_access_invitation_accept_operations (
  operation_id uuid primary key,
  actor_user_id uuid not null references auth.users(id),
  invitation_id uuid not null references public.client_access_invitations(id),
  membership_id uuid not null references public.organization_memberships(id),
  request_fingerprint_sha256_checksum text not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_access_invitation_accept_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint client_access_invitation_accept_operations_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
    and result_snapshot ?& array[
      'organization_name', 'accepted_role', 'start_path', 'replayed'
    ]
    and result_snapshot - 'organization_name' - 'accepted_role'
      - 'start_path' - 'replayed' = '{}'::jsonb
  )
);

create table public.client_access_invitation_revoke_operations (
  operation_id uuid primary key,
  actor_user_id uuid not null references auth.users(id),
  invitation_id uuid not null references public.client_access_invitations(id),
  request_fingerprint_sha256_checksum text not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_access_invitation_revoke_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint client_access_invitation_revoke_operations_snapshot_check check (
    result_snapshot = '{"status":"revoked","replayed":false}'::jsonb
  )
);

alter table public.client_access_invitations owner to postgres;
alter table public.client_access_invitation_events owner to postgres;
alter table public.client_access_invitation_issue_operations owner to postgres;
alter table public.client_access_invitation_accept_operations owner to postgres;
alter table public.client_access_invitation_revoke_operations owner to postgres;

alter table public.client_access_invitations enable row level security;
alter table public.client_access_invitation_events enable row level security;
alter table public.client_access_invitation_issue_operations enable row level security;
alter table public.client_access_invitation_accept_operations enable row level security;
alter table public.client_access_invitation_revoke_operations enable row level security;

revoke all on table public.client_access_invitations,
  public.client_access_invitation_events,
  public.client_access_invitation_issue_operations,
  public.client_access_invitation_accept_operations,
  public.client_access_invitation_revoke_operations
from public, anon, authenticated, service_role;

comment on table public.client_access_invitations is
  'Private one-time initial Owner or Administrator invitation; plaintext acceptance secrets are never stored.';
comment on table public.client_access_invitation_events is
  'Immutable issuance, acceptance, and revocation evidence without secret material.';

create function public.guard_client_access_invitation_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'DELETE'
    or old.status <> 'pending'
    or new.id is distinct from old.id
    or new.provisioning_id is distinct from old.provisioning_id
    or new.organization_id is distinct from old.organization_id
    or new.provider_organization_id is distinct from old.provider_organization_id
    or new.issued_by_user_id is distinct from old.issued_by_user_id
    or new.provisioner_id is distinct from old.provisioner_id
    or new.invited_role is distinct from old.invited_role
    or new.invited_normalized_email is distinct from old.invited_normalized_email
    or new.acceptance_secret_sha256_checksum is distinct from old.acceptance_secret_sha256_checksum
    or new.issued_at is distinct from old.issued_at
    or new.expires_at is distinct from old.expires_at
    or new.version <> old.version + 1
    or new.status not in ('accepted', 'revoked')
  then
    raise exception using errcode = '55000', message = 'CLIENT_ACCESS_INVITATION_IMMUTABLE';
  end if;
  return new;
end
$$;

create function public.reject_client_access_invitation_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using errcode = '55000', message = 'CLIENT_ACCESS_INVITATION_EVIDENCE_IMMUTABLE';
end
$$;

alter function public.guard_client_access_invitation_mutation() owner to postgres;
alter function public.reject_client_access_invitation_evidence_mutation() owner to postgres;
revoke all on function public.guard_client_access_invitation_mutation(),
  public.reject_client_access_invitation_evidence_mutation()
from public, anon, authenticated, service_role;

create trigger client_access_invitations_guard_mutation
before update or delete on public.client_access_invitations
for each row execute function public.guard_client_access_invitation_mutation();
create trigger client_access_invitation_events_reject_mutation
before update or delete on public.client_access_invitation_events
for each row execute function public.reject_client_access_invitation_evidence_mutation();
create trigger client_access_invitation_issue_operations_reject_mutation
before update or delete on public.client_access_invitation_issue_operations
for each row execute function public.reject_client_access_invitation_evidence_mutation();
create trigger client_access_invitation_accept_operations_reject_mutation
before update or delete on public.client_access_invitation_accept_operations
for each row execute function public.reject_client_access_invitation_evidence_mutation();
create trigger client_access_invitation_revoke_operations_reject_mutation
before update or delete on public.client_access_invitation_revoke_operations
for each row execute function public.reject_client_access_invitation_evidence_mutation();

create function public.client_access_invitation_key(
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
  select 'ica1_' || pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'atlas.initial-client-access.v1', p_domain,
          p_actor_user_id::text, p_entity_id::text, p_version_material
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$$;

alter function public.client_access_invitation_key(text, uuid, uuid, text) owner to postgres;
revoke all on function public.client_access_invitation_key(text, uuid, uuid, text)
from public, anon, authenticated, service_role;

create function public.get_initial_client_access_invitation_candidates()
returns table(
  client_key text,
  organization_name text,
  prepared_owner_email text,
  owner_invitation_status text,
  administrator_invitation_status text
)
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
      'provisioned-client', v_actor.actor_user_id,
      provisioning.client_organization_id, provisioning.id::text
    ),
    organization.name,
    provisioning.initial_owner_normalized_email,
    coalesce((
      select case
        when invitation.status = 'pending' and invitation.expires_at <= pg_catalog.statement_timestamp() then 'expired'
        else invitation.status::text
      end
      from public.client_access_invitations invitation
      where invitation.provisioning_id = provisioning.id
        and invitation.invited_role = 'owner'
      order by invitation.issued_at desc, invitation.id desc limit 1
    ), 'not_issued'),
    coalesce((
      select case
        when invitation.status = 'pending' and invitation.expires_at <= pg_catalog.statement_timestamp() then 'expired'
        else invitation.status::text
      end
      from public.client_access_invitations invitation
      where invitation.provisioning_id = provisioning.id
        and invitation.invited_role = 'administrator'
      order by invitation.issued_at desc, invitation.id desc limit 1
    ), 'not_issued')
  from public.managed_client_provisionings provisioning
  join public.organizations organization
    on organization.id = provisioning.client_organization_id
    and organization.status = 'active'
  join public.managed_service_relationships relationship
    on relationship.id = provisioning.relationship_id
    and relationship.status = 'active'
  where provisioning.actor_user_id = v_actor.actor_user_id
    and provisioning.provider_organization_id = v_actor.provider_organization_id
  order by pg_catalog.lower(organization.name), provisioning.id;
end
$$;

create function public.get_initial_client_access_invitations()
returns table(
  invitation_key text,
  organization_name text,
  invited_role public.organization_role,
  invited_email text,
  effective_status text,
  expires_at timestamptz,
  version bigint
)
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
  select public.client_access_invitation_key(
      'issuer-invitation', v_actor.actor_user_id, invitation.id,
      invitation.provisioning_id::text
    ),
    organization.name,
    invitation.invited_role,
    invitation.invited_normalized_email,
    case
      when invitation.status = 'pending' and invitation.expires_at <= pg_catalog.statement_timestamp() then 'expired'
      else invitation.status::text
    end,
    invitation.expires_at,
    invitation.version
  from public.client_access_invitations invitation
  join public.organizations organization on organization.id = invitation.organization_id
  where invitation.issued_by_user_id = v_actor.actor_user_id
    and invitation.provider_organization_id = v_actor.provider_organization_id
  order by invitation.issued_at desc, invitation.id desc
  limit 100;
end
$$;

alter function public.get_initial_client_access_invitation_candidates() owner to postgres;
alter function public.get_initial_client_access_invitations() owner to postgres;
revoke all on function public.get_initial_client_access_invitation_candidates(),
  public.get_initial_client_access_invitations()
from public, anon, service_role;
grant execute on function public.get_initial_client_access_invitation_candidates(),
  public.get_initial_client_access_invitations()
to authenticated;

create function public.issue_initial_client_access_invitation(
  p_client_key text,
  p_invited_role public.organization_role,
  p_invited_email text,
  p_expires_in_hours integer,
  p_operation_id uuid
)
returns table(
  invitation_key text,
  organization_name text,
  invited_role public.organization_role,
  expires_at timestamptz,
  acceptance_path text,
  replayed boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_provisioning public.managed_client_provisionings;
  v_organization public.organizations;
  v_existing_operation public.client_access_invitation_issue_operations;
  v_invitation public.client_access_invitations;
  v_email text := pg_catalog.lower(
    pg_catalog.btrim(pg_catalog.normalize(p_invited_email, 'NFKC'))
  );
  v_secret text;
  v_secret_checksum text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  if p_client_key is null or p_client_key !~ '^mcp1_[0-9a-f]{64}$'
    or p_invited_role not in ('owner', 'administrator')
    or v_email is null or pg_catalog.char_length(v_email) not between 3 and 320
    or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+$'
    or p_expires_in_hours is null or p_expires_in_hours not between 1 and 168
    or p_operation_id is null
  then
    raise exception using errcode = '22023', message = 'CLIENT_ACCESS_INVITATION_INVALID';
  end if;

  v_fingerprint := public.managed_service_request_fingerprint(
    pg_catalog.jsonb_build_object(
      'client_key', p_client_key, 'invited_role', p_invited_role,
      'invited_email', v_email, 'expires_in_hours', p_expires_in_hours
    )
  );
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text, 0));
  select * into v_existing_operation
  from public.client_access_invitation_issue_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing_operation.actor_user_id <> v_actor.actor_user_id
      or v_existing_operation.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'CLIENT_ACCESS_INVITATION_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing_operation.result_snapshot->>'invitation_key',
      v_existing_operation.result_snapshot->>'organization_name',
      (v_existing_operation.result_snapshot->>'invited_role')::public.organization_role,
      (v_existing_operation.result_snapshot->>'expires_at')::timestamptz,
      null::text,
      true;
    return;
  end if;

  select provisioning.* into v_provisioning
  from public.managed_client_provisionings provisioning
  join public.managed_service_relationships relationship
    on relationship.id = provisioning.relationship_id
    and relationship.status = 'active'
  where provisioning.actor_user_id = v_actor.actor_user_id
    and provisioning.provider_organization_id = v_actor.provider_organization_id
    and public.managed_client_provisioning_key(
      'provisioned-client', v_actor.actor_user_id,
      provisioning.client_organization_id, provisioning.id::text
    ) = p_client_key
  for update of relationship;
  if not found then
    raise exception using errcode = '42501', message = 'CLIENT_ACCESS_INVITATION_NOT_AUTHORIZED';
  end if;
  select * into v_organization from public.organizations
  where id = v_provisioning.client_organization_id and status = 'active'
  for update;
  if not found then
    raise exception using errcode = '55000', message = 'CLIENT_ACCESS_INVITATION_UNAVAILABLE';
  end if;
  if p_invited_role = 'owner' and v_email <> v_provisioning.initial_owner_normalized_email then
    raise exception using errcode = '42501', message = 'CLIENT_ACCESS_INVITATION_IDENTITY_CONFLICT';
  end if;
  if exists (
    select 1 from public.client_access_invitations invitation
    where invitation.provisioning_id = v_provisioning.id
      and invitation.invited_role = p_invited_role
      and (
        invitation.status = 'accepted'
        or (invitation.status = 'pending' and invitation.expires_at > pg_catalog.statement_timestamp())
      )
  ) then
    raise exception using errcode = '23505', message = 'CLIENT_ACCESS_INVITATION_ALREADY_EXISTS';
  end if;

  v_secret := 'aci1_' || pg_catalog.encode(extensions.gen_random_bytes(32), 'hex');
  v_secret_checksum := pg_catalog.encode(
    extensions.digest(pg_catalog.convert_to(v_secret, 'UTF8'), 'sha256'), 'hex'
  );
  insert into public.client_access_invitations(
    provisioning_id, organization_id, provider_organization_id,
    issued_by_user_id, provisioner_id, invited_role, invited_normalized_email,
    acceptance_secret_sha256_checksum, expires_at
  ) values (
    v_provisioning.id, v_provisioning.client_organization_id,
    v_actor.provider_organization_id, v_actor.actor_user_id,
    v_actor.provisioner_id, p_invited_role, v_email,
    v_secret_checksum,
    pg_catalog.transaction_timestamp() + pg_catalog.make_interval(hours => p_expires_in_hours)
  ) returning * into v_invitation;
  insert into public.client_access_invitation_events(
    invitation_id, organization_id, actor_user_id, action
  ) values (v_invitation.id, v_invitation.organization_id, v_actor.actor_user_id, 'issued');

  v_snapshot := pg_catalog.jsonb_build_object(
    'invitation_key', public.client_access_invitation_key(
      'issuer-invitation', v_actor.actor_user_id, v_invitation.id,
      v_invitation.provisioning_id::text
    ),
    'organization_name', v_organization.name,
    'invited_role', v_invitation.invited_role,
    'expires_at', v_invitation.expires_at,
    'replayed', false
  );
  insert into public.client_access_invitation_issue_operations(
    operation_id, actor_user_id, invitation_id,
    request_fingerprint_sha256_checksum, result_snapshot
  ) values (p_operation_id, v_actor.actor_user_id, v_invitation.id, v_fingerprint, v_snapshot);

  return query select
    v_snapshot->>'invitation_key', v_snapshot->>'organization_name',
    (v_snapshot->>'invited_role')::public.organization_role,
    (v_snapshot->>'expires_at')::timestamptz,
    '/invitations/' || v_secret,
    false;
end
$$;

create function public.revoke_initial_client_access_invitation(
  p_invitation_key text,
  p_expected_version bigint,
  p_operation_id uuid
)
returns table(status public.client_access_invitation_status, replayed boolean)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_invitation public.client_access_invitations;
  v_existing_operation public.client_access_invitation_revoke_operations;
  v_fingerprint text;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  if p_invitation_key is null or p_invitation_key !~ '^ica1_[0-9a-f]{64}$'
    or p_expected_version is null or p_expected_version < 1 or p_operation_id is null
  then
    raise exception using errcode = '22023', message = 'CLIENT_ACCESS_INVITATION_INVALID';
  end if;
  v_fingerprint := public.managed_service_request_fingerprint(
    pg_catalog.jsonb_build_object(
      'invitation_key', p_invitation_key, 'expected_version', p_expected_version
    )
  );
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text, 0));
  select * into v_existing_operation
  from public.client_access_invitation_revoke_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing_operation.actor_user_id <> v_actor.actor_user_id
      or v_existing_operation.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'CLIENT_ACCESS_INVITATION_OPERATION_CONFLICT';
    end if;
    return query select 'revoked'::public.client_access_invitation_status, true;
    return;
  end if;
  select invitation.* into v_invitation
  from public.client_access_invitations invitation
  where invitation.issued_by_user_id = v_actor.actor_user_id
    and invitation.provider_organization_id = v_actor.provider_organization_id
    and public.client_access_invitation_key(
      'issuer-invitation', v_actor.actor_user_id, invitation.id,
      invitation.provisioning_id::text
    ) = p_invitation_key
  for update;
  if not found or v_invitation.status <> 'pending'
    or v_invitation.version <> p_expected_version
  then
    raise exception using errcode = '40001', message = 'CLIENT_ACCESS_INVITATION_STALE';
  end if;
  update public.client_access_invitations
  set status = 'revoked', revoked_at = pg_catalog.transaction_timestamp(),
    version = version + 1
  where id = v_invitation.id;
  insert into public.client_access_invitation_events(
    invitation_id, organization_id, actor_user_id, action
  ) values (v_invitation.id, v_invitation.organization_id, v_actor.actor_user_id, 'revoked');
  insert into public.client_access_invitation_revoke_operations(
    operation_id, actor_user_id, invitation_id,
    request_fingerprint_sha256_checksum, result_snapshot
  ) values (
    p_operation_id, v_actor.actor_user_id, v_invitation.id, v_fingerprint,
    '{"status":"revoked","replayed":false}'::jsonb
  );
  return query select 'revoked'::public.client_access_invitation_status, false;
end
$$;

create function public.get_initial_client_access_invitation_preview(
  p_acceptance_secret text
)
returns table(
  invitation_key text,
  organization_name text,
  invited_role public.organization_role,
  expires_at timestamptz,
  version bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_email text;
  v_checksum text;
  v_invitation public.client_access_invitations;
  v_organization public.organizations;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_acceptance_secret is null or p_acceptance_secret !~ '^aci1_[0-9a-f]{64}$' then
    raise exception using errcode = '42501', message = 'CLIENT_ACCESS_INVITATION_UNAVAILABLE';
  end if;
  select pg_catalog.lower(pg_catalog.btrim(pg_catalog.normalize(email, 'NFKC')))
  into v_email from auth.users where id = v_user_id;
  v_checksum := pg_catalog.encode(
    extensions.digest(pg_catalog.convert_to(p_acceptance_secret, 'UTF8'), 'sha256'), 'hex'
  );
  select * into v_invitation from public.client_access_invitations
  where acceptance_secret_sha256_checksum = v_checksum;
  if not found or v_invitation.status <> 'pending'
    or v_invitation.expires_at <= pg_catalog.statement_timestamp()
    or v_invitation.invited_normalized_email <> v_email
    or v_invitation.invited_role not in ('owner', 'administrator')
  then
    raise exception using errcode = '42501', message = 'CLIENT_ACCESS_INVITATION_UNAVAILABLE';
  end if;
  select * into v_organization from public.organizations
  where id = v_invitation.organization_id and status = 'active';
  if not found then
    raise exception using errcode = '42501', message = 'CLIENT_ACCESS_INVITATION_UNAVAILABLE';
  end if;
  return query select public.client_access_invitation_key(
      'invitee-acceptance', v_user_id, v_invitation.id, v_invitation.version::text
    ),
    v_organization.name, v_invitation.invited_role,
    v_invitation.expires_at, v_invitation.version;
end
$$;

create function public.accept_initial_client_access_invitation(
  p_acceptance_secret text,
  p_invitation_key text,
  p_expected_version bigint,
  p_operation_id uuid
)
returns table(
  organization_name text,
  accepted_role public.organization_role,
  start_path text,
  replayed boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_auth_user auth.users;
  v_profile public.profiles;
  v_invitation public.client_access_invitations;
  v_organization public.organizations;
  v_membership public.organization_memberships;
  v_existing_operation public.client_access_invitation_accept_operations;
  v_email text;
  v_checksum text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_display_name text;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_acceptance_secret is null or p_acceptance_secret !~ '^aci1_[0-9a-f]{64}$'
    or p_invitation_key is null or p_invitation_key !~ '^ica1_[0-9a-f]{64}$'
    or p_expected_version is null or p_expected_version < 1
    or p_operation_id is null
  then
    raise exception using errcode = '22023', message = 'CLIENT_ACCESS_INVITATION_INVALID';
  end if;
  select * into v_auth_user from auth.users where id = v_user_id for update;
  if not found or v_auth_user.email is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  v_email := pg_catalog.lower(
    pg_catalog.btrim(pg_catalog.normalize(v_auth_user.email, 'NFKC'))
  );
  v_checksum := pg_catalog.encode(
    extensions.digest(pg_catalog.convert_to(p_acceptance_secret, 'UTF8'), 'sha256'), 'hex'
  );
  v_fingerprint := public.managed_service_request_fingerprint(
    pg_catalog.jsonb_build_object(
      'secret_checksum', v_checksum, 'invitation_key', p_invitation_key,
      'expected_version', p_expected_version
    )
  );
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text, 0));
  select * into v_existing_operation
  from public.client_access_invitation_accept_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing_operation.actor_user_id <> v_user_id
      or v_existing_operation.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'CLIENT_ACCESS_INVITATION_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing_operation.result_snapshot->>'organization_name',
      (v_existing_operation.result_snapshot->>'accepted_role')::public.organization_role,
      v_existing_operation.result_snapshot->>'start_path', true;
    return;
  end if;

  select * into v_invitation from public.client_access_invitations
  where acceptance_secret_sha256_checksum = v_checksum for update;
  if not found or v_invitation.status <> 'pending'
    or v_invitation.expires_at <= pg_catalog.statement_timestamp()
    or v_invitation.invited_normalized_email <> v_email
    or v_invitation.invited_role not in ('owner', 'administrator')
    or v_invitation.version <> p_expected_version
    or public.client_access_invitation_key(
      'invitee-acceptance', v_user_id, v_invitation.id, v_invitation.version::text
    ) <> p_invitation_key
  then
    raise exception using errcode = '42501', message = 'CLIENT_ACCESS_INVITATION_UNAVAILABLE';
  end if;
  select * into v_organization from public.organizations
  where id = v_invitation.organization_id and status = 'active' for update;
  if not found then
    raise exception using errcode = '42501', message = 'CLIENT_ACCESS_INVITATION_UNAVAILABLE';
  end if;
  if exists (
    select 1 from public.organization_memberships membership
    where membership.organization_id = v_invitation.organization_id
      and membership.user_id = v_user_id
  ) then
    raise exception using errcode = '23505', message = 'CLIENT_ACCESS_INVITATION_MEMBERSHIP_CONFLICT';
  end if;
  select * into v_profile from public.profiles where id = v_user_id for update;
  if found and (v_profile.status <> 'active'
    or v_profile.active_managed_service_assignment_id is not null)
  then
    raise exception using errcode = '42501', message = 'CLIENT_ACCESS_INVITATION_PROFILE_CONFLICT';
  end if;

  insert into public.organization_memberships(organization_id, user_id, role, status)
  values (v_invitation.organization_id, v_user_id, v_invitation.invited_role, 'active')
  returning * into v_membership;
  v_display_name := pg_catalog.left(coalesce(
    nullif(pg_catalog.btrim(v_auth_user.raw_user_meta_data->>'display_name'), ''),
    pg_catalog.split_part(v_auth_user.email, '@', 1), 'Client user'
  ), 160);
  insert into public.profiles(
    id, display_name, normalized_email, active_organization_id, status
  ) values (v_user_id, v_display_name, v_email, v_invitation.organization_id, 'active')
  on conflict (id) do update
  set normalized_email = excluded.normalized_email,
    active_organization_id = excluded.active_organization_id,
    updated_at = pg_catalog.transaction_timestamp();
  update public.client_access_invitations
  set status = 'accepted', accepted_at = pg_catalog.transaction_timestamp(),
    accepted_by_user_id = v_user_id, version = version + 1
  where id = v_invitation.id;
  insert into public.client_access_invitation_events(
    invitation_id, organization_id, actor_user_id, action
  ) values (v_invitation.id, v_invitation.organization_id, v_user_id, 'accepted');
  v_snapshot := pg_catalog.jsonb_build_object(
    'organization_name', v_organization.name,
    'accepted_role', v_invitation.invited_role,
    'start_path', '/client-home', 'replayed', false
  );
  insert into public.client_access_invitation_accept_operations(
    operation_id, actor_user_id, invitation_id, membership_id,
    request_fingerprint_sha256_checksum, result_snapshot
  ) values (
    p_operation_id, v_user_id, v_invitation.id, v_membership.id,
    v_fingerprint, v_snapshot
  );
  return query select v_organization.name, v_invitation.invited_role,
    '/client-home'::text, false;
end
$$;

alter function public.issue_initial_client_access_invitation(
  text, public.organization_role, text, integer, uuid
) owner to postgres;
alter function public.revoke_initial_client_access_invitation(text, bigint, uuid) owner to postgres;
alter function public.get_initial_client_access_invitation_preview(text) owner to postgres;
alter function public.accept_initial_client_access_invitation(text, text, bigint, uuid) owner to postgres;

revoke all on function public.issue_initial_client_access_invitation(
  text, public.organization_role, text, integer, uuid
), public.revoke_initial_client_access_invitation(text, bigint, uuid),
  public.get_initial_client_access_invitation_preview(text),
  public.accept_initial_client_access_invitation(text, text, bigint, uuid)
from public, anon, service_role;
grant execute on function public.issue_initial_client_access_invitation(
  text, public.organization_role, text, integer, uuid
), public.revoke_initial_client_access_invitation(text, bigint, uuid),
  public.get_initial_client_access_invitation_preview(text),
  public.accept_initial_client_access_invitation(text, text, bigint, uuid)
to authenticated;

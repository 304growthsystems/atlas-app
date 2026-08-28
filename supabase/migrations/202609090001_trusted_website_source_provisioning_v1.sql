-- Trusted Website Source Provisioning V1. Platform capability holders configure
-- the existing intake registry without exposing internal identifiers or private keys.

alter table public.trusted_website_lead_sources
  add column version integer not null default 1
    check (version > 0);

create unique index trusted_website_lead_sources_external_identity_idx
  on public.trusted_website_lead_sources(
    organization_id, external_system_reference, external_site_reference,
    coalesce(external_form_reference, '')
  );

create table public.trusted_website_lead_source_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  source_id uuid not null references public.trusted_website_lead_sources(id),
  organization_id uuid not null references public.organizations(id),
  actor_user_id uuid not null references public.profiles(id),
  event_type text not null check (
    event_type in ('created', 'reconfigured', 'verification_key_rotated', 'activated', 'deactivated')
  ),
  source_version integer not null check (source_version > 0),
  verification_key_sha256_checksum text not null
    check (verification_key_sha256_checksum ~ '^[0-9a-f]{64}$'),
  safe_configuration_snapshot jsonb not null
    check (pg_catalog.jsonb_typeof(safe_configuration_snapshot) = 'object'),
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint trusted_website_lead_source_events_source_fk
    foreign key (organization_id, source_id)
    references public.trusted_website_lead_sources(organization_id, id),
  constraint trusted_website_lead_source_events_version_key
    unique (source_id, source_version)
);

create table public.trusted_website_lead_source_operations (
  operation_id uuid primary key,
  source_id uuid not null references public.trusted_website_lead_sources(id),
  actor_user_id uuid not null references public.profiles(id),
  request_fingerprint_sha256_checksum text not null
    check (request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'),
  result_snapshot jsonb not null
    check (pg_catalog.jsonb_typeof(result_snapshot) = 'object'),
  completed_at timestamptz not null default pg_catalog.transaction_timestamp()
);

create table public.trusted_website_lead_source_health (
  source_id uuid primary key references public.trusted_website_lead_sources(id),
  last_safe_failure_category text check (
    last_safe_failure_category is null or last_safe_failure_category in (
      'invalid_payload', 'unsupported_schema', 'replay_conflict',
      'routing_unavailable', 'temporary_failure'
    )
  ),
  last_safe_failure_at timestamptz
);

alter table public.trusted_website_lead_source_events owner to postgres;
alter table public.trusted_website_lead_source_operations owner to postgres;
alter table public.trusted_website_lead_source_health owner to postgres;
alter table public.trusted_website_lead_source_events enable row level security;
alter table public.trusted_website_lead_source_operations enable row level security;
alter table public.trusted_website_lead_source_health enable row level security;
revoke all on table public.trusted_website_lead_source_events,
  public.trusted_website_lead_source_operations,
  public.trusted_website_lead_source_health
from public, anon, authenticated, service_role;

create function public.reject_trusted_website_source_evidence_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  raise exception using errcode = '55000', message = 'TRUSTED_SOURCE_INVARIANT_FAILURE';
end
$$;

create trigger trusted_website_source_events_reject_mutation
before update or delete on public.trusted_website_lead_source_events
for each row execute function public.reject_trusted_website_source_evidence_mutation();
create trigger trusted_website_source_operations_reject_mutation
before update or delete on public.trusted_website_lead_source_operations
for each row execute function public.reject_trusted_website_source_evidence_mutation();

create function public.trusted_website_source_control_key(
  p_domain text, p_actor_user_id uuid, p_entity_id uuid, p_version_material text
)
returns text language sql immutable security definer set search_path = '' as $$
  select 'tsp1_' || pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(pg_catalog.jsonb_build_array(
      'atlas.trusted-website-source-provisioning.v1', p_domain,
      p_actor_user_id::text, p_entity_id::text, p_version_material
    )::text, 'UTF8'), 'sha256'
  ), 'hex')
$$;

create function public.trusted_website_source_routing_eligible(
  p_assignment_id uuid, p_relationship_id uuid,
  p_provider_organization_id uuid, p_client_organization_id uuid
)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists(
    select 1
    from public.managed_service_operator_assignments assignment
    join public.managed_service_relationships relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active' and 'sales' = any(relationship.scopes)
    join public.organization_memberships provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = assignment.provider_organization_id
      and provider_membership.user_id = assignment.operator_user_id
      and provider_membership.status = 'active'
    join public.organization_memberships execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = assignment.client_organization_id
      and execution_membership.user_id = assignment.operator_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    join public.profiles profile
      on profile.id = assignment.operator_user_id and profile.status = 'active'
    where assignment.id = p_assignment_id
      and assignment.relationship_id = p_relationship_id
      and assignment.provider_organization_id = p_provider_organization_id
      and assignment.client_organization_id = p_client_organization_id
      and assignment.status = 'active' and 'sales' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
      and assignment.effective_role in ('administrator', 'sales_manager', 'salesperson')
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role
      )
  )
$$;

alter function public.reject_trusted_website_source_evidence_mutation() owner to postgres;
alter function public.trusted_website_source_control_key(text, uuid, uuid, text) owner to postgres;
alter function public.trusted_website_source_routing_eligible(uuid, uuid, uuid, uuid) owner to postgres;
revoke all on function public.reject_trusted_website_source_evidence_mutation(),
  public.trusted_website_source_control_key(text, uuid, uuid, text),
  public.trusted_website_source_routing_eligible(uuid, uuid, uuid, uuid)
from public, anon, authenticated, service_role;

create function public.get_trusted_website_source_target_candidates()
returns table(
  target_key text, organization_name text, routing_owner_name text
)
language plpgsql stable security definer set search_path = '' as $$
declare v_actor record;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  return query
  select public.trusted_website_source_control_key(
      'target', v_actor.actor_user_id, assignment.id,
      pg_catalog.jsonb_build_array(
        relationship.version, assignment.version, relationship.status, assignment.status
      )::text
    ), organization.name,
    coalesce(nullif(pg_catalog.btrim(profile.display_name), ''), 'Routing owner')
  from public.managed_client_provisionings provisioning
  join public.organizations organization
    on organization.id = provisioning.client_organization_id and organization.status = 'active'
  join public.managed_service_relationships relationship
    on relationship.id = provisioning.relationship_id
    and relationship.provider_organization_id = v_actor.provider_organization_id
    and relationship.status = 'active' and 'sales' = any(relationship.scopes)
  join public.managed_service_operator_assignments assignment
    on assignment.relationship_id = relationship.id
    and assignment.provider_organization_id = relationship.provider_organization_id
    and assignment.client_organization_id = relationship.client_organization_id
  join public.profiles profile on profile.id = assignment.operator_user_id
  where public.trusted_website_source_routing_eligible(
    assignment.id, relationship.id, relationship.provider_organization_id,
    relationship.client_organization_id
  )
  order by pg_catalog.lower(organization.name), pg_catalog.lower(coalesce(profile.display_name, ''))
  limit 200;
end
$$;

create function public.get_trusted_website_source_client_candidates()
returns table(client_key text, organization_name text, client_name text)
language plpgsql stable security definer set search_path = '' as $$
declare v_actor record;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  return query
  select public.trusted_website_source_control_key(
      'client', v_actor.actor_user_id, client.id, client.organization_id::text
    ), organization.name, client.name
  from public.managed_client_provisionings provisioning
  join public.organizations organization
    on organization.id = provisioning.client_organization_id and organization.status = 'active'
  join public.clients client
    on client.organization_id = organization.id and client.status = 'active'
  where provisioning.provider_organization_id = v_actor.provider_organization_id
  order by pg_catalog.lower(organization.name), pg_catalog.lower(client.name)
  limit 500;
end
$$;

create function public.get_trusted_website_source_workspace()
returns table(
  source_control_key text, organization_name text, client_name text,
  source_label text, external_system_reference text, external_site_reference text,
  external_form_reference text, accepted_schema_version text,
  verification_key_fingerprint text, source_status text,
  replay_window_seconds integer, max_body_bytes integer, follow_up_days smallint,
  routing_owner_name text, routing_owner_eligible boolean,
  last_accepted_submission_at timestamptz,
  last_safe_failure_category text, last_safe_failure_at timestamptz,
  source_version integer
)
language plpgsql stable security definer set search_path = '' as $$
declare v_actor record;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  return query
  select public.trusted_website_source_control_key(
      'source', v_actor.actor_user_id, source.id, source.version::text
    ), organization.name, client.name, source.source_label,
    source.external_system_reference, source.external_site_reference,
    source.external_form_reference, source.accepted_schema_version,
    'sha256:' || pg_catalog.substr(pg_catalog.encode(
      extensions.digest(source.verification_public_key, 'sha256'), 'hex'
    ), 1, 16), source.status, source.replay_window_seconds,
    source.max_body_bytes, source.follow_up_days,
    coalesce(nullif(pg_catalog.btrim(profile.display_name), ''), 'Routing owner'),
    public.trusted_website_source_routing_eligible(
      source.routing_assignment_id, source.managed_relationship_id,
      source.provider_organization_id, source.organization_id
    ), accepted.last_accepted_at, health.last_safe_failure_category,
    health.last_safe_failure_at, source.version
  from public.trusted_website_lead_sources source
  join public.organizations organization on organization.id = source.organization_id
  left join public.clients client
    on client.organization_id = source.organization_id and client.id = source.client_id
  join public.profiles profile on profile.id = (
    select assignment.operator_user_id
    from public.managed_service_operator_assignments assignment
    where assignment.id = source.routing_assignment_id
  )
  left join lateral (
    select pg_catalog.max(intake.accepted_at) last_accepted_at
    from public.trusted_website_lead_intakes intake where intake.source_id = source.id
  ) accepted on true
  left join public.trusted_website_lead_source_health health on health.source_id = source.id
  where source.provider_organization_id = v_actor.provider_organization_id
  order by pg_catalog.lower(organization.name), pg_catalog.lower(source.source_label)
  limit 500;
end
$$;

alter function public.get_trusted_website_source_target_candidates() owner to postgres;
alter function public.get_trusted_website_source_client_candidates() owner to postgres;
alter function public.get_trusted_website_source_workspace() owner to postgres;
revoke all on function public.get_trusted_website_source_target_candidates(),
  public.get_trusted_website_source_client_candidates(),
  public.get_trusted_website_source_workspace()
from public, anon, service_role;
grant execute on function public.get_trusted_website_source_target_candidates(),
  public.get_trusted_website_source_client_candidates(),
  public.get_trusted_website_source_workspace()
to authenticated;

create function public.configure_trusted_website_lead_source(
  p_mode text, p_source_control_key text, p_expected_version integer,
  p_target_key text, p_client_key text,
  p_external_system_reference text, p_external_site_reference text,
  p_external_form_reference text, p_source_label text,
  p_accepted_schema_version text, p_verification_public_key_base64 text,
  p_status text, p_replay_window_seconds integer, p_max_body_bytes integer,
  p_follow_up_days smallint, p_operation_id uuid
)
returns table(
  source_key text, source_label text, source_status text,
  verification_key_fingerprint text, source_version integer, replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_assignment public.managed_service_operator_assignments;
  v_relationship public.managed_service_relationships; v_client public.clients;
  v_source public.trusted_website_lead_sources;
  v_existing_operation public.trusted_website_lead_source_operations;
  v_public_key bytea; v_key_checksum text; v_previous_key_checksum text;
  v_system text := pg_catalog.btrim(pg_catalog.normalize(p_external_system_reference, 'NFKC'));
  v_site text := pg_catalog.btrim(pg_catalog.normalize(p_external_site_reference, 'NFKC'));
  v_form text := case when p_external_form_reference is null then null
    else pg_catalog.btrim(pg_catalog.normalize(p_external_form_reference, 'NFKC')) end;
  v_label text := pg_catalog.btrim(pg_catalog.normalize(p_source_label, 'NFKC'));
  v_fingerprint text; v_result jsonb; v_event_type text;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();
  if p_mode not in ('create', 'update') or p_operation_id is null
    or p_target_key is null or p_target_key !~ '^tsp1_[0-9a-f]{64}$'
    or (p_client_key is not null and p_client_key !~ '^tsp1_[0-9a-f]{64}$')
    or v_system is null or pg_catalog.char_length(v_system) not between 1 and 120
    or v_site is null or pg_catalog.char_length(v_site) not between 1 and 160
    or (v_form is not null and pg_catalog.char_length(v_form) not between 1 and 120)
    or v_label is null or pg_catalog.char_length(v_label) not between 1 and 80
    or v_system ~ '[<>[:cntrl:]]' or v_site ~ '[<>[:cntrl:]]'
    or v_label ~ '[<>[:cntrl:]]' or coalesce(v_form, '') ~ '[<>[:cntrl:]]'
    or p_accepted_schema_version is distinct from 'atlas.website-lead.v1'
    or p_status not in ('active', 'inactive')
    or p_replay_window_seconds not between 60 and 900
    or p_max_body_bytes not between 1024 and 32768
    or p_follow_up_days not between 0 and 30
    or p_verification_public_key_base64 is null
    or p_verification_public_key_base64 !~ '^[A-Za-z0-9+/]{43}=$'
  then
    raise exception using errcode = '22023', message = 'TRUSTED_SOURCE_CONFIGURATION_INVALID';
  end if;
  begin
    v_public_key := pg_catalog.decode(p_verification_public_key_base64, 'base64');
  exception when others then
    raise exception using errcode = '22023', message = 'TRUSTED_SOURCE_PUBLIC_KEY_INVALID';
  end;
  if pg_catalog.octet_length(v_public_key) <> 32
    or pg_catalog.encode(v_public_key, 'base64') <> p_verification_public_key_base64
  then
    raise exception using errcode = '22023', message = 'TRUSTED_SOURCE_PUBLIC_KEY_INVALID';
  end if;
  v_key_checksum := pg_catalog.encode(extensions.digest(v_public_key, 'sha256'), 'hex');

  v_fingerprint := public.managed_service_request_fingerprint(pg_catalog.jsonb_build_object(
    'mode', p_mode, 'source_control_key', p_source_control_key,
    'expected_version', p_expected_version, 'target_key', p_target_key,
    'client_key', p_client_key, 'system', v_system, 'site', v_site,
    'form', v_form, 'label', v_label, 'schema', p_accepted_schema_version,
    'verification_key_checksum', v_key_checksum, 'status', p_status,
    'replay_window_seconds', p_replay_window_seconds,
    'max_body_bytes', p_max_body_bytes, 'follow_up_days', p_follow_up_days
  ));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text, 0));
  select * into v_existing_operation from public.trusted_website_lead_source_operations
  where operation_id = p_operation_id;
  if found then
    if v_existing_operation.actor_user_id <> v_actor.actor_user_id
      or v_existing_operation.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'TRUSTED_SOURCE_OPERATION_CONFLICT';
    end if;
    return query select null::text,
      v_existing_operation.result_snapshot->>'source_label',
      v_existing_operation.result_snapshot->>'source_status',
      v_existing_operation.result_snapshot->>'verification_key_fingerprint',
      (v_existing_operation.result_snapshot->>'source_version')::integer, true;
    return;
  end if;

  select assignment.* into v_assignment
  from public.managed_client_provisionings provisioning
  join public.managed_service_relationships relationship
    on relationship.id = provisioning.relationship_id
    and relationship.provider_organization_id = v_actor.provider_organization_id
  join public.managed_service_operator_assignments assignment
    on assignment.relationship_id = relationship.id
    and assignment.provider_organization_id = relationship.provider_organization_id
    and assignment.client_organization_id = relationship.client_organization_id
  where public.trusted_website_source_control_key(
      'target', v_actor.actor_user_id, assignment.id,
      pg_catalog.jsonb_build_array(
        relationship.version, assignment.version, relationship.status, assignment.status
      )::text
    ) = p_target_key
    and public.trusted_website_source_routing_eligible(
      assignment.id, relationship.id, relationship.provider_organization_id,
      relationship.client_organization_id
    )
  for update of relationship, assignment;
  if not found then
    raise exception using errcode = '40001', message = 'TRUSTED_SOURCE_ROUTING_STALE';
  end if;
  select * into v_relationship from public.managed_service_relationships
  where id = v_assignment.relationship_id;

  if p_client_key is not null then
    select client.* into v_client from public.clients client
    where client.organization_id = v_assignment.client_organization_id
      and client.status = 'active'
      and public.trusted_website_source_control_key(
        'client', v_actor.actor_user_id, client.id, client.organization_id::text
      ) = p_client_key for share;
    if not found then
      raise exception using errcode = '40001', message = 'TRUSTED_SOURCE_CLIENT_STALE';
    end if;
  end if;

  if p_mode = 'create' then
    if p_source_control_key is not null or p_expected_version is not null then
      raise exception using errcode = '22023', message = 'TRUSTED_SOURCE_CONFIGURATION_INVALID';
    end if;
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      pg_catalog.jsonb_build_array(
        v_assignment.client_organization_id, v_system, v_site, v_form
      )::text, 0
    ));
    if exists(select 1 from public.trusted_website_lead_sources source
      where source.organization_id = v_assignment.client_organization_id
        and source.external_system_reference = v_system
        and source.external_site_reference = v_site
        and source.external_form_reference is not distinct from v_form)
    then
      raise exception using errcode = '23505', message = 'TRUSTED_SOURCE_ALREADY_EXISTS';
    end if;
    insert into public.trusted_website_lead_sources(
      source_key, organization_id, client_id, provider_organization_id,
      managed_relationship_id, routing_assignment_id, external_system_reference,
      external_site_reference, external_form_reference, source_label,
      accepted_schema_version, verification_public_key, status,
      replay_window_seconds, max_body_bytes, follow_up_days
    ) values (
      'wli1_' || pg_catalog.encode(extensions.gen_random_bytes(32), 'hex'),
      v_assignment.client_organization_id, v_client.id,
      v_actor.provider_organization_id, v_relationship.id, v_assignment.id,
      v_system, v_site, v_form, v_label, p_accepted_schema_version,
      v_public_key, p_status, p_replay_window_seconds, p_max_body_bytes,
      p_follow_up_days
    ) returning * into v_source;
    v_event_type := 'created';
  else
    if p_source_control_key is null or p_source_control_key !~ '^tsp1_[0-9a-f]{64}$'
      or p_expected_version is null or p_expected_version < 1
    then
      raise exception using errcode = '22023', message = 'TRUSTED_SOURCE_CONFIGURATION_INVALID';
    end if;
    select source.* into v_source from public.trusted_website_lead_sources source
    where source.provider_organization_id = v_actor.provider_organization_id
      and source.version = p_expected_version
      and public.trusted_website_source_control_key(
        'source', v_actor.actor_user_id, source.id, source.version::text
      ) = p_source_control_key for update;
    if not found then
      raise exception using errcode = '40001', message = 'TRUSTED_SOURCE_CONFIGURATION_STALE';
    end if;
    if v_source.organization_id <> v_assignment.client_organization_id
      or v_source.provider_organization_id <> v_actor.provider_organization_id
      or v_source.managed_relationship_id <> v_relationship.id
    then
      raise exception using errcode = '42501', message = 'TRUSTED_SOURCE_TARGET_IMMUTABLE';
    end if;
    v_previous_key_checksum := pg_catalog.encode(
      extensions.digest(v_source.verification_public_key, 'sha256'), 'hex'
    );
    v_event_type := case
      when v_previous_key_checksum <> v_key_checksum then 'verification_key_rotated'
      when v_source.status <> p_status and p_status = 'active' then 'activated'
      when v_source.status <> p_status then 'deactivated'
      else 'reconfigured' end;
    update public.trusted_website_lead_sources set
      organization_id = v_assignment.client_organization_id,
      client_id = v_client.id, provider_organization_id = v_actor.provider_organization_id,
      managed_relationship_id = v_relationship.id,
      routing_assignment_id = v_assignment.id,
      external_system_reference = v_system, external_site_reference = v_site,
      external_form_reference = v_form, source_label = v_label,
      accepted_schema_version = p_accepted_schema_version,
      verification_public_key = v_public_key, status = p_status,
      replay_window_seconds = p_replay_window_seconds,
      max_body_bytes = p_max_body_bytes, follow_up_days = p_follow_up_days,
      version = version + 1, updated_at = pg_catalog.transaction_timestamp()
    where id = v_source.id returning * into v_source;
  end if;

  insert into public.trusted_website_lead_source_health(source_id)
  values (v_source.id) on conflict (source_id) do nothing;
  insert into public.trusted_website_lead_source_events(
    source_id, organization_id, actor_user_id, event_type, source_version,
    verification_key_sha256_checksum, safe_configuration_snapshot
  ) values (
    v_source.id, v_source.organization_id, v_actor.actor_user_id, v_event_type,
    v_source.version, v_key_checksum,
    pg_catalog.jsonb_build_object(
      'source_label', v_source.source_label, 'source_status', v_source.status,
      'external_system_reference', v_source.external_system_reference,
      'external_site_reference', v_source.external_site_reference,
      'external_form_reference', v_source.external_form_reference,
      'accepted_schema_version', v_source.accepted_schema_version,
      'replay_window_seconds', v_source.replay_window_seconds,
      'max_body_bytes', v_source.max_body_bytes,
      'follow_up_days', v_source.follow_up_days
    )
  );
  v_result := pg_catalog.jsonb_build_object(
    'source_label', v_source.source_label, 'source_status', v_source.status,
    'verification_key_fingerprint', 'sha256:' || pg_catalog.substr(v_key_checksum, 1, 16),
    'source_version', v_source.version
  );
  insert into public.trusted_website_lead_source_operations(
    operation_id, source_id, actor_user_id,
    request_fingerprint_sha256_checksum, result_snapshot
  ) values (p_operation_id, v_source.id, v_actor.actor_user_id, v_fingerprint, v_result);
  return query select case when p_mode = 'create' then v_source.source_key else null end,
    v_source.source_label, v_source.status,
    v_result->>'verification_key_fingerprint', v_source.version, false;
end
$$;

alter function public.configure_trusted_website_lead_source(
  text, text, integer, text, text, text, text, text, text, text, text, text,
  integer, integer, smallint, uuid
) owner to postgres;
revoke all on function public.configure_trusted_website_lead_source(
  text, text, integer, text, text, text, text, text, text, text, text, text,
  integer, integer, smallint, uuid
) from public, anon, service_role;
grant execute on function public.configure_trusted_website_lead_source(
  text, text, integer, text, text, text, text, text, text, text, text, text,
  integer, integer, smallint, uuid
) to authenticated;

create function public.record_trusted_website_lead_source_failure(
  p_source_key text, p_category text
)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_source_key is null or p_source_key !~ '^wli1_[0-9a-f]{64}$'
    or p_category not in (
      'invalid_payload', 'unsupported_schema', 'replay_conflict',
      'routing_unavailable', 'temporary_failure'
    )
  then return; end if;
  update public.trusted_website_lead_source_health health
  set last_safe_failure_category = p_category,
    last_safe_failure_at = pg_catalog.transaction_timestamp()
  from public.trusted_website_lead_sources source
  where source.id = health.source_id and source.source_key = p_source_key;
end
$$;

alter function public.record_trusted_website_lead_source_failure(text, text) owner to postgres;
revoke all on function public.record_trusted_website_lead_source_failure(text, text)
from public, anon, authenticated;
grant execute on function public.record_trusted_website_lead_source_failure(text, text)
to service_role;

comment on function public.configure_trusted_website_lead_source(
  text, text, integer, text, text, text, text, text, text, text, text, text,
  integer, integer, smallint, uuid
) is 'Actor-bound trusted Website source configuration. Accepts only an Ed25519 public key.';

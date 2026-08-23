-- Client Requests and Approvals V1. Requests are authoritative collaboration
-- aggregates; Tasks remain optional internal follow-up only.

create type public.client_request_kind as enum (
  'information', 'asset', 'document', 'approval', 'confirmation'
);
create type public.client_request_state as enum (
  'requested', 'received', 'resolved', 'canceled'
);
create type public.client_request_channel as enum (
  'email', 'phone', 'meeting', 'other'
);
create type public.client_request_sensitivity as enum (
  'standard', 'restricted'
);
create type public.client_request_response_outcome as enum (
  'approved', 'changes_requested', 'declined', 'acknowledged',
  'provided', 'incomplete', 'not_available'
);

create table public.client_requests (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  client_id uuid not null,
  kind public.client_request_kind not null,
  title text not null,
  instructions text not null,
  created_by_membership_id uuid not null,
  responsible_owner_membership_id uuid not null,
  client_contact_id uuid,
  channel public.client_request_channel not null,
  requested_at timestamptz not null default pg_catalog.transaction_timestamp(),
  due_on date,
  sensitivity public.client_request_sensitivity not null default 'standard',
  state public.client_request_state not null default 'requested',
  version bigint not null default 1 check (version > 0),
  response_outcome public.client_request_response_outcome,
  response_note text,
  response_recorded_by_membership_id uuid,
  received_at timestamptz,
  resolved_by_membership_id uuid,
  resolved_at timestamptz,
  canceled_by_membership_id uuid,
  canceled_at timestamptz,
  linked_task_id uuid,
  source_system text,
  source_reference text,
  provider_organization_id uuid,
  managed_relationship_id uuid,
  managed_assignment_id uuid,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_requests_organization_id_key unique (organization_id, id),
  constraint client_requests_client_fk foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint client_requests_creator_fk
    foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_requests_owner_fk
    foreign key (organization_id, responsible_owner_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_requests_contact_fk
    foreign key (organization_id, client_id, client_contact_id)
    references public.advertiser_contacts(organization_id, client_id, id),
  constraint client_requests_response_actor_fk
    foreign key (organization_id, response_recorded_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_requests_resolved_actor_fk
    foreign key (organization_id, resolved_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_requests_canceled_actor_fk
    foreign key (organization_id, canceled_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_requests_task_fk foreign key (organization_id, linked_task_id)
    references public.tasks(organization_id, id),
  constraint client_requests_managed_assignment_fk foreign key (
    managed_assignment_id, managed_relationship_id,
    provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments(
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint client_requests_title_check check (
    title = pg_catalog.btrim(pg_catalog.normalize(title, 'NFKC'))
    and pg_catalog.char_length(title) between 1 and 200
    and title !~ '[<>[:cntrl:]]'
  ),
  constraint client_requests_instructions_check check (
    instructions = pg_catalog.btrim(pg_catalog.normalize(instructions, 'NFKC'))
    and pg_catalog.char_length(instructions) between 1 and 4000
    and instructions !~ '[<>[:cntrl:]]'
  ),
  constraint client_requests_response_note_check check (
    response_note is null or (
      response_note = pg_catalog.btrim(pg_catalog.normalize(response_note, 'NFKC'))
      and pg_catalog.char_length(response_note) between 1 and 4000
      and response_note !~ '[<>[:cntrl:]]'
    )
  ),
  constraint client_requests_source_lineage_check check (
    (source_system is null and source_reference is null) or (
      source_system = pg_catalog.btrim(pg_catalog.normalize(source_system, 'NFKC'))
      and source_reference = pg_catalog.btrim(pg_catalog.normalize(source_reference, 'NFKC'))
      and pg_catalog.char_length(source_system) between 1 and 80
      and pg_catalog.char_length(source_reference) between 1 and 240
      and source_system ~ '^[a-z][a-z0-9_.-]*$'
      and source_reference !~ '[<>[:cntrl:]]'
    )
  ),
  constraint client_requests_provider_lineage_check check (
    (provider_organization_id is null and managed_relationship_id is null
      and managed_assignment_id is null)
    or (provider_organization_id is not null
      and managed_relationship_id is not null
      and managed_assignment_id is not null)
  ),
  constraint client_requests_response_outcome_check check (
    response_outcome is null or
    (kind in ('approval', 'confirmation') and response_outcome in (
      'approved', 'changes_requested', 'declined', 'acknowledged'
    )) or
    (kind in ('information', 'asset', 'document') and response_outcome in (
      'provided', 'incomplete', 'not_available'
    ))
  ),
  constraint client_requests_state_evidence_check check (
    (state = 'requested' and response_outcome is null
      and response_recorded_by_membership_id is null and received_at is null
      and resolved_by_membership_id is null and resolved_at is null
      and canceled_by_membership_id is null and canceled_at is null)
    or (state = 'received' and response_outcome is not null
      and response_recorded_by_membership_id is not null and received_at is not null
      and resolved_by_membership_id is null and resolved_at is null
      and canceled_by_membership_id is null and canceled_at is null)
    or (state = 'resolved' and response_outcome is not null
      and response_recorded_by_membership_id is not null and received_at is not null
      and resolved_by_membership_id is not null and resolved_at is not null
      and canceled_by_membership_id is null and canceled_at is null)
    or (state = 'canceled' and resolved_by_membership_id is null
      and resolved_at is null and canceled_by_membership_id is not null
      and canceled_at is not null)
  )
);

create unique index client_requests_exact_source_lineage_idx
  on public.client_requests(organization_id, source_system, source_reference)
  where source_system is not null;
create index client_requests_client_state_due_idx
  on public.client_requests(organization_id, client_id, state, due_on, requested_at);
create index client_requests_owner_state_idx
  on public.client_requests(
    organization_id, responsible_owner_membership_id, state, requested_at
  );

create table public.client_request_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  client_request_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null check (event_type in (
    'requested', 'response_received', 'resolved', 'canceled'
  )),
  previous_state public.client_request_state,
  current_state public.client_request_state not null,
  request_version bigint not null check (request_version > 0),
  response_outcome public.client_request_response_outcome,
  response_note text,
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_request_events_request_fk
    foreign key (organization_id, client_request_id)
    references public.client_requests(organization_id, id),
  constraint client_request_events_actor_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_request_events_lineage_key
    unique (organization_id, client_request_id, id),
  constraint client_request_events_transition_check check (
    (event_type = 'requested' and previous_state is null
      and current_state = 'requested' and request_version = 1)
    or (event_type = 'response_received' and previous_state = 'requested'
      and current_state = 'received')
    or (event_type = 'resolved' and previous_state = 'received'
      and current_state = 'resolved')
    or (event_type = 'canceled' and previous_state in ('requested', 'received')
      and current_state = 'canceled')
  )
);

create table public.client_request_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  client_request_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  operation_type text not null check (operation_type in (
    'create_request', 'record_response', 'resolve_request', 'cancel_request'
  )),
  request_fingerprint_sha256_checksum text not null check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  client_request_event_id uuid not null,
  result_snapshot jsonb not null check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  ),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_request_operations_pkey primary key (
    organization_id, operation_id
  ),
  constraint client_request_operations_request_fk
    foreign key (organization_id, client_request_id)
    references public.client_requests(organization_id, id),
  constraint client_request_operations_event_fk
    foreign key (organization_id, client_request_id, client_request_event_id)
    references public.client_request_events(
      organization_id, client_request_id, id
    ),
  constraint client_request_operations_event_key unique (client_request_event_id)
);

create function public.reject_client_request_evidence_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  raise exception using errcode = '55000', message = 'CLIENT_REQUEST_EVIDENCE_IMMUTABLE';
end
$$;

create function public.guard_client_request_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if pg_catalog.current_setting('atlas.client_request_mutation', true)
    is distinct from 'allowed'
  then
    raise exception using errcode = '55000', message = 'CLIENT_REQUEST_MUTATION_REQUIRES_COMMAND';
  end if;
  if old.organization_id is distinct from new.organization_id
    or old.client_id is distinct from new.client_id
    or old.kind is distinct from new.kind
    or old.title is distinct from new.title
    or old.instructions is distinct from new.instructions
    or old.created_by_membership_id is distinct from new.created_by_membership_id
    or old.responsible_owner_membership_id is distinct from new.responsible_owner_membership_id
    or old.client_contact_id is distinct from new.client_contact_id
    or old.channel is distinct from new.channel
    or old.requested_at is distinct from new.requested_at
    or old.due_on is distinct from new.due_on
    or old.sensitivity is distinct from new.sensitivity
    or old.linked_task_id is distinct from new.linked_task_id
    or old.source_system is distinct from new.source_system
    or old.source_reference is distinct from new.source_reference
    or old.provider_organization_id is distinct from new.provider_organization_id
    or old.managed_relationship_id is distinct from new.managed_relationship_id
    or old.managed_assignment_id is distinct from new.managed_assignment_id
    or old.created_at is distinct from new.created_at
    or new.version <> old.version + 1
    or (old.state, new.state) not in (
      ('requested', 'received'), ('requested', 'canceled'),
      ('received', 'resolved'), ('received', 'canceled')
    )
  then
    raise exception using errcode = '55000', message = 'CLIENT_REQUEST_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

create trigger client_requests_guard_mutation before update or delete
on public.client_requests for each row execute function public.guard_client_request_mutation();
create trigger client_request_events_reject_mutation before update or delete
on public.client_request_events for each row execute function public.reject_client_request_evidence_mutation();
create trigger client_request_operations_reject_mutation before update or delete
on public.client_request_operations for each row execute function public.reject_client_request_evidence_mutation();

create function public.client_request_command_fingerprint(p_request jsonb)
returns text language sql immutable security definer set search_path = '' as $$
  select pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(p_request::text, 'UTF8'), 'sha256'
  ), 'hex')
$$;

create function public.canonical_client_request_text(
  p_value text, p_max_length integer, p_required boolean
)
returns text language plpgsql immutable security definer set search_path = '' as $$
declare v_value text;
begin
  v_value := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
  if p_value is null or p_max_length is null or p_max_length < 1
    or (p_required and coalesce(v_value, '') = '')
    or (not p_required and v_value = '')
    or pg_catalog.char_length(v_value) > p_max_length
    or v_value ~ '[<>[:cntrl:]]'
    or v_value ~ U&'[\00AD\061C\200B-\200F\202A-\202E\2060-\206F\FEFF\FFF9-\FFFB]'
    or v_value ~* '(password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)[[:space:]]*[:=]'
    or v_value ~ '(^|[^0-9])[0-9][0-9 -]{11,23}[0-9]([^0-9]|$)'
    or v_value ~ '(^|[^A-Za-z0-9])(sk|pk|rk)_[A-Za-z0-9_-]{16,}'
    or v_value ~ 'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'
  then
    raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

create function public.resolve_client_request_actor_context(p_org_id uuid)
returns table(
  actor_user_id uuid, actor_membership_id uuid,
  actor_role public.organization_role, is_provider boolean,
  provider_organization_id uuid, managed_relationship_id uuid,
  managed_assignment_id uuid
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_user_id uuid := auth.uid(); v_managed record;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
  end if;
  return query
  select profile.id, membership.id, membership.role, false,
    null::uuid, null::uuid, null::uuid
  from public.profiles as profile
  join public.organization_memberships as membership
    on membership.user_id = profile.id
    and membership.organization_id = profile.active_organization_id
    and membership.status = 'active'
    and membership.role in ('owner', 'administrator')
  join public.organizations as organization
    on organization.id = membership.organization_id and organization.status = 'active'
  where profile.id = v_user_id and profile.status = 'active'
    and profile.active_organization_id = p_org_id
    and profile.active_managed_service_assignment_id is null
  for share of profile, membership, organization;
  if found then return; end if;

  select * into v_managed
  from public.resolve_active_managed_service_context(p_org_id, 'client_requests');
  if v_managed.effective_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson'
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  return query select v_managed.actor_user_id,
    v_managed.execution_membership_id, v_managed.effective_role, true,
    v_managed.provider_organization_id, v_managed.relationship_id,
    v_managed.assignment_id;
end
$$;

create function public.client_request_key(
  p_actor_user_id uuid, p_request_id uuid, p_organization_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'client-request', p_actor_user_id, p_request_id, p_organization_id
  )
$$;

create function public.create_client_request(
  p_org_id uuid,
  p_client_id uuid,
  p_kind public.client_request_kind,
  p_title text,
  p_instructions text,
  p_responsible_owner_membership_id uuid,
  p_client_contact_id uuid,
  p_channel public.client_request_channel,
  p_due_on date,
  p_sensitivity public.client_request_sensitivity,
  p_linked_task_id uuid,
  p_source_system text,
  p_source_reference text,
  p_operation_id uuid
)
returns table(request_key text, request_state public.client_request_state,
  request_version bigint, replayed boolean)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_request public.client_requests; v_existing public.client_request_operations;
  v_title text; v_instructions text; v_source_system text; v_source_reference text;
  v_fingerprint text; v_event_id uuid; v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_request_actor_context(p_org_id);
  if not v_actor.is_provider or p_client_id is null or p_kind is null
    or p_channel is null or p_sensitivity is null
    or p_responsible_owner_membership_id is null or p_operation_id is null
    or p_linked_task_id is not null
    or ((p_source_system is null) <> (p_source_reference is null))
  then
    raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
  end if;
  v_title := public.canonical_client_request_text(p_title, 200, true);
  v_instructions := public.canonical_client_request_text(p_instructions, 4000, true);
  if p_source_system is not null then
    v_source_system := public.canonical_client_request_text(
      pg_catalog.lower(p_source_system), 80, true
    );
    v_source_reference := public.canonical_client_request_text(
      p_source_reference, 240, true
    );
    if v_source_system !~ '^[a-z][a-z0-9_.-]*$' then
      raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
    end if;
  end if;
  v_fingerprint := public.client_request_command_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.client-request-command.v1', 'create_request', p_org_id, p_client_id,
    p_kind, v_title, v_instructions, p_responsible_owner_membership_id,
    p_client_contact_id, p_channel, p_due_on, p_sensitivity, p_linked_task_id,
    v_source_system, v_source_reference
  ));
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing from public.client_request_operations
  where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.operation_type <> 'create_request'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'CLIENT_REQUEST_OPERATION_CONFLICT';
    end if;
    return query select v_existing.result_snapshot->>'request_key',
      (v_existing.result_snapshot->>'request_state')::public.client_request_state,
      (v_existing.result_snapshot->>'request_version')::bigint, true;
    return;
  end if;
  if v_source_system is not null then
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      p_org_id::text || ':' || v_source_system || ':' || v_source_reference, 0
    ));
    if exists (select 1 from public.client_requests
      where organization_id = p_org_id and source_system = v_source_system
        and source_reference = v_source_reference)
    then
      raise exception using errcode = '23505', message = 'CLIENT_REQUEST_SOURCE_CONFLICT';
    end if;
  end if;
  if not exists (select 1 from public.clients
    where organization_id = p_org_id and id = p_client_id and status = 'active')
    or not exists (select 1 from public.organization_memberships as owner_membership
      where owner_membership.organization_id = p_org_id
        and owner_membership.id = p_responsible_owner_membership_id
        and owner_membership.role <> 'advertiser'
        and (
          owner_membership.status = 'active'
          or exists (
            select 1
            from public.managed_service_operator_assignments as owner_assignment
            join public.managed_service_relationships as owner_relationship
              on owner_relationship.id = owner_assignment.relationship_id
              and owner_relationship.client_organization_id = p_org_id
              and owner_relationship.status = 'active'
              and 'client_requests' = any(owner_relationship.scopes)
            where owner_assignment.execution_membership_id = owner_membership.id
              and owner_assignment.status = 'active'
              and 'client_requests' = any(owner_assignment.scopes)
              and owner_assignment.scopes <@ owner_relationship.scopes
          )
        ))
    or (p_client_contact_id is not null and not exists (
      select 1 from public.advertiser_contacts where organization_id = p_org_id
        and client_id = p_client_id and id = p_client_contact_id and status = 'active'
    ))
    or (p_linked_task_id is not null and not exists (
      select 1 from public.tasks where organization_id = p_org_id
        and id = p_linked_task_id
    ))
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  insert into public.client_requests(
    organization_id, client_id, kind, title, instructions,
    created_by_membership_id, responsible_owner_membership_id,
    client_contact_id, channel, due_on, sensitivity, linked_task_id,
    source_system, source_reference, provider_organization_id,
    managed_relationship_id, managed_assignment_id
  ) values (
    p_org_id, p_client_id, p_kind, v_title, v_instructions,
    v_actor.actor_membership_id, p_responsible_owner_membership_id,
    p_client_contact_id, p_channel, p_due_on, p_sensitivity, p_linked_task_id,
    v_source_system, v_source_reference, v_actor.provider_organization_id,
    v_actor.managed_relationship_id, v_actor.managed_assignment_id
  ) returning * into v_request;
  insert into public.client_request_events(
    organization_id, client_request_id, actor_membership_id, event_type,
    previous_state, current_state, request_version
  ) values (p_org_id, v_request.id, v_actor.actor_membership_id, 'requested',
    null, 'requested', 1) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object(
    'request_key', public.client_request_key(v_actor.actor_user_id, v_request.id, p_org_id),
    'request_state', v_request.state, 'request_version', v_request.version
  );
  insert into public.client_request_operations(
    organization_id, operation_id, client_request_id, actor_user_id,
    operation_type, request_fingerprint_sha256_checksum,
    client_request_event_id, result_snapshot
  ) values (p_org_id, p_operation_id, v_request.id, v_actor.actor_user_id,
    'create_request', v_fingerprint, v_event_id, v_snapshot);
  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id, scope, action
  ) values ('delegated_mutation', v_actor.actor_user_id,
    v_actor.provider_organization_id, p_org_id, v_actor.managed_relationship_id,
    v_actor.managed_assignment_id, 'client_requests', 'create_request');
  return query select v_snapshot->>'request_key', v_request.state,
    v_request.version, false;
end
$$;

create function public.transition_client_request(
  p_org_id uuid,
  p_request_key text,
  p_action text,
  p_response_outcome public.client_request_response_outcome,
  p_response_note text,
  p_operation_id uuid,
  p_expected_version bigint
)
returns table(request_key text, request_state public.client_request_state,
  request_version bigint, replayed boolean)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_request public.client_requests; v_existing public.client_request_operations;
  v_note text; v_fingerprint text; v_event_id uuid; v_snapshot jsonb;
  v_target public.client_request_state; v_event_type text;
begin
  select * into v_actor from public.resolve_client_request_actor_context(p_org_id);
  if p_request_key is null or p_request_key !~ '^msp1_[0-9a-f]{64}$'
    or p_action not in ('record_response', 'resolve_request', 'cancel_request')
    or p_operation_id is null or p_expected_version is null
    or (not v_actor.is_provider and p_action <> 'record_response')
  then
    raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
  end if;
  if p_response_note is not null then
    v_note := public.canonical_client_request_text(p_response_note, 4000, true);
  end if;
  if p_action = 'record_response' then
    if p_response_outcome is null then
      raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
    end if;
    v_target := 'received'; v_event_type := 'response_received';
  elsif p_action = 'resolve_request' then
    if p_response_outcome is not null or v_note is not null then
      raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
    end if;
    v_target := 'resolved'; v_event_type := 'resolved';
  else
    if p_response_outcome is not null or v_note is not null then
      raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
    end if;
    v_target := 'canceled'; v_event_type := 'canceled';
  end if;
  v_fingerprint := public.client_request_command_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.client-request-command.v1', p_action, p_request_key,
    p_response_outcome, v_note, p_expected_version
  ));
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing from public.client_request_operations
  where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.operation_type <> p_action
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'CLIENT_REQUEST_OPERATION_CONFLICT';
    end if;
    return query select v_existing.result_snapshot->>'request_key',
      (v_existing.result_snapshot->>'request_state')::public.client_request_state,
      (v_existing.result_snapshot->>'request_version')::bigint, true;
    return;
  end if;
  select request.* into v_request from public.client_requests as request
  where request.organization_id = p_org_id
    and public.client_request_key(v_actor.actor_user_id, request.id, p_org_id) = p_request_key
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if not public.client_request_can_see_detail(
    v_request.sensitivity, v_actor.actor_role, v_actor.is_provider,
    v_actor.actor_membership_id, v_actor.managed_assignment_id,
    v_request.created_by_membership_id, v_request.responsible_owner_membership_id,
    v_request.managed_assignment_id
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_request.version <> p_expected_version then
    raise exception using errcode = '40001', message = 'CLIENT_REQUEST_STALE_VERSION';
  end if;
  if (p_action = 'record_response' and v_request.state <> 'requested')
    or (p_action = 'resolve_request' and v_request.state <> 'received')
    or (p_action = 'cancel_request' and v_request.state not in ('requested', 'received'))
    or (p_action = 'record_response' and (
      (v_request.kind in ('approval', 'confirmation') and p_response_outcome not in (
        'approved', 'changes_requested', 'declined', 'acknowledged'
      )) or (v_request.kind in ('information', 'asset', 'document')
        and p_response_outcome not in ('provided', 'incomplete', 'not_available'))
    ))
  then
    raise exception using errcode = '55000', message = 'CLIENT_REQUEST_INVALID_TRANSITION';
  end if;
  if not v_actor.is_provider and v_request.client_contact_id is not null
    and not exists (select 1 from public.advertiser_contacts as contact
      where contact.organization_id = p_org_id and contact.id = v_request.client_contact_id
        and contact.client_id = v_request.client_id and contact.status = 'active')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  perform pg_catalog.set_config('atlas.client_request_mutation', 'allowed', true);
  update public.client_requests set
    state = v_target, version = version + 1,
    response_outcome = case when p_action = 'record_response' then p_response_outcome else response_outcome end,
    response_note = case when p_action = 'record_response' then v_note else response_note end,
    response_recorded_by_membership_id = case when p_action = 'record_response' then v_actor.actor_membership_id else response_recorded_by_membership_id end,
    received_at = case when p_action = 'record_response' then pg_catalog.transaction_timestamp() else received_at end,
    resolved_by_membership_id = case when p_action = 'resolve_request' then v_actor.actor_membership_id else null end,
    resolved_at = case when p_action = 'resolve_request' then pg_catalog.transaction_timestamp() else null end,
    canceled_by_membership_id = case when p_action = 'cancel_request' then v_actor.actor_membership_id else null end,
    canceled_at = case when p_action = 'cancel_request' then pg_catalog.transaction_timestamp() else null end,
    updated_at = pg_catalog.transaction_timestamp()
  where organization_id = p_org_id and id = v_request.id returning * into v_request;
  perform pg_catalog.set_config('atlas.client_request_mutation', '', true);
  insert into public.client_request_events(
    organization_id, client_request_id, actor_membership_id, event_type,
    previous_state, current_state, request_version, response_outcome, response_note
  ) values (p_org_id, v_request.id, v_actor.actor_membership_id, v_event_type,
    case when p_action = 'record_response' then 'requested'::public.client_request_state
      else case when p_action = 'resolve_request' then 'received'::public.client_request_state
      else (case when v_request.response_outcome is null then 'requested' else 'received' end)::public.client_request_state end end,
    v_target, v_request.version,
    case when p_action = 'record_response' then p_response_outcome else null end,
    case when p_action = 'record_response' then v_note else null end
  ) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object('request_key', p_request_key,
    'request_state', v_request.state, 'request_version', v_request.version);
  insert into public.client_request_operations(
    organization_id, operation_id, client_request_id, actor_user_id,
    operation_type, request_fingerprint_sha256_checksum,
    client_request_event_id, result_snapshot
  ) values (p_org_id, p_operation_id, v_request.id, v_actor.actor_user_id,
    p_action, v_fingerprint, v_event_id, v_snapshot);
  if v_actor.is_provider then
    insert into public.managed_service_events(
      event_kind, actor_user_id, provider_organization_id,
      client_organization_id, relationship_id, assignment_id, scope, action
    ) values ('delegated_mutation', v_actor.actor_user_id,
      v_actor.provider_organization_id, p_org_id, v_actor.managed_relationship_id,
      v_actor.managed_assignment_id, 'client_requests', p_action);
  end if;
  return query select p_request_key, v_request.state, v_request.version, false;
end
$$;

create function public.client_request_can_see_detail(
  p_sensitivity public.client_request_sensitivity,
  p_actor_role public.organization_role,
  p_is_provider boolean,
  p_actor_membership_id uuid,
  p_actor_assignment_id uuid,
  p_creator_membership_id uuid,
  p_owner_membership_id uuid,
  p_request_assignment_id uuid
)
returns boolean language sql immutable security definer set search_path = '' as $$
  select p_sensitivity = 'standard'
    or (not p_is_provider and p_actor_role in ('owner', 'administrator'))
    or p_actor_role in ('owner', 'administrator', 'sales_manager')
    or p_actor_membership_id in (p_creator_membership_id, p_owner_membership_id)
    or p_actor_assignment_id = p_request_assignment_id
$$;

create function public.get_client_request_360(
  p_org_id uuid, p_client_id uuid, p_limit integer default 100
)
returns table(
  request_key text, request_state public.client_request_state,
  request_kind public.client_request_kind, title text, instructions text,
  response_outcome public.client_request_response_outcome, response_note text,
  sensitivity public.client_request_sensitivity, channel public.client_request_channel,
  due_on date, requested_at timestamptz, updated_at timestamptz,
  detail_redacted boolean, evaluated_request_count integer,
  is_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_count integer;
begin
  if p_client_id is null or p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_client_request_actor_context(p_org_id);
  if not exists (select 1 from public.clients where organization_id = p_org_id
    and id = p_client_id and status <> 'archived')
  then raise exception using errcode = '42501', message = 'NOT_AUTHORIZED'; end if;
  select pg_catalog.count(*)::integer into v_count from public.client_requests
    where organization_id = p_org_id and client_id = p_client_id;
  return query
  select public.client_request_key(v_actor.actor_user_id, request.id, p_org_id),
    request.state, request.kind,
    case when visible.allowed then request.title else 'Restricted request' end,
    case when visible.allowed then request.instructions else null end,
    case when visible.allowed then request.response_outcome else null end,
    case when visible.allowed then request.response_note else null end,
    request.sensitivity, request.channel, request.due_on, request.requested_at,
    request.updated_at, not visible.allowed, v_count, v_count > p_limit, true
  from public.client_requests as request
  cross join lateral (select public.client_request_can_see_detail(
    request.sensitivity, v_actor.actor_role, v_actor.is_provider,
    v_actor.actor_membership_id, v_actor.managed_assignment_id,
    request.created_by_membership_id, request.responsible_owner_membership_id,
    request.managed_assignment_id
  ) as allowed) as visible
  where request.organization_id = p_org_id and request.client_id = p_client_id
  order by request.requested_at desc, request.id limit p_limit;
end
$$;

create function public.get_client_request_focus(p_org_id uuid, p_request_key text)
returns table(
  request_key text, request_state public.client_request_state,
  request_kind public.client_request_kind, title text, instructions text,
  response_outcome public.client_request_response_outcome, response_note text,
  sensitivity public.client_request_sensitivity, channel public.client_request_channel,
  due_on date, requested_at timestamptz, updated_at timestamptz,
  request_version bigint, detail_redacted boolean,
  can_record_response boolean, can_resolve boolean, can_cancel boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  if p_request_key is null or p_request_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into v_actor from public.resolve_client_request_actor_context(p_org_id);
  return query
  select p_request_key, request.state, request.kind,
    case when visible.allowed then request.title else 'Restricted request' end,
    case when visible.allowed then request.instructions else null end,
    case when visible.allowed then request.response_outcome else null end,
    case when visible.allowed then request.response_note else null end,
    request.sensitivity, request.channel, request.due_on, request.requested_at,
    request.updated_at, request.version, not visible.allowed,
    visible.allowed and request.state = 'requested',
    visible.allowed and v_actor.is_provider and request.state = 'received',
    visible.allowed and v_actor.is_provider and request.state in ('requested', 'received')
  from public.client_requests as request
  cross join lateral (select public.client_request_can_see_detail(
    request.sensitivity, v_actor.actor_role, v_actor.is_provider,
    v_actor.actor_membership_id, v_actor.managed_assignment_id,
    request.created_by_membership_id, request.responsible_owner_membership_id,
    request.managed_assignment_id
  ) as allowed) as visible
  where request.organization_id = p_org_id
    and public.client_request_key(
      v_actor.actor_user_id, request.id, p_org_id
    ) = p_request_key;
end
$$;

create function public.get_client_request_attention(
  p_org_id uuid, p_limit integer default 100
)
returns table(
  item_key text, queue_code text, urgency_code text, client_name text,
  title text, reason text, due_on date, detail_redacted boolean,
  evaluated_request_count integer, is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_count integer; v_local_today date; v_timezone_complete boolean;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_client_request_actor_context(p_org_id);
  select case when organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names where name = organization.timezone
    ) then pg_catalog.timezone(organization.timezone, pg_catalog.statement_timestamp())::date end,
    organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names where name = organization.timezone
    ) into v_local_today, v_timezone_complete
  from public.organizations as organization where organization.id = p_org_id;
  select pg_catalog.count(*)::integer into v_count from public.client_requests
    where organization_id = p_org_id and state in ('requested', 'received');
  return query select
    public.client_request_key(v_actor.actor_user_id, request.id, p_org_id),
    case when request.state = 'requested' then 'waiting_on_client'
      else 'human_review_required' end,
    case when request.state = 'requested' and request.due_on < v_local_today
      then 'urgent' else 'standard' end,
    coalesce(public.command_center_safe_label(client.name), 'Client'),
    case when visible.allowed then request.title else 'Restricted request' end,
    case when request.state = 'requested' then 'Waiting on Client'
      else 'Client response requires human review' end,
    request.due_on, not visible.allowed, v_count, v_count > p_limit,
    v_timezone_complete and v_count <= p_limit
  from public.client_requests as request
  join public.clients as client on client.organization_id = request.organization_id
    and client.id = request.client_id
  cross join lateral (select public.client_request_can_see_detail(
    request.sensitivity, v_actor.actor_role, v_actor.is_provider,
    v_actor.actor_membership_id, v_actor.managed_assignment_id,
    request.created_by_membership_id, request.responsible_owner_membership_id,
    request.managed_assignment_id
  ) as allowed) as visible
  where request.organization_id = p_org_id and request.state in ('requested', 'received')
  order by case when request.state = 'requested' and request.due_on < v_local_today
    then 0 when request.state = 'received' then 1 else 2 end,
    request.due_on nulls last, request.requested_at, request.id limit p_limit;
  if not found then
    return query select null::text, null::text, null::text, null::text,
      null::text, null::text, null::date, null::boolean,
      v_count, false, v_timezone_complete;
  end if;
end
$$;

create function public.get_managed_client_request_portfolio(p_limit integer default 100)
returns table(
  item_key text, queue_code text, urgency_code text,
  managed_client_name text, client_name text, title text, reason text,
  due_on date, detail_redacted boolean, evaluated_relationship_count integer,
  evaluated_request_count integer, is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_user_id uuid := auth.uid(); v_provider_id uuid; v_provider_membership_id uuid;
begin
  if v_user_id is null then raise exception using errcode = '28000', message = 'AUTH_REQUIRED'; end if;
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'CLIENT_REQUEST_INVALID_INPUT';
  end if;
  select organization.id, membership.id into v_provider_id, v_provider_membership_id
  from public.profiles as profile
  join public.organizations as organization on organization.id = profile.active_organization_id
    and organization.status = 'active'
  join public.organization_memberships as membership
    on membership.organization_id = organization.id and membership.user_id = profile.id
    and membership.status = 'active' and membership.role <> 'advertiser'
  where profile.id = v_user_id and profile.status = 'active'
    and profile.active_managed_service_assignment_id is null
  for share of profile, organization, membership;
  if v_provider_id is null then raise exception using errcode = '42501', message = 'NOT_AUTHORIZED'; end if;
  return query
  with authorized as materialized (
    select assignment.id as assignment_id, assignment.execution_membership_id,
      assignment.effective_role, relationship.id as relationship_id,
      relationship.client_organization_id, organization.name as managed_client_name,
      case when organization.timezone_confirmed and exists (
        select 1 from pg_catalog.pg_timezone_names where name = organization.timezone
      ) then pg_catalog.timezone(organization.timezone, pg_catalog.statement_timestamp())::date end as local_today,
      organization.timezone_confirmed and exists (
        select 1 from pg_catalog.pg_timezone_names where name = organization.timezone
      ) as timezone_complete
    from public.managed_service_operator_assignments as assignment
    join public.managed_service_relationships as relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active' and 'client_requests' = any(relationship.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations as organization on organization.id = relationship.client_organization_id
      and organization.status = 'active'
    join public.organization_memberships as execution on execution.id = assignment.execution_membership_id
      and execution.organization_id = relationship.client_organization_id
      and execution.user_id = v_user_id and execution.status = 'archived'
      and execution.role = assignment.effective_role
    where assignment.operator_user_id = v_user_id
      and assignment.provider_organization_id = v_provider_id
      and assignment.provider_membership_id = v_provider_membership_id
      and assignment.status = 'active' and 'client_requests' = any(assignment.scopes)
  ), counts as materialized (
    select (select pg_catalog.count(*)::integer from authorized) as relationship_count,
      pg_catalog.count(request.*)::integer as request_count,
      pg_catalog.bool_and(authorized.timezone_complete) as timezone_complete
    from authorized left join public.client_requests as request
      on request.organization_id = authorized.client_organization_id
      and request.state in ('requested', 'received')
  ), candidates as materialized (
    select request.*, authorized.assignment_id, authorized.effective_role,
      authorized.execution_membership_id, authorized.managed_client_name,
      authorized.local_today, client.name as client_name
    from authorized join public.client_requests as request
      on request.organization_id = authorized.client_organization_id
      and request.state in ('requested', 'received')
    join public.clients as client on client.organization_id = request.organization_id
      and client.id = request.client_id
  ), output_rows as (
  select public.client_request_key(v_user_id, candidate.id, candidate.organization_id),
    case when candidate.state = 'requested' then 'waiting_on_client'
      else 'human_review_required' end,
    case when candidate.state = 'requested' and candidate.due_on < candidate.local_today
      then 'urgent' else 'standard' end,
    coalesce(public.command_center_safe_label(candidate.managed_client_name), 'Managed client'),
    coalesce(public.command_center_safe_label(candidate.client_name), 'Client'),
    case when visible.allowed then candidate.title else 'Restricted request' end,
    case when candidate.state = 'requested' then 'Waiting on Client'
      else 'Client response requires human review' end,
    candidate.due_on, not visible.allowed, counts.relationship_count,
    counts.request_count, counts.request_count > p_limit,
    coalesce(counts.timezone_complete, true) and counts.request_count <= p_limit
  from candidates as candidate cross join counts
  cross join lateral (select public.client_request_can_see_detail(
    candidate.sensitivity, candidate.effective_role, true,
    candidate.execution_membership_id, candidate.assignment_id,
    candidate.created_by_membership_id, candidate.responsible_owner_membership_id,
    candidate.managed_assignment_id
  ) as allowed) as visible
  union all
  select null::text, null::text, null::text, null::text, null::text,
    null::text, null::text, null::date, null::boolean,
    counts.relationship_count, counts.request_count, false,
    coalesce(counts.timezone_complete, true)
  from counts where counts.request_count = 0
  )
  select * from output_rows
  order by case when urgency_code = 'urgent' then 0
      when queue_code = 'human_review_required' then 1 else 2 end,
    due_on nulls last, item_key
  limit p_limit;
end
$$;

create function public.enter_managed_client_request_portfolio_item(p_item_key text)
returns table(item_key text, destination_kind text)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_user_id uuid := auth.uid();
  v_provider_organization_id uuid;
  v_provider_membership_id uuid;
  v_assignment public.managed_service_operator_assignments;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_item_key is null or p_item_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select profile.active_organization_id, membership.id
  into v_provider_organization_id, v_provider_membership_id
  from public.profiles as profile
  join public.organizations as organization
    on organization.id = profile.active_organization_id
    and organization.status = 'active'
  join public.organization_memberships as membership
    on membership.organization_id = organization.id
    and membership.user_id = profile.id
    and membership.status = 'active'
    and membership.role <> 'advertiser'
  where profile.id = v_user_id and profile.status = 'active'
    and profile.active_managed_service_assignment_id is null
  for update of profile, organization, membership;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select assignment.* into v_assignment
  from public.managed_service_operator_assignments as assignment
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.provider_organization_id = v_provider_organization_id
    and relationship.client_organization_id = assignment.client_organization_id
    and relationship.status = 'active'
    and 'client_requests' = any(relationship.scopes)
  join public.organizations as client_organization
    on client_organization.id = relationship.client_organization_id
    and client_organization.status = 'active'
  join public.organization_memberships as provider_membership
    on provider_membership.id = assignment.provider_membership_id
    and provider_membership.id = v_provider_membership_id
    and provider_membership.organization_id = v_provider_organization_id
    and provider_membership.user_id = v_user_id
    and provider_membership.status = 'active'
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = relationship.client_organization_id
    and execution_membership.user_id = v_user_id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  join public.client_requests as request
    on request.organization_id = relationship.client_organization_id
    and request.state in ('requested', 'received')
    and public.client_request_key(
      v_user_id, request.id, relationship.client_organization_id
    ) = p_item_key
  where assignment.operator_user_id = v_user_id
    and assignment.provider_organization_id = v_provider_organization_id
    and assignment.status = 'active'
    and 'client_requests' = any(assignment.scopes)
    and assignment.scopes <@ relationship.scopes
    and assignment.effective_role in (
      'owner', 'administrator', 'sales_manager', 'salesperson'
    )
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
  for update of assignment, relationship, client_organization,
    provider_membership, execution_membership, request;
  if v_assignment.id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  update public.profiles set
    active_organization_id = v_assignment.client_organization_id,
    active_managed_service_assignment_id = v_assignment.id,
    updated_at = pg_catalog.now()
  where id = v_user_id and status = 'active'
    and active_organization_id = v_provider_organization_id
    and active_managed_service_assignment_id is null;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  return query select p_item_key, 'client_request'::text;
end
$$;

alter table public.client_requests owner to postgres;
alter table public.client_request_events owner to postgres;
alter table public.client_request_operations owner to postgres;
alter table public.client_requests enable row level security;
alter table public.client_request_events enable row level security;
alter table public.client_request_operations enable row level security;
revoke all on table public.client_requests, public.client_request_events,
  public.client_request_operations from public, anon, authenticated, service_role;

alter function public.reject_client_request_evidence_mutation() owner to postgres;
alter function public.guard_client_request_mutation() owner to postgres;
alter function public.client_request_command_fingerprint(jsonb) owner to postgres;
alter function public.canonical_client_request_text(text, integer, boolean) owner to postgres;
alter function public.resolve_client_request_actor_context(uuid) owner to postgres;
alter function public.client_request_key(uuid, uuid, uuid) owner to postgres;
alter function public.client_request_can_see_detail(
  public.client_request_sensitivity, public.organization_role, boolean,
  uuid, uuid, uuid, uuid, uuid
) owner to postgres;
alter function public.create_client_request(
  uuid, uuid, public.client_request_kind, text, text, uuid, uuid,
  public.client_request_channel, date, public.client_request_sensitivity,
  uuid, text, text, uuid
) owner to postgres;
alter function public.transition_client_request(
  uuid, text, text, public.client_request_response_outcome, text, uuid, bigint
) owner to postgres;
alter function public.get_client_request_360(uuid, uuid, integer) owner to postgres;
alter function public.get_client_request_focus(uuid, text) owner to postgres;
alter function public.get_client_request_attention(uuid, integer) owner to postgres;
alter function public.get_managed_client_request_portfolio(integer) owner to postgres;
alter function public.enter_managed_client_request_portfolio_item(text) owner to postgres;

revoke all on function public.reject_client_request_evidence_mutation(),
  public.guard_client_request_mutation(), public.client_request_command_fingerprint(jsonb),
  public.canonical_client_request_text(text, integer, boolean),
  public.resolve_client_request_actor_context(uuid),
  public.client_request_key(uuid, uuid, uuid),
  public.client_request_can_see_detail(
    public.client_request_sensitivity, public.organization_role, boolean,
    uuid, uuid, uuid, uuid, uuid
  ) from public, anon, authenticated, service_role;
revoke all on function public.create_client_request(
  uuid, uuid, public.client_request_kind, text, text, uuid, uuid,
  public.client_request_channel, date, public.client_request_sensitivity,
  uuid, text, text, uuid
), public.transition_client_request(
  uuid, text, text, public.client_request_response_outcome, text, uuid, bigint
), public.get_client_request_360(uuid, uuid, integer),
  public.get_client_request_focus(uuid, text),
  public.get_client_request_attention(uuid, integer),
  public.get_managed_client_request_portfolio(integer),
  public.enter_managed_client_request_portfolio_item(text)
from public, anon, service_role;
grant execute on function public.create_client_request(
  uuid, uuid, public.client_request_kind, text, text, uuid, uuid,
  public.client_request_channel, date, public.client_request_sensitivity,
  uuid, text, text, uuid
), public.transition_client_request(
  uuid, text, text, public.client_request_response_outcome, text, uuid, bigint
), public.get_client_request_360(uuid, uuid, integer),
  public.get_client_request_focus(uuid, text),
  public.get_client_request_attention(uuid, integer),
  public.get_managed_client_request_portfolio(integer),
  public.enter_managed_client_request_portfolio_item(text)
to authenticated;

comment on table public.client_requests is
  'Authoritative Client collaboration lifecycle. Never store credentials or payment-card data in ordinary Request fields.';
comment on table public.client_request_events is
  'Immutable Client Request transition evidence.';
comment on table public.client_request_operations is
  'Immutable replay and exact command lineage for Client Request mutations.';
comment on function public.get_client_request_attention(uuid, integer) is
  'Selected-Organization Request attention with local-date urgency and explicit completeness.';
comment on function public.get_managed_client_request_portfolio(integer) is
  'Provider-context Client Request queue across exact active client_requests assignments.';
comment on function public.enter_managed_client_request_portfolio_item(text) is
  'Atomically selects the exact authorized managed Client for a current Request item.';

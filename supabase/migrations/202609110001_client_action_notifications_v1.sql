-- Client Action Notifications V1 derives awareness from immutable workflow
-- events. Notifications never replace the underlying Request or Report truth.

create table public.client_action_notification_receipts (
  organization_id uuid not null references public.organizations(id),
  recipient_user_id uuid not null references auth.users(id),
  family text not null check (family in (
    'client_request_awaiting_response',
    'client_response_received',
    'finalized_report_available'
  )),
  source_event_id uuid not null,
  state text not null check (state in ('read', 'dismissed')),
  version bigint not null check (version >= 2),
  read_at timestamptz,
  dismissed_at timestamptz,
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  primary key (organization_id, recipient_user_id, family, source_event_id),
  constraint client_action_notification_receipts_lifecycle_check check (
    (state = 'read' and read_at is not null and dismissed_at is null)
    or (state = 'dismissed' and dismissed_at is not null)
  )
);

create table public.client_action_notification_receipt_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  recipient_user_id uuid not null,
  family text not null,
  source_event_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  event_type text not null check (event_type in ('read', 'dismissed')),
  previous_state text not null check (previous_state in ('unread', 'read')),
  current_state text not null check (current_state in ('read', 'dismissed')),
  notification_version bigint not null check (notification_version >= 2),
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_action_notification_receipt_events_receipt_fk foreign key (
    organization_id, recipient_user_id, family, source_event_id
  ) references public.client_action_notification_receipts(
    organization_id, recipient_user_id, family, source_event_id
  ),
  constraint client_action_notification_receipt_events_version_key unique (
    organization_id, recipient_user_id, family, source_event_id,
    notification_version
  ),
  constraint client_action_notification_receipt_events_transition_check check (
    (event_type = 'read' and previous_state = 'unread'
      and current_state = 'read' and notification_version = 2)
    or (event_type = 'dismissed' and current_state = 'dismissed'
      and ((previous_state = 'unread' and notification_version = 2)
        or (previous_state = 'read' and notification_version >= 3)))
  )
);

create table public.client_action_notification_operations (
  actor_user_id uuid not null references auth.users(id),
  operation_id uuid not null,
  organization_id uuid not null references public.organizations(id),
  family text not null,
  source_event_id uuid not null,
  operation_type text not null check (operation_type in ('read', 'dismiss')),
  request_fingerprint_sha256_checksum text not null check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  receipt_event_id uuid not null references public.client_action_notification_receipt_events(id),
  result_snapshot jsonb not null check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  ),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  primary key (actor_user_id, operation_id),
  unique (receipt_event_id)
);

alter table public.client_action_notification_receipts owner to postgres;
alter table public.client_action_notification_receipt_events owner to postgres;
alter table public.client_action_notification_operations owner to postgres;
alter table public.client_action_notification_receipts enable row level security;
alter table public.client_action_notification_receipt_events enable row level security;
alter table public.client_action_notification_operations enable row level security;
revoke all on table public.client_action_notification_receipts,
  public.client_action_notification_receipt_events,
  public.client_action_notification_operations
from public, anon, authenticated, service_role;

create function public.reject_client_action_notification_evidence_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  raise exception using errcode = '55000',
    message = 'CLIENT_ACTION_NOTIFICATION_EVIDENCE_IMMUTABLE';
end
$$;

create function public.guard_client_action_notification_receipt_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if tg_op = 'DELETE'
    or pg_catalog.current_setting('atlas.client_action_notification_mutation', true)
      <> 'allowed'
    or old.organization_id is distinct from new.organization_id
    or old.recipient_user_id is distinct from new.recipient_user_id
    or old.family is distinct from new.family
    or old.source_event_id is distinct from new.source_event_id
    or new.version <> old.version + 1
    or not (old.state = 'read' and new.state = 'dismissed')
    or old.read_at is distinct from new.read_at
    or new.dismissed_at is null
    or new.updated_at < old.updated_at
  then
    raise exception using errcode = '55000',
      message = 'CLIENT_ACTION_NOTIFICATION_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

create trigger client_action_notification_receipts_guard
before update or delete on public.client_action_notification_receipts
for each row execute function public.guard_client_action_notification_receipt_mutation();
create trigger client_action_notification_receipt_events_reject_mutation
before update or delete on public.client_action_notification_receipt_events
for each row execute function public.reject_client_action_notification_evidence_mutation();
create trigger client_action_notification_operations_reject_mutation
before update or delete on public.client_action_notification_operations
for each row execute function public.reject_client_action_notification_evidence_mutation();

create function public.client_action_notification_key(
  p_actor_user_id uuid, p_source_event_id uuid, p_organization_id uuid,
  p_family text
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'client-action-notification:' || p_family,
    p_actor_user_id, p_source_event_id, p_organization_id
  )
$$;

create function public.client_action_notification_command_fingerprint(p_request jsonb)
returns text language sql immutable security definer set search_path = '' as $$
  select pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(p_request::text, 'UTF8'), 'sha256'
  ), 'hex')
$$;

create function public.client_action_notification_candidates(p_selected_org_id uuid)
returns table(
  organization_id uuid, source_event_id uuid, source_record_id uuid,
  family text, audience text, title text, detail text, issued_at timestamptz,
  destination_kind text, destination_key text, notification_key text,
  correlation_key text, notification_state text, notification_version bigint,
  managed_assignment_id uuid, provider_organization_id uuid
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_user_id uuid := auth.uid(); v_active_org_id uuid; v_active_assignment_id uuid;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_selected_org_id is null then
    raise exception using errcode = '22023',
      message = 'CLIENT_ACTION_NOTIFICATION_INVALID_INPUT';
  end if;
  select profile.active_organization_id, profile.active_managed_service_assignment_id
  into v_active_org_id, v_active_assignment_id
  from public.profiles profile
  join public.organizations organization
    on organization.id = profile.active_organization_id
    and organization.status = 'active'
  where profile.id = v_user_id and profile.status = 'active'
    and profile.active_organization_id = p_selected_org_id
  for share of profile, organization;
  if v_active_org_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  with direct_context as materialized (
    select membership.id, membership.role
    from public.organization_memberships membership
    where v_active_assignment_id is null
      and membership.organization_id = p_selected_org_id
      and membership.user_id = v_user_id
      and membership.status = 'active'
      and membership.role in ('owner', 'administrator')
  ), provider_assignments as materialized (
    select assignment.id, assignment.client_organization_id,
      assignment.provider_organization_id
    from public.managed_service_operator_assignments assignment
    join public.managed_service_relationships relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
      and 'client_requests' = any(relationship.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations provider
      on provider.id = assignment.provider_organization_id
      and provider.status = 'active'
    join public.organizations client
      on client.id = assignment.client_organization_id
      and client.status = 'active'
    join public.organization_memberships provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = assignment.provider_organization_id
      and provider_membership.user_id = v_user_id
      and provider_membership.status = 'active'
    join public.organization_memberships execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = assignment.client_organization_id
      and execution_membership.user_id = v_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    where assignment.operator_user_id = v_user_id
      and assignment.status = 'active'
      and 'client_requests' = any(assignment.scopes)
      and assignment.effective_role in (
        'administrator', 'sales_manager', 'salesperson'
      )
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role
      )
      and ((v_active_assignment_id is null
          and assignment.provider_organization_id = p_selected_org_id)
        or (v_active_assignment_id = assignment.id
          and assignment.client_organization_id = p_selected_org_id))
  ), source_rows as materialized (
    select request.organization_id, event.id as source_event_id,
      request.id as source_record_id,
      'client_request_awaiting_response'::text as family,
      'client'::text as audience,
      'Client Request needs your response'::text as title,
      'Open the existing Request to review and respond.'::text as detail,
      event.occurred_at as issued_at,
      'client_request'::text as destination_kind,
      public.client_request_key(v_user_id, request.id, request.organization_id)
        as destination_key,
      null::uuid as managed_assignment_id,
      null::uuid as provider_organization_id
    from direct_context
    join public.client_request_events event on event.organization_id = p_selected_org_id
      and event.event_type = 'requested'
    join public.client_requests request
      on request.organization_id = event.organization_id
      and request.id = event.client_request_id
      and request.state = 'requested'

    union all

    select report.organization_id, event.id, report.id,
      'finalized_report_available', 'client',
      'Client Service Report is ready',
      'Open the finalized Report to review the latest delivery evidence.',
      event.occurred_at, 'client_service_report',
      public.client_service_report_key(v_user_id, report.id, report.organization_id),
      null::uuid, null::uuid
    from direct_context
    join public.organization_client_operations_entitlements entitlement
      on entitlement.organization_id = p_selected_org_id and entitlement.enabled
    join public.client_service_report_events event
      on event.organization_id = p_selected_org_id
      and event.event_type in ('finalized', 'corrected')
    join public.client_service_reports report
      on report.organization_id = event.organization_id
      and report.id = event.report_id
      and report.revision = event.current_revision

    union all

    select request.organization_id, event.id, request.id,
      'client_response_received', 'provider',
      'Client response received',
      'Open the existing Request to review and resolve the response.',
      event.occurred_at, 'client_request',
      public.client_request_key(v_user_id, request.id, request.organization_id),
      assignment.id, assignment.provider_organization_id
    from provider_assignments assignment
    join public.client_request_events event
      on event.organization_id = assignment.client_organization_id
      and event.event_type = 'response_received'
    join public.client_requests request
      on request.organization_id = event.organization_id
      and request.id = event.client_request_id
      and request.managed_assignment_id = assignment.id
      and request.state = 'received'
  ), projected as materialized (
    select source.*,
      public.client_action_notification_key(
        v_user_id, source.source_event_id, source.organization_id, source.family
      ) as notification_key,
      public.managed_service_opaque_key(
        'client-action-correlation:' || source.family,
        v_user_id, source.source_record_id, source.organization_id
      ) as correlation_key
    from source_rows source
  )
  select projected.organization_id, projected.source_event_id,
    projected.source_record_id, projected.family, projected.audience,
    projected.title, projected.detail, projected.issued_at,
    projected.destination_kind, projected.destination_key,
    projected.notification_key, projected.correlation_key,
    coalesce(receipt.state, 'unread'), coalesce(receipt.version, 1),
    projected.managed_assignment_id, projected.provider_organization_id
  from projected
  left join public.client_action_notification_receipts receipt
    on receipt.organization_id = projected.organization_id
    and receipt.recipient_user_id = v_user_id
    and receipt.family = projected.family
    and receipt.source_event_id = projected.source_event_id;
end
$$;

create function public.lock_client_action_notification_authority(
  p_selected_org_id uuid, p_source_org_id uuid, p_family text,
  p_managed_assignment_id uuid, p_provider_organization_id uuid
)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_managed_assignment_id is null then
    perform 1
    from public.profiles profile
    join public.organizations organization
      on organization.id = profile.active_organization_id
      and organization.id = p_selected_org_id
      and organization.id = p_source_org_id
      and organization.status = 'active'
    join public.organization_memberships membership
      on membership.organization_id = organization.id
      and membership.user_id = profile.id
      and membership.status = 'active'
      and membership.role in ('owner', 'administrator')
    where profile.id = v_user_id and profile.status = 'active'
      and profile.active_managed_service_assignment_id is null
      and (p_family <> 'finalized_report_available'
        or exists (
          select 1
          from public.organization_client_operations_entitlements entitlement
          where entitlement.organization_id = organization.id
            and entitlement.enabled
        ))
    for share of profile, organization, membership;
  else
    perform 1
    from public.profiles profile
    join public.managed_service_operator_assignments assignment
      on assignment.id = p_managed_assignment_id
      and assignment.operator_user_id = profile.id
      and assignment.client_organization_id = p_source_org_id
      and assignment.provider_organization_id = p_provider_organization_id
      and assignment.status = 'active'
      and 'client_requests' = any(assignment.scopes)
    join public.managed_service_relationships relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
      and 'client_requests' = any(relationship.scopes)
      and assignment.scopes <@ relationship.scopes
    join public.organizations provider
      on provider.id = assignment.provider_organization_id
      and provider.status = 'active'
    join public.organizations client
      on client.id = assignment.client_organization_id
      and client.status = 'active'
    join public.organization_memberships provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = assignment.provider_organization_id
      and provider_membership.user_id = profile.id
      and provider_membership.status = 'active'
    join public.organization_memberships execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = assignment.client_organization_id
      and execution_membership.user_id = profile.id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    where profile.id = v_user_id and profile.status = 'active'
      and profile.active_organization_id = p_selected_org_id
      and ((profile.active_managed_service_assignment_id is null
          and p_selected_org_id = assignment.provider_organization_id)
        or (profile.active_managed_service_assignment_id = assignment.id
          and p_selected_org_id = assignment.client_organization_id))
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role
      )
    for share of profile, assignment, relationship, provider, client,
      provider_membership, execution_membership;
  end if;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.lock_client_action_notification_source(
  p_source_org_id uuid, p_source_event_id uuid, p_source_record_id uuid,
  p_family text, p_managed_assignment_id uuid
)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_family = 'client_request_awaiting_response' then
    perform 1
    from public.client_requests request
    join public.client_request_events event
      on event.organization_id = request.organization_id
      and event.client_request_id = request.id
      and event.id = p_source_event_id
      and event.event_type = 'requested'
    where request.organization_id = p_source_org_id
      and request.id = p_source_record_id
      and request.state = 'requested'
    for update of request;
  elsif p_family = 'client_response_received' then
    perform 1
    from public.client_requests request
    join public.client_request_events event
      on event.organization_id = request.organization_id
      and event.client_request_id = request.id
      and event.id = p_source_event_id
      and event.event_type = 'response_received'
    where request.organization_id = p_source_org_id
      and request.id = p_source_record_id
      and request.managed_assignment_id = p_managed_assignment_id
      and request.state = 'received'
    for update of request;
  elsif p_family = 'finalized_report_available' then
    perform 1
    from public.client_service_reports report
    join public.client_service_report_events event
      on event.organization_id = report.organization_id
      and event.report_id = report.id
      and event.id = p_source_event_id
      and event.event_type in ('finalized', 'corrected')
      and event.current_revision = report.revision
    where report.organization_id = p_source_org_id
      and report.id = p_source_record_id
    for update of report;
  else
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.get_client_action_notifications(
  p_selected_org_id uuid, p_limit integer default 50
)
returns table(
  notification_key text, family text, notification_state text,
  notification_version bigint, title text, detail text, issued_at timestamptz,
  destination_kind text, destination_key text, correlation_key text,
  evaluated_notification_count integer, is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_limit is null or p_limit not between 1 and 100 then
    raise exception using errcode = '22023',
      message = 'CLIENT_ACTION_NOTIFICATION_INVALID_INPUT';
  end if;
  return query
  with candidates as materialized (
    select candidate.*
    from public.client_action_notification_candidates(p_selected_org_id) candidate
    where candidate.notification_state <> 'dismissed'
  ), counts as materialized (
    select pg_catalog.count(*)::integer as item_count from candidates
  ), output_rows as (
    select candidate.notification_key, candidate.family,
      candidate.notification_state, candidate.notification_version,
      candidate.title, candidate.detail, candidate.issued_at,
      candidate.destination_kind, candidate.destination_key,
      candidate.correlation_key, counts.item_count,
      counts.item_count > p_limit, counts.item_count <= p_limit
    from candidates candidate cross join counts
    union all
    select null::text, null::text, null::text, null::bigint, null::text,
      null::text, null::timestamptz, null::text, null::text, null::text,
      0, false, true from counts where counts.item_count = 0
  )
  select output.* from output_rows output
  order by case when output.notification_state = 'unread' then 0 else 1 end,
    output.issued_at desc nulls last, output.notification_key
  limit p_limit;
end
$$;

create function public.transition_client_action_notification(
  p_selected_org_id uuid, p_notification_key text, p_action text,
  p_operation_id uuid, p_expected_version bigint
)
returns table(
  notification_key text, notification_state text,
  notification_version bigint, replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_user_id uuid := auth.uid(); v_candidate record;
  v_existing public.client_action_notification_operations;
  v_receipt public.client_action_notification_receipts;
  v_fingerprint text; v_event_id uuid; v_previous text; v_state text;
  v_version bigint; v_snapshot jsonb;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_notification_key is null
    or p_notification_key !~ '^msp1_[0-9a-f]{64}$'
    or p_action not in ('read', 'dismiss')
    or p_operation_id is null or p_expected_version is null
    or p_expected_version < 1
  then
    raise exception using errcode = '22023',
      message = 'CLIENT_ACTION_NOTIFICATION_INVALID_INPUT';
  end if;
  v_fingerprint := public.client_action_notification_command_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-action-notification-command.v1', p_notification_key,
      p_action, p_expected_version
    )
  );
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_candidate
  from public.client_action_notification_candidates(p_selected_org_id) candidate
  where candidate.notification_key = p_notification_key;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  perform public.lock_client_action_notification_authority(
    p_selected_org_id, v_candidate.organization_id, v_candidate.family,
    v_candidate.managed_assignment_id, v_candidate.provider_organization_id
  );
  perform public.lock_client_action_notification_source(
    v_candidate.organization_id, v_candidate.source_event_id,
    v_candidate.source_record_id, v_candidate.family,
    v_candidate.managed_assignment_id
  );
  select * into v_existing
  from public.client_action_notification_operations operation
  where operation.actor_user_id = v_user_id
    and operation.operation_id = p_operation_id;
  if found then
    if v_existing.operation_type <> p_action
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505',
        message = 'CLIENT_ACTION_NOTIFICATION_OPERATION_CONFLICT';
    end if;
    return query select v_existing.result_snapshot->>'notification_key',
      v_existing.result_snapshot->>'notification_state',
      (v_existing.result_snapshot->>'notification_version')::bigint, true;
    return;
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      v_candidate.organization_id::text || ':' || v_candidate.family || ':'
        || v_candidate.source_event_id::text || ':' || v_user_id::text, 0
    )
  );
  select * into v_receipt
  from public.client_action_notification_receipts receipt
  where receipt.organization_id = v_candidate.organization_id
    and receipt.recipient_user_id = v_user_id
    and receipt.family = v_candidate.family
    and receipt.source_event_id = v_candidate.source_event_id
  for update;
  v_previous := coalesce(v_receipt.state, 'unread');
  v_version := coalesce(v_receipt.version, 1);
  if v_version <> p_expected_version then
    raise exception using errcode = '40001',
      message = 'CLIENT_ACTION_NOTIFICATION_STALE_VERSION';
  end if;
  if (p_action = 'read' and v_previous <> 'unread')
    or (p_action = 'dismiss' and v_previous not in ('unread', 'read'))
  then
    raise exception using errcode = '55000',
      message = 'CLIENT_ACTION_NOTIFICATION_INVALID_TRANSITION';
  end if;
  v_state := case when p_action = 'read' then 'read' else 'dismissed' end;
  v_version := v_version + 1;
  if v_previous = 'unread' then
    insert into public.client_action_notification_receipts(
      organization_id, recipient_user_id, family, source_event_id,
      state, version, read_at, dismissed_at
    ) values (
      v_candidate.organization_id, v_user_id, v_candidate.family,
      v_candidate.source_event_id, v_state, v_version,
      case when v_state = 'read' then pg_catalog.transaction_timestamp() end,
      case when v_state = 'dismissed' then pg_catalog.transaction_timestamp() end
    );
  else
    perform pg_catalog.set_config(
      'atlas.client_action_notification_mutation', 'allowed', true
    );
    update public.client_action_notification_receipts set
      state = 'dismissed', version = v_version,
      dismissed_at = pg_catalog.transaction_timestamp(),
      updated_at = pg_catalog.transaction_timestamp()
    where organization_id = v_candidate.organization_id
      and recipient_user_id = v_user_id and family = v_candidate.family
      and source_event_id = v_candidate.source_event_id;
    perform pg_catalog.set_config(
      'atlas.client_action_notification_mutation', '', true
    );
  end if;
  insert into public.client_action_notification_receipt_events(
    organization_id, recipient_user_id, family, source_event_id,
    actor_user_id, event_type, previous_state, current_state,
    notification_version
  ) values (
    v_candidate.organization_id, v_user_id, v_candidate.family,
    v_candidate.source_event_id, v_user_id,
    case when p_action = 'read' then 'read' else 'dismissed' end,
    v_previous, v_state, v_version
  ) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object(
    'notification_key', p_notification_key,
    'notification_state', v_state,
    'notification_version', v_version
  );
  insert into public.client_action_notification_operations(
    actor_user_id, operation_id, organization_id, family, source_event_id,
    operation_type, request_fingerprint_sha256_checksum,
    receipt_event_id, result_snapshot
  ) values (
    v_user_id, p_operation_id, v_candidate.organization_id,
    v_candidate.family, v_candidate.source_event_id, p_action,
    v_fingerprint, v_event_id, v_snapshot
  );
  return query select p_notification_key, v_state, v_version, false;
end
$$;

create function public.enter_client_action_notification_destination(
  p_selected_org_id uuid, p_notification_key text
)
returns table(
  notification_key text, destination_kind text, destination_key text
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_user_id uuid := auth.uid(); v_candidate record; v_profile public.profiles;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_notification_key is null
    or p_notification_key !~ '^msp1_[0-9a-f]{64}$'
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into v_candidate
  from public.client_action_notification_candidates(p_selected_org_id) candidate
  where candidate.notification_key = p_notification_key;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  perform public.lock_client_action_notification_authority(
    p_selected_org_id, v_candidate.organization_id, v_candidate.family,
    v_candidate.managed_assignment_id, v_candidate.provider_organization_id
  );
  perform public.lock_client_action_notification_source(
    v_candidate.organization_id, v_candidate.source_event_id,
    v_candidate.source_record_id, v_candidate.family,
    v_candidate.managed_assignment_id
  );
  select * into v_profile from public.profiles profile
  where profile.id = v_user_id and profile.status = 'active' for update;
  if v_candidate.managed_assignment_id is not null
    and v_profile.active_managed_service_assignment_id is null
  then
    update public.profiles set
      active_organization_id = v_candidate.organization_id,
      active_managed_service_assignment_id = v_candidate.managed_assignment_id,
      updated_at = pg_catalog.now()
    where id = v_user_id and status = 'active'
      and active_organization_id = v_candidate.provider_organization_id
      and active_managed_service_assignment_id is null;
    if not found then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
  end if;
  return query select p_notification_key, v_candidate.destination_kind,
    v_candidate.destination_key;
end
$$;

alter function public.reject_client_action_notification_evidence_mutation() owner to postgres;
alter function public.guard_client_action_notification_receipt_mutation() owner to postgres;
alter function public.client_action_notification_key(uuid,uuid,uuid,text) owner to postgres;
alter function public.client_action_notification_command_fingerprint(jsonb) owner to postgres;
alter function public.client_action_notification_candidates(uuid) owner to postgres;
alter function public.lock_client_action_notification_authority(uuid,uuid,text,uuid,uuid) owner to postgres;
alter function public.lock_client_action_notification_source(uuid,uuid,uuid,text,uuid) owner to postgres;
alter function public.get_client_action_notifications(uuid,integer) owner to postgres;
alter function public.transition_client_action_notification(uuid,text,text,uuid,bigint) owner to postgres;
alter function public.enter_client_action_notification_destination(uuid,text) owner to postgres;

revoke all on function public.reject_client_action_notification_evidence_mutation(),
  public.guard_client_action_notification_receipt_mutation(),
  public.client_action_notification_key(uuid,uuid,uuid,text),
  public.client_action_notification_command_fingerprint(jsonb),
  public.client_action_notification_candidates(uuid),
  public.lock_client_action_notification_authority(uuid,uuid,text,uuid,uuid),
  public.lock_client_action_notification_source(uuid,uuid,uuid,text,uuid)
from public, anon, authenticated, service_role;
revoke all on function public.get_client_action_notifications(uuid,integer),
  public.transition_client_action_notification(uuid,text,text,uuid,bigint),
  public.enter_client_action_notification_destination(uuid,text)
from public, anon, service_role;
grant execute on function public.get_client_action_notifications(uuid,integer),
  public.transition_client_action_notification(uuid,text,text,uuid,bigint),
  public.enter_client_action_notification_destination(uuid,text)
to authenticated;

comment on function public.get_client_action_notifications(uuid,integer) is
  'Recipient-safe in-app awareness derived from exact immutable Request and Report events; an empty result is not a workflow-health claim.';
comment on function public.transition_client_action_notification(uuid,text,text,uuid,bigint) is
  'Append-only read or terminal dismissal evidence with exact replay and stale-version rejection.';

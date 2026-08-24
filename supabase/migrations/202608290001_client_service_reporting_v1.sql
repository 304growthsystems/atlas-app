-- Client Service Reporting V1 derives bounded live previews from accepted
-- Service evidence and persists only immutable, operator-finalized snapshots.

create table public.client_service_reports (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  client_service_id uuid not null,
  revision bigint not null default 0 check (revision >= 0),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_service_reports_organization_id_key
    unique (organization_id, id),
  constraint client_service_reports_service_key
    unique (organization_id, client_service_id),
  constraint client_service_reports_service_fk
    foreign key (organization_id, client_service_id)
    references public.client_services(organization_id, id)
);

create table public.client_service_report_snapshots (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  report_id uuid not null,
  client_service_id uuid not null,
  report_revision bigint not null check (report_revision > 0),
  supersedes_snapshot_id uuid,
  window_start date not null,
  window_end date not null,
  organization_timezone text not null,
  client_name text not null,
  service_code text not null,
  service_name text not null,
  service_status text not null,
  playbook_version integer,
  playbook_applied_on date,
  request_lineage_available boolean not null,
  expected_occurrence_count integer not null check (expected_occurrence_count >= 0),
  materialized_occurrence_count integer not null check (materialized_occurrence_count >= 0),
  satisfied_occurrence_count integer not null check (satisfied_occurrence_count >= 0),
  waived_occurrence_count integer not null check (waived_occurrence_count >= 0),
  open_occurrence_count integer not null check (open_occurrence_count >= 0),
  overdue_occurrence_count integer not null check (overdue_occurrence_count >= 0),
  on_time_satisfied_count integer not null check (on_time_satisfied_count >= 0),
  standard_request_count integer,
  requested_request_count integer,
  received_request_count integer,
  resolved_request_count integer,
  canceled_request_count integer,
  priority_code text not null check (
    priority_code in ('overdue', 'attention', 'exception', 'healthy', 'no_evidence')
  ),
  summary_text text not null check (
    summary_text = pg_catalog.btrim(pg_catalog.normalize(summary_text, 'NFKC'))
    and pg_catalog.char_length(summary_text) between 1 and 500
    and summary_text !~ '[<>[:cntrl:]]'
  ),
  operator_summary_text text not null check (
    operator_summary_text = pg_catalog.btrim(
      pg_catalog.normalize(operator_summary_text, 'NFKC')
    )
    and pg_catalog.char_length(operator_summary_text) between 1 and 1000
    and operator_summary_text !~ '[<>[:cntrl:]]'
    and operator_summary_text !~ U&'[\00AD\061C\200B-\200F\202A-\202E\2060-\206F\FEFF\FFF9-\FFFB]'
    and operator_summary_text !~* '(password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)[[:space:]]*[:=]'
    and operator_summary_text !~* '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|msp1_[0-9a-f]{64}|[0-9a-f]{64}|organization_id|membership_id|operation_id|storage/)'
  ),
  operator_priorities_text text not null check (
    operator_priorities_text = pg_catalog.btrim(
      pg_catalog.normalize(operator_priorities_text, 'NFKC')
    )
    and pg_catalog.char_length(operator_priorities_text) between 1 and 1000
    and operator_priorities_text !~ '[<>[:cntrl:]]'
    and operator_priorities_text !~ U&'[\00AD\061C\200B-\200F\202A-\202E\2060-\206F\FEFF\FFF9-\FFFB]'
    and operator_priorities_text !~* '(password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)[[:space:]]*[:=]'
    and operator_priorities_text !~* '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|msp1_[0-9a-f]{64}|[0-9a-f]{64}|organization_id|membership_id|operation_id|storage/)'
  ),
  evaluated_source_count integer not null check (evaluated_source_count >= 0),
  finalized_by_membership_id uuid not null,
  finalized_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_service_report_snapshots_organization_id_key
    unique (organization_id, id),
  constraint client_service_report_snapshots_report_lineage_key
    unique (organization_id, report_id, report_revision),
  constraint client_service_report_snapshots_report_fk
    foreign key (organization_id, report_id)
    references public.client_service_reports(organization_id, id),
  constraint client_service_report_snapshots_service_fk
    foreign key (organization_id, client_service_id)
    references public.client_services(organization_id, id),
  constraint client_service_report_snapshots_actor_fk
    foreign key (organization_id, finalized_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_service_report_snapshots_supersedes_fk
    foreign key (organization_id, supersedes_snapshot_id)
    references public.client_service_report_snapshots(organization_id, id),
  constraint client_service_report_snapshots_window_check check (
    window_start <= window_end and window_end - window_start between 0 and 365
  ),
  constraint client_service_report_snapshots_playbook_check check (
    (playbook_version is null and playbook_applied_on is null
      and not request_lineage_available)
    or (playbook_version is not null and playbook_version > 0
      and playbook_applied_on is not null and request_lineage_available)
  ),
  constraint client_service_report_snapshots_request_counts_check check (
    (not request_lineage_available
      and standard_request_count is null
      and requested_request_count is null
      and received_request_count is null
      and resolved_request_count is null
      and canceled_request_count is null)
    or (request_lineage_available
      and standard_request_count >= 0
      and requested_request_count >= 0
      and received_request_count >= 0
      and resolved_request_count >= 0
      and canceled_request_count >= 0
      and standard_request_count = requested_request_count
        + received_request_count + resolved_request_count + canceled_request_count)
  ),
  constraint client_service_report_snapshots_occurrence_counts_check check (
    materialized_occurrence_count = expected_occurrence_count
    and materialized_occurrence_count = satisfied_occurrence_count
      + waived_occurrence_count + open_occurrence_count
    and overdue_occurrence_count <= open_occurrence_count
    and on_time_satisfied_count <= satisfied_occurrence_count
  )
);

create table public.client_service_report_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  report_id uuid not null,
  snapshot_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null check (event_type in ('finalized', 'corrected')),
  previous_revision bigint not null check (previous_revision >= 0),
  current_revision bigint not null check (current_revision = previous_revision + 1),
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_service_report_events_report_fk
    foreign key (organization_id, report_id)
    references public.client_service_reports(organization_id, id),
  constraint client_service_report_events_snapshot_fk
    foreign key (organization_id, snapshot_id)
    references public.client_service_report_snapshots(organization_id, id),
  constraint client_service_report_events_actor_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_service_report_events_lineage_key
    unique (organization_id, report_id, current_revision),
  constraint client_service_report_events_snapshot_key unique (snapshot_id)
);

create table public.client_service_report_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  operation_type text not null check (operation_type = 'finalize'),
  request_fingerprint_sha256_checksum text not null check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  report_id uuid not null,
  snapshot_id uuid not null,
  event_id uuid not null,
  result_snapshot jsonb not null check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  ),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_service_report_operations_pkey
    primary key (organization_id, operation_id),
  constraint client_service_report_operations_report_fk
    foreign key (organization_id, report_id)
    references public.client_service_reports(organization_id, id),
  constraint client_service_report_operations_snapshot_fk
    foreign key (organization_id, snapshot_id)
    references public.client_service_report_snapshots(organization_id, id),
  constraint client_service_report_operations_event_fk
    foreign key (event_id) references public.client_service_report_events(id),
  constraint client_service_report_operations_snapshot_key unique (snapshot_id),
  constraint client_service_report_operations_event_key unique (event_id)
);

create index client_service_report_snapshots_history_idx
  on public.client_service_report_snapshots(
    organization_id, report_id, report_revision desc
  );
create index client_service_report_snapshots_recent_idx
  on public.client_service_report_snapshots(
    organization_id, finalized_at desc, id
  );
create index service_occurrences_reporting_window_idx
  on public.service_obligation_occurrences(
    organization_id, client_service_id, scheduled_on, id
  );

alter table public.client_service_reports owner to postgres;
alter table public.client_service_report_snapshots owner to postgres;
alter table public.client_service_report_events owner to postgres;
alter table public.client_service_report_operations owner to postgres;
alter table public.client_service_reports enable row level security;
alter table public.client_service_report_snapshots enable row level security;
alter table public.client_service_report_events enable row level security;
alter table public.client_service_report_operations enable row level security;
revoke all on table public.client_service_reports,
  public.client_service_report_snapshots,
  public.client_service_report_events,
  public.client_service_report_operations
from public, anon, authenticated, service_role;

create function public.reject_client_service_report_evidence_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  raise exception using
    errcode = '55000', message = 'CLIENT_SERVICE_REPORT_EVIDENCE_IMMUTABLE';
end
$$;

create function public.guard_client_service_report_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    raise exception using errcode = '55000', message = 'CLIENT_SERVICE_REPORT_DELETE_FORBIDDEN';
  end if;
  if new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.client_service_id is distinct from old.client_service_id
    or new.created_at is distinct from old.created_at
    or new.revision <> old.revision + 1
  then
    raise exception using errcode = '55000', message = 'CLIENT_SERVICE_REPORT_INVALID_REVISION';
  end if;
  return new;
end
$$;

create trigger client_service_reports_guard_mutation
before update or delete on public.client_service_reports
for each row execute function public.guard_client_service_report_mutation();
create trigger client_service_report_snapshots_reject_mutation
before update or delete on public.client_service_report_snapshots
for each row execute function public.reject_client_service_report_evidence_mutation();
create trigger client_service_report_events_reject_mutation
before update or delete on public.client_service_report_events
for each row execute function public.reject_client_service_report_evidence_mutation();
create trigger client_service_report_operations_reject_mutation
before update or delete on public.client_service_report_operations
for each row execute function public.reject_client_service_report_evidence_mutation();

create function public.resolve_client_service_reporting_actor(
  p_org_id uuid, p_provider_required boolean default false
)
returns table(
  actor_user_id uuid, actor_membership_id uuid,
  actor_role public.organization_role, is_provider boolean,
  managed_assignment_id uuid
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_user_id uuid := auth.uid(); v_managed record;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;

  return query
  select profile.id, membership.id, membership.role, false, null::uuid
  from public.profiles as profile
  join public.organization_memberships as membership
    on membership.user_id = profile.id
    and membership.organization_id = profile.active_organization_id
    and membership.status = 'active'
    and membership.role in ('owner', 'administrator')
  join public.organizations as organization
    on organization.id = membership.organization_id and organization.status = 'active'
  join public.organization_client_operations_entitlements as entitlement
    on entitlement.organization_id = organization.id and entitlement.enabled
  where profile.id = v_user_id and profile.status = 'active'
    and profile.active_organization_id = p_org_id
    and profile.active_managed_service_assignment_id is null
  for share of profile, membership, organization, entitlement;
  if found then
    if p_provider_required then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
    return;
  end if;

  select * into v_managed
  from public.resolve_active_managed_service_context(p_org_id, 'reporting');
  if v_managed.effective_role not in (
      'owner', 'administrator', 'sales_manager', 'salesperson'
    ) or not v_managed.assignment_scopes @> array[
      'reporting', 'client_core', 'service_delivery', 'client_requests'
    ]::public.managed_service_scope[]
    or not exists (
      select 1
      from public.managed_service_operator_assignments as assignment
      join public.managed_service_relationships as relationship
        on relationship.id = assignment.relationship_id
        and relationship.provider_organization_id = assignment.provider_organization_id
        and relationship.client_organization_id = assignment.client_organization_id
        and relationship.status = 'active'
        and relationship.scopes @> array[
          'reporting', 'client_core', 'service_delivery', 'client_requests'
        ]::public.managed_service_scope[]
      join public.organization_client_operations_entitlements as entitlement
        on entitlement.organization_id = relationship.client_organization_id
        and entitlement.enabled
      where assignment.id = v_managed.assignment_id
        and assignment.status = 'active'
        and assignment.scopes <@ relationship.scopes
      for share of assignment, relationship, entitlement
    )
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  return query select v_managed.actor_user_id,
    v_managed.execution_membership_id, v_managed.effective_role,
    true, v_managed.assignment_id;
end
$$;

create function public.client_service_reporting_key(
  p_actor_user_id uuid, p_client_service_id uuid, p_organization_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'client-service-report-target', p_actor_user_id,
    p_client_service_id, p_organization_id
  )
$$;

create function public.client_service_report_key(
  p_actor_user_id uuid, p_report_id uuid, p_organization_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'client-service-report', p_actor_user_id, p_report_id, p_organization_id
  )
$$;

create function public.client_service_report_snapshot_key(
  p_actor_user_id uuid, p_snapshot_id uuid, p_organization_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'client-service-report-snapshot', p_actor_user_id,
    p_snapshot_id, p_organization_id
  )
$$;

create function public.client_service_report_fingerprint(p_value jsonb)
returns text language sql immutable security definer set search_path = '' as $$
  select pg_catalog.encode(
    extensions.digest(pg_catalog.convert_to(p_value::text, 'UTF8'), 'sha256'),
    'hex'
  )
$$;

create function public.canonical_client_service_report_operator_text(p_value text)
returns text language plpgsql immutable security definer set search_path = '' as $$
declare v_value text;
begin
  begin
    v_value := public.canonical_client_request_text(p_value, 1000, true);
  exception when others then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end;
  if v_value ~* '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|msp1_[0-9a-f]{64}|[0-9a-f]{64}|organization_id|membership_id|operation_id|storage/)'
  then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

create function public.get_client_service_reporting_options(
  p_org_id uuid, p_limit integer default 100
)
returns table(
  client_service_key text, client_name text, service_code text,
  service_name text, service_status text, current_report_revision bigint,
  evaluated_service_count integer, is_truncated boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_count integer;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_client_service_reporting_actor(p_org_id, true);
  select pg_catalog.count(*)::integer into v_count
  from public.client_services where organization_id = p_org_id and status <> 'draft';
  return query
  select public.client_service_reporting_key(
      v_actor.actor_user_id, service.id, p_org_id
    ),
    coalesce(public.command_center_safe_label(client.name), 'Client'),
    definition.code,
    coalesce(public.command_center_safe_label(definition.name), 'Client Service'),
    service.status, coalesce(report.revision, 0), v_count, v_count > p_limit
  from public.client_services as service
  join public.clients as client
    on client.organization_id = service.organization_id and client.id = service.client_id
  join public.service_definitions as definition
    on definition.organization_id = service.organization_id
    and definition.id = service.service_definition_id
  left join public.client_service_reports as report
    on report.organization_id = service.organization_id
    and report.client_service_id = service.id
  where service.organization_id = p_org_id and service.status <> 'draft'
  order by pg_catalog.lower(client.name) collate pg_catalog."C",
    pg_catalog.lower(definition.name) collate pg_catalog."C", service.id
  limit p_limit;
end
$$;

create function public.client_service_report_preview_internal(
  p_org_id uuid, p_actor_user_id uuid, p_client_service_key text,
  p_window_start date, p_window_end date, p_source_limit integer
)
returns table(
  client_service_id uuid, report_revision bigint,
  client_name text, service_code text, service_name text, service_status text,
  organization_timezone text, local_today date,
  playbook_version integer, playbook_applied_on date,
  request_lineage_available boolean,
  expected_occurrence_count integer, materialized_occurrence_count integer,
  missing_occurrence_count integer, unexpected_occurrence_count integer,
  satisfied_occurrence_count integer, waived_occurrence_count integer,
  open_occurrence_count integer, overdue_occurrence_count integer,
  on_time_satisfied_count integer,
  standard_request_count integer, requested_request_count integer,
  received_request_count integer, resolved_request_count integer,
  canceled_request_count integer,
  priority_code text, summary_text text, evaluated_source_count integer,
  is_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_service public.client_services; v_timezone text; v_timezone_complete boolean;
  v_today date; v_client_name text; v_service_code text; v_service_name text;
  v_report_revision bigint := 0; v_application_id uuid; v_playbook_version integer;
  v_playbook_applied_on date; v_expected integer := 0; v_actual integer := 0;
  v_missing integer := 0; v_unexpected integer := 0; v_satisfied integer := 0;
  v_waived integer := 0; v_open integer := 0; v_overdue integer := 0;
  v_on_time integer := 0; v_requests integer := 0; v_requested integer := 0;
  v_received integer := 0; v_resolved integer := 0; v_canceled integer := 0;
  v_source_count integer := 0; v_truncated boolean := false;
  v_complete boolean := false; v_priority text; v_summary text;
begin
  if p_actor_user_id is null or p_client_service_key is null
    or p_client_service_key !~ '^msp1_[0-9a-f]{64}$'
    or p_window_start is null or p_window_end is null
    or p_window_start > p_window_end
    or p_window_end - p_window_start not between 0 and 365
    or p_source_limit is null or p_source_limit not between 1 and 1000
  then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;
  select service.* into v_service
  from public.client_services as service
  where service.organization_id = p_org_id and service.status <> 'draft'
    and public.client_service_reporting_key(
      p_actor_user_id, service.id, p_org_id
    ) = p_client_service_key;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select coalesce(public.command_center_safe_label(client.name), 'Client'),
    definition.code,
    coalesce(public.command_center_safe_label(definition.name), 'Client Service'),
    organization.timezone,
    organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names as timezone_name
      where timezone_name.name = organization.timezone
    ), coalesce(report.revision, 0)
  into v_client_name, v_service_code, v_service_name,
    v_timezone, v_timezone_complete, v_report_revision
  from public.clients as client
  join public.service_definitions as definition
    on definition.organization_id = v_service.organization_id
    and definition.id = v_service.service_definition_id
  join public.organizations as organization on organization.id = v_service.organization_id
  left join public.client_service_reports as report
    on report.organization_id = v_service.organization_id
    and report.client_service_id = v_service.id
  where client.organization_id = v_service.organization_id
    and client.id = v_service.client_id;

  select application.id, version.version_number,
    case when v_timezone_complete
      then pg_catalog.timezone(v_timezone, application.applied_at)::date end
  into v_application_id, v_playbook_version, v_playbook_applied_on
  from public.service_delivery_playbook_applications as application
  join public.service_delivery_playbook_versions as version
    on version.organization_id = application.organization_id
    and version.id = application.playbook_version_id
  where application.organization_id = p_org_id
    and application.client_service_id = v_service.id;

  if not v_timezone_complete then
    return query select v_service.id, v_report_revision, v_client_name,
      v_service_code, v_service_name, v_service.status, null::text, null::date,
      v_playbook_version, null::date, v_application_id is not null,
      0, 0, 0, 0, 0, 0, 0, 0, 0,
      case when v_application_id is null then null else 0 end,
      case when v_application_id is null then null else 0 end,
      case when v_application_id is null then null else 0 end,
      case when v_application_id is null then null else 0 end,
      case when v_application_id is null then null else 0 end,
      'incomplete'::text,
      'Report preview is incomplete and cannot be finalized.'::text,
      0, false, false;
    return;
  end if;
  v_today := pg_catalog.timezone(v_timezone, pg_catalog.statement_timestamp())::date;
  if p_window_end > v_today then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_FUTURE_WINDOW';
  end if;

  with expected as materialized (
    select obligation.id as obligation_id, day.value::date as scheduled_on
    from public.service_obligations as obligation
    cross join lateral pg_catalog.generate_series(
      p_window_start::timestamp, p_window_end::timestamp, interval '1 day'
    ) as day(value)
    where obligation.organization_id = p_org_id
      and obligation.client_service_id = v_service.id
      and public.next_service_obligation_due_on(
        obligation.schedule_type, obligation.anchor_on, day.value::date
      ) = day.value::date
      and public.service_occurrence_day_eligible(
        p_org_id, obligation.id, v_service.id, day.value::date, v_timezone
      )
  ), actual as materialized (
    select occurrence.*
    from public.service_obligation_occurrences as occurrence
    where occurrence.organization_id = p_org_id
      and occurrence.client_service_id = v_service.id
      and occurrence.scheduled_on between p_window_start and p_window_end
  ), occurrence_counts as (
    select
      (select pg_catalog.count(*)::integer from expected) as expected_count,
      (select pg_catalog.count(*)::integer from actual) as actual_count,
      (select pg_catalog.count(*)::integer from expected
        left join actual on actual.service_obligation_id = expected.obligation_id
          and actual.scheduled_on = expected.scheduled_on
        where actual.id is null) as missing_count,
      (select pg_catalog.count(*)::integer from actual
        left join expected on expected.obligation_id = actual.service_obligation_id
          and expected.scheduled_on = actual.scheduled_on
        where expected.obligation_id is null) as unexpected_count,
      (select pg_catalog.count(*)::integer from actual where status = 'satisfied') as satisfied_count,
      (select pg_catalog.count(*)::integer from actual where status = 'waived') as waived_count,
      (select pg_catalog.count(*)::integer from actual where status = 'open') as open_count,
      (select pg_catalog.count(*)::integer from actual
        where status = 'open' and scheduled_on < v_today) as overdue_count,
      (select pg_catalog.count(*)::integer from actual
        where status = 'satisfied'
          and pg_catalog.timezone(v_timezone, satisfied_at)::date <= scheduled_on) as on_time_count
  ), request_counts as (
    select pg_catalog.count(*)::integer as request_count,
      pg_catalog.count(*) filter (where request.state = 'requested')::integer as requested_count,
      pg_catalog.count(*) filter (where request.state = 'received')::integer as received_count,
      pg_catalog.count(*) filter (where request.state = 'resolved')::integer as resolved_count,
      pg_catalog.count(*) filter (where request.state = 'canceled')::integer as canceled_count
    from public.service_delivery_playbook_application_requests as lineage
    join public.client_requests as request
      on request.organization_id = lineage.organization_id
      and request.id = lineage.client_request_id
      and request.sensitivity = 'standard'
      and request.due_on between p_window_start and p_window_end
    where lineage.organization_id = p_org_id
      and lineage.application_id = v_application_id
  )
  select occurrence.expected_count, occurrence.actual_count,
    occurrence.missing_count, occurrence.unexpected_count,
    occurrence.satisfied_count, occurrence.waived_count,
    occurrence.open_count, occurrence.overdue_count, occurrence.on_time_count,
    request.request_count, request.requested_count, request.received_count,
    request.resolved_count, request.canceled_count
  into v_expected, v_actual, v_missing, v_unexpected,
    v_satisfied, v_waived, v_open, v_overdue, v_on_time,
    v_requests, v_requested, v_received, v_resolved, v_canceled
  from occurrence_counts as occurrence cross join request_counts as request;

  v_source_count := v_expected + case when v_application_id is null then 0 else v_requests end;
  v_source_count := v_source_count + v_actual;
  v_truncated := v_source_count > p_source_limit;
  v_complete := v_missing = 0 and v_unexpected = 0 and not v_truncated;
  v_priority := case
    when not v_complete then 'incomplete'
    when v_overdue > 0 or (v_application_id is not null and v_requested > 0)
      then 'overdue'
    when v_open > 0 or (v_application_id is not null and v_received > 0)
      then 'attention'
    when v_waived > 0 or (v_application_id is not null and v_canceled > 0)
      then 'exception'
    when v_expected > 0 then 'healthy'
    else 'no_evidence'
  end;
  v_summary := case when not v_complete then
      'Report preview is incomplete and cannot be finalized.'
    else pg_catalog.format(
      '%s scheduled delivery items: %s completed, %s waived, %s open.%s',
      v_expected, v_satisfied, v_waived, v_open,
      case when v_application_id is null
        then ' Client Request metrics are unavailable without Playbook lineage.'
        else pg_catalog.format(' %s standard Client Requests are linked.', v_requests)
      end
    ) end;
  return query select v_service.id, v_report_revision, v_client_name,
    v_service_code, v_service_name, v_service.status, v_timezone, v_today,
    v_playbook_version, v_playbook_applied_on, v_application_id is not null,
    v_expected, v_actual, v_missing, v_unexpected, v_satisfied, v_waived,
    v_open, v_overdue, v_on_time,
    case when v_application_id is null then null else v_requests end,
    case when v_application_id is null then null else v_requested end,
    case when v_application_id is null then null else v_received end,
    case when v_application_id is null then null else v_resolved end,
    case when v_application_id is null then null else v_canceled end,
    v_priority, v_summary, v_source_count, v_truncated, v_complete;
end
$$;

create function public.preview_client_service_report(
  p_org_id uuid, p_client_service_key text,
  p_window_start date, p_window_end date, p_source_limit integer default 500
)
returns table(
  client_service_key text, current_report_revision bigint,
  client_name text, service_code text, service_name text, service_status text,
  organization_timezone text, local_today date,
  playbook_version integer, playbook_applied_on date,
  request_lineage_available boolean,
  expected_occurrence_count integer, materialized_occurrence_count integer,
  missing_occurrence_count integer, unexpected_occurrence_count integer,
  satisfied_occurrence_count integer, waived_occurrence_count integer,
  open_occurrence_count integer, overdue_occurrence_count integer,
  on_time_satisfied_count integer,
  standard_request_count integer, requested_request_count integer,
  received_request_count integer, resolved_request_count integer,
  canceled_request_count integer,
  priority_code text, summary_text text, evaluated_source_count integer,
  is_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  select * into v_actor from public.resolve_client_service_reporting_actor(p_org_id, true);
  return query
  select p_client_service_key, preview.report_revision,
    preview.client_name, preview.service_code, preview.service_name,
    preview.service_status, preview.organization_timezone, preview.local_today,
    preview.playbook_version, preview.playbook_applied_on,
    preview.request_lineage_available, preview.expected_occurrence_count,
    preview.materialized_occurrence_count, preview.missing_occurrence_count,
    preview.unexpected_occurrence_count, preview.satisfied_occurrence_count,
    preview.waived_occurrence_count, preview.open_occurrence_count,
    preview.overdue_occurrence_count, preview.on_time_satisfied_count,
    preview.standard_request_count, preview.requested_request_count,
    preview.received_request_count, preview.resolved_request_count,
    preview.canceled_request_count, preview.priority_code,
    preview.summary_text, preview.evaluated_source_count,
    preview.is_truncated, preview.evaluation_complete
  from public.client_service_report_preview_internal(
    p_org_id, v_actor.actor_user_id, p_client_service_key,
    p_window_start, p_window_end, p_source_limit
  ) as preview;
end
$$;

create function public.client_service_report_result(
  p_snapshot jsonb, p_replayed boolean
)
returns table(
  report_key text, report_snapshot_key text, report_revision bigint,
  priority_code text, summary_text text,
  operator_summary_text text, operator_priorities_text text,
  expected_occurrence_count integer, satisfied_occurrence_count integer,
  waived_occurrence_count integer, open_occurrence_count integer,
  standard_request_count integer, evaluation_complete boolean, replayed boolean
)
language sql immutable security definer set search_path = '' as $$
  select p_snapshot->>'report_key', p_snapshot->>'report_snapshot_key',
    (p_snapshot->>'report_revision')::bigint, p_snapshot->>'priority_code',
    p_snapshot->>'summary_text', p_snapshot->>'operator_summary_text',
    p_snapshot->>'operator_priorities_text',
    (p_snapshot->>'expected_occurrence_count')::integer,
    (p_snapshot->>'satisfied_occurrence_count')::integer,
    (p_snapshot->>'waived_occurrence_count')::integer,
    (p_snapshot->>'open_occurrence_count')::integer,
    case when p_snapshot->'standard_request_count' = 'null'::jsonb then null
      else (p_snapshot->>'standard_request_count')::integer end,
    true, p_replayed
$$;

create function public.finalize_client_service_report(
  p_org_id uuid, p_client_service_key text,
  p_window_start date, p_window_end date, p_source_limit integer,
  p_operator_summary_text text, p_operator_priorities_text text,
  p_expected_revision bigint, p_operation_id uuid
)
returns table(
  report_key text, report_snapshot_key text, report_revision bigint,
  priority_code text, summary_text text,
  operator_summary_text text, operator_priorities_text text,
  expected_occurrence_count integer, satisfied_occurrence_count integer,
  waived_occurrence_count integer, open_occurrence_count integer,
  standard_request_count integer, evaluation_complete boolean, replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_target_id uuid; v_report public.client_service_reports;
  v_existing public.client_service_report_operations; v_preview record;
  v_previous_snapshot_id uuid; v_snapshot_id uuid := pg_catalog.gen_random_uuid();
  v_event_id uuid; v_fingerprint text; v_result jsonb;
  v_operator_summary text; v_operator_priorities text;
  v_now timestamptz := pg_catalog.transaction_timestamp();
begin
  select * into v_actor from public.resolve_client_service_reporting_actor(p_org_id, true);
  if p_operation_id is null or p_expected_revision is null or p_expected_revision < 0 then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;
  v_operator_summary := public.canonical_client_service_report_operator_text(
    p_operator_summary_text
  );
  v_operator_priorities := public.canonical_client_service_report_operator_text(
    p_operator_priorities_text
  );
  v_fingerprint := public.client_service_report_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.client-service-report-command.v1', 'finalize', p_client_service_key,
    p_window_start, p_window_end, p_source_limit,
    v_operator_summary, v_operator_priorities, p_expected_revision
  ));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'atlas_client_service_report_operation:' || p_org_id::text || ':' || p_operation_id::text, 0
  ));
  select * into v_existing from public.client_service_report_operations
  where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.operation_type <> 'finalize'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '55000', message = 'CLIENT_SERVICE_REPORT_OPERATION_CONFLICT';
    end if;
    return query select * from public.client_service_report_result(
      v_existing.result_snapshot, true
    );
    return;
  end if;

  select service.id into v_target_id
  from public.client_services as service
  where service.organization_id = p_org_id and service.status <> 'draft'
    and public.client_service_reporting_key(
      v_actor.actor_user_id, service.id, p_org_id
    ) = p_client_service_key;
  if v_target_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'atlas_client_service_report:' || p_org_id::text || ':' || v_target_id::text, 0
  ));
  select * into v_report from public.client_service_reports
  where organization_id = p_org_id and client_service_id = v_target_id
  for update;
  if not found then
    if p_expected_revision <> 0 then
      raise exception using errcode = '40001', message = 'CLIENT_SERVICE_REPORT_STALE_REVISION';
    end if;
    insert into public.client_service_reports(organization_id, client_service_id)
    values (p_org_id, v_target_id) returning * into v_report;
  end if;
  if v_report.revision <> p_expected_revision then
    raise exception using errcode = '40001', message = 'CLIENT_SERVICE_REPORT_STALE_REVISION';
  end if;

  perform 1 from public.client_services
  where organization_id = p_org_id and id = v_target_id for share;
  perform 1 from public.service_obligations
  where organization_id = p_org_id and client_service_id = v_target_id
  order by id for share;
  perform 1 from public.service_obligation_occurrences
  where organization_id = p_org_id and client_service_id = v_target_id
    and scheduled_on between p_window_start and p_window_end
  order by id for share;
  perform 1 from public.client_requests as request
  join public.service_delivery_playbook_application_requests as lineage
    on lineage.organization_id = request.organization_id
    and lineage.client_request_id = request.id
  join public.service_delivery_playbook_applications as application
    on application.organization_id = lineage.organization_id
    and application.id = lineage.application_id
  where application.client_service_id = v_target_id
  order by request.id for share of request;

  select * into v_preview
  from public.client_service_report_preview_internal(
    p_org_id, v_actor.actor_user_id, p_client_service_key,
    p_window_start, p_window_end, p_source_limit
  );
  if not v_preview.evaluation_complete or v_preview.is_truncated then
    raise exception using errcode = '55000', message = 'CLIENT_SERVICE_REPORT_INCOMPLETE';
  end if;
  select snapshot.id into v_previous_snapshot_id
  from public.client_service_report_snapshots as snapshot
  where snapshot.organization_id = p_org_id and snapshot.report_id = v_report.id
  order by snapshot.report_revision desc limit 1;

  insert into public.client_service_report_snapshots(
    id, organization_id, report_id, client_service_id, report_revision,
    supersedes_snapshot_id, window_start, window_end, organization_timezone,
    client_name, service_code, service_name, service_status,
    playbook_version, playbook_applied_on, request_lineage_available,
    expected_occurrence_count, materialized_occurrence_count,
    satisfied_occurrence_count, waived_occurrence_count, open_occurrence_count,
    overdue_occurrence_count, on_time_satisfied_count,
    standard_request_count, requested_request_count, received_request_count,
    resolved_request_count, canceled_request_count, priority_code, summary_text,
    operator_summary_text, operator_priorities_text,
    evaluated_source_count, finalized_by_membership_id, finalized_at
  ) values (
    v_snapshot_id, p_org_id, v_report.id, v_target_id, v_report.revision + 1,
    v_previous_snapshot_id, p_window_start, p_window_end,
    v_preview.organization_timezone, v_preview.client_name,
    v_preview.service_code, v_preview.service_name, v_preview.service_status,
    v_preview.playbook_version, v_preview.playbook_applied_on,
    v_preview.request_lineage_available, v_preview.expected_occurrence_count,
    v_preview.materialized_occurrence_count, v_preview.satisfied_occurrence_count,
    v_preview.waived_occurrence_count, v_preview.open_occurrence_count,
    v_preview.overdue_occurrence_count, v_preview.on_time_satisfied_count,
    v_preview.standard_request_count, v_preview.requested_request_count,
    v_preview.received_request_count, v_preview.resolved_request_count,
    v_preview.canceled_request_count, v_preview.priority_code,
    v_preview.summary_text, v_operator_summary, v_operator_priorities,
    v_preview.evaluated_source_count,
    v_actor.actor_membership_id, v_now
  );
  update public.client_service_reports
  set revision = revision + 1, updated_at = v_now
  where organization_id = p_org_id and id = v_report.id;
  insert into public.client_service_report_events(
    organization_id, report_id, snapshot_id, actor_membership_id,
    event_type, previous_revision, current_revision, occurred_at
  ) values (
    p_org_id, v_report.id, v_snapshot_id, v_actor.actor_membership_id,
    case when v_report.revision = 0 then 'finalized' else 'corrected' end,
    v_report.revision, v_report.revision + 1, v_now
  ) returning id into v_event_id;
  v_result := pg_catalog.jsonb_build_object(
    'report_key', public.client_service_report_key(
      v_actor.actor_user_id, v_report.id, p_org_id
    ),
    'report_snapshot_key', public.client_service_report_snapshot_key(
      v_actor.actor_user_id, v_snapshot_id, p_org_id
    ),
    'report_revision', v_report.revision + 1,
    'priority_code', v_preview.priority_code,
    'summary_text', v_preview.summary_text,
    'operator_summary_text', v_operator_summary,
    'operator_priorities_text', v_operator_priorities,
    'expected_occurrence_count', v_preview.expected_occurrence_count,
    'satisfied_occurrence_count', v_preview.satisfied_occurrence_count,
    'waived_occurrence_count', v_preview.waived_occurrence_count,
    'open_occurrence_count', v_preview.open_occurrence_count,
    'standard_request_count', v_preview.standard_request_count
  );
  insert into public.client_service_report_operations(
    organization_id, operation_id, actor_user_id, operation_type,
    request_fingerprint_sha256_checksum, report_id, snapshot_id,
    event_id, result_snapshot, created_at
  ) values (
    p_org_id, p_operation_id, v_actor.actor_user_id, 'finalize',
    v_fingerprint, v_report.id, v_snapshot_id, v_event_id, v_result, v_now
  );
  return query select * from public.client_service_report_result(v_result, false);
end
$$;

create function public.get_finalized_client_service_reports(
  p_org_id uuid, p_limit integer default 50
)
returns table(
  report_key text, report_snapshot_key text, supersedes_snapshot_key text,
  client_service_key text, report_revision bigint, is_current boolean,
  window_start date, window_end date, organization_timezone text,
  client_name text, service_code text, service_name text, service_status text,
  playbook_version integer, playbook_applied_on date,
  request_lineage_available boolean,
  expected_occurrence_count integer, satisfied_occurrence_count integer,
  waived_occurrence_count integer, open_occurrence_count integer,
  overdue_occurrence_count integer, on_time_satisfied_count integer,
  standard_request_count integer, requested_request_count integer,
  received_request_count integer, resolved_request_count integer,
  canceled_request_count integer, priority_code text, summary_text text,
  operator_summary_text text, operator_priorities_text text,
  finalized_at timestamptz, evaluated_report_count integer,
  is_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_count integer;
begin
  if p_limit is null or p_limit not between 1 and 100 then
    raise exception using errcode = '22023', message = 'CLIENT_SERVICE_REPORT_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_client_service_reporting_actor(p_org_id, false);
  select pg_catalog.count(*)::integer into v_count
  from public.client_service_report_snapshots where organization_id = p_org_id;
  return query
  with rows as (
    select public.client_service_report_key(
        v_actor.actor_user_id, report.id, p_org_id
      ) as report_key,
      public.client_service_report_snapshot_key(
        v_actor.actor_user_id, snapshot.id, p_org_id
      ) as snapshot_key,
      case when snapshot.supersedes_snapshot_id is null then null else
        public.client_service_report_snapshot_key(
          v_actor.actor_user_id, snapshot.supersedes_snapshot_id, p_org_id
        ) end as supersedes_key,
      public.client_service_reporting_key(
        v_actor.actor_user_id, snapshot.client_service_id, p_org_id
      ) as service_key,
      snapshot.*, snapshot.report_revision = report.revision as current_row
    from public.client_service_report_snapshots as snapshot
    join public.client_service_reports as report
      on report.organization_id = snapshot.organization_id
      and report.id = snapshot.report_id
    where snapshot.organization_id = p_org_id
    order by snapshot.finalized_at desc, snapshot.id
    limit p_limit
  )
  select rows.report_key, rows.snapshot_key, rows.supersedes_key,
    rows.service_key, rows.report_revision, rows.current_row,
    rows.window_start, rows.window_end, rows.organization_timezone,
    rows.client_name, rows.service_code, rows.service_name, rows.service_status,
    rows.playbook_version, rows.playbook_applied_on,
    rows.request_lineage_available, rows.expected_occurrence_count,
    rows.satisfied_occurrence_count, rows.waived_occurrence_count,
    rows.open_occurrence_count, rows.overdue_occurrence_count,
    rows.on_time_satisfied_count, rows.standard_request_count,
    rows.requested_request_count, rows.received_request_count,
    rows.resolved_request_count, rows.canceled_request_count,
    rows.priority_code, rows.summary_text, rows.operator_summary_text,
    rows.operator_priorities_text, rows.finalized_at,
    v_count, v_count > p_limit, v_count <= p_limit
  from rows
  union all
  select null::text, null::text, null::text, null::text, null::bigint,
    null::boolean, null::date, null::date, null::text, null::text,
    null::text, null::text, null::text, null::integer, null::date,
    null::boolean, null::integer, null::integer, null::integer,
    null::integer, null::integer, null::integer, null::integer,
    null::integer, null::integer, null::integer, null::integer,
    null::text, null::text, null::text, null::text,
    null::timestamptz, 0, false, true
  where v_count = 0;
end
$$;

alter function public.reject_client_service_report_evidence_mutation() owner to postgres;
alter function public.guard_client_service_report_mutation() owner to postgres;
alter function public.resolve_client_service_reporting_actor(uuid, boolean) owner to postgres;
alter function public.client_service_reporting_key(uuid, uuid, uuid) owner to postgres;
alter function public.client_service_report_key(uuid, uuid, uuid) owner to postgres;
alter function public.client_service_report_snapshot_key(uuid, uuid, uuid) owner to postgres;
alter function public.client_service_report_fingerprint(jsonb) owner to postgres;
alter function public.canonical_client_service_report_operator_text(text) owner to postgres;
alter function public.client_service_report_preview_internal(
  uuid, uuid, text, date, date, integer
) owner to postgres;
alter function public.client_service_report_result(jsonb, boolean) owner to postgres;
alter function public.get_client_service_reporting_options(uuid, integer) owner to postgres;
alter function public.preview_client_service_report(
  uuid, text, date, date, integer
) owner to postgres;
alter function public.finalize_client_service_report(
  uuid, text, date, date, integer, text, text, bigint, uuid
) owner to postgres;
alter function public.get_finalized_client_service_reports(uuid, integer) owner to postgres;

revoke all on function public.reject_client_service_report_evidence_mutation(),
  public.guard_client_service_report_mutation(),
  public.resolve_client_service_reporting_actor(uuid, boolean),
  public.client_service_reporting_key(uuid, uuid, uuid),
  public.client_service_report_key(uuid, uuid, uuid),
  public.client_service_report_snapshot_key(uuid, uuid, uuid),
  public.client_service_report_fingerprint(jsonb),
  public.canonical_client_service_report_operator_text(text),
  public.client_service_report_preview_internal(uuid, uuid, text, date, date, integer),
  public.client_service_report_result(jsonb, boolean)
from public, anon, authenticated, service_role;

revoke all on function public.get_client_service_reporting_options(uuid, integer),
  public.preview_client_service_report(uuid, text, date, date, integer),
  public.finalize_client_service_report(
    uuid, text, date, date, integer, text, text, bigint, uuid
  ),
  public.get_finalized_client_service_reports(uuid, integer)
from public, anon, service_role;
grant execute on function public.get_client_service_reporting_options(uuid, integer),
  public.preview_client_service_report(uuid, text, date, date, integer),
  public.finalize_client_service_report(
    uuid, text, date, date, integer, text, text, bigint, uuid
  ),
  public.get_finalized_client_service_reports(uuid, integer)
to authenticated;

comment on table public.client_service_report_snapshots is
  'Immutable finalized Client Service reporting evidence. Corrections create a new superseding revision; live source evidence is never overwritten.';
comment on function public.preview_client_service_report(
  uuid, text, date, date, integer
) is
  'Provider-only bounded Client-local live preview over exact Service, occurrence, Playbook, and standard Request lineage with explicit completeness.';
comment on function public.finalize_client_service_report(
  uuid, text, date, date, integer, text, text, bigint, uuid
) is
  'Replay- and stale-safe finalization that refuses incomplete previews and persists one immutable normalized snapshot revision.';

-- Managed Lead Intake and Follow-Up V1. Generic managed-service leads remain
-- separate from Direct Mail Opportunities and their financial/campaign lineage.

create type public.managed_lead_stage as enum (
  'new', 'follow_up', 'qualified', 'closed_won', 'closed_lost'
);
create type public.managed_lead_contact_channel as enum (
  'email', 'phone', 'meeting', 'other'
);
create type public.managed_lead_contact_outcome as enum (
  'connected', 'left_message', 'no_answer', 'email_sent', 'meeting_held', 'other'
);

create table public.managed_leads (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  provider_organization_id uuid not null references public.organizations(id),
  managed_relationship_id uuid not null,
  created_by_assignment_id uuid not null,
  assigned_assignment_id uuid not null,
  business_name text not null,
  contact_name text not null,
  contact_email text,
  contact_phone text,
  source_label text not null,
  context_note text,
  stage public.managed_lead_stage not null default 'new',
  next_follow_up_on date,
  version bigint not null default 1 check (version > 0),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint managed_leads_organization_id_key unique (organization_id, id),
  constraint managed_leads_created_assignment_fk foreign key (
    created_by_assignment_id, managed_relationship_id,
    provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments (
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint managed_leads_assigned_assignment_fk foreign key (
    assigned_assignment_id, managed_relationship_id,
    provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments (
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint managed_leads_follow_up_check check (
    (stage in ('new', 'follow_up', 'qualified') and next_follow_up_on is not null)
    or (stage in ('closed_won', 'closed_lost') and next_follow_up_on is null)
  ),
  constraint managed_leads_contact_check check (
    contact_email is not null or contact_phone is not null
  )
);

create table public.managed_lead_contact_attempts (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  managed_lead_id uuid not null,
  actor_membership_id uuid not null,
  actor_assignment_id uuid not null,
  channel public.managed_lead_contact_channel not null,
  outcome public.managed_lead_contact_outcome not null,
  summary text not null,
  resulting_stage public.managed_lead_stage not null,
  next_follow_up_on date,
  lead_version bigint not null check (lead_version > 1),
  attempted_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint managed_lead_attempts_org_lead_fk foreign key (
    organization_id, managed_lead_id
  ) references public.managed_leads (organization_id, id),
  constraint managed_lead_attempts_actor_fk foreign key (
    organization_id, actor_membership_id
  ) references public.organization_memberships (organization_id, id),
  constraint managed_lead_attempts_result_check check (
    (resulting_stage in ('follow_up', 'qualified') and next_follow_up_on is not null)
    or (resulting_stage in ('closed_won', 'closed_lost') and next_follow_up_on is null)
  ),
  constraint managed_lead_attempts_org_lead_id_key unique (
    organization_id, managed_lead_id, id
  )
);

create table public.managed_lead_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  managed_lead_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  operation_type text not null check (
    operation_type in ('create_lead', 'record_contact_attempt')
  ),
  request_fingerprint_sha256_checksum text not null check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  contact_attempt_id uuid,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  primary key (organization_id, operation_id),
  foreign key (organization_id, managed_lead_id)
    references public.managed_leads (organization_id, id),
  foreign key (organization_id, managed_lead_id, contact_attempt_id)
    references public.managed_lead_contact_attempts (
      organization_id, managed_lead_id, id
    ),
  check (
    (operation_type = 'create_lead' and contact_attempt_id is null)
    or (operation_type = 'record_contact_attempt' and contact_attempt_id is not null)
  )
);

alter table public.managed_leads owner to postgres;
alter table public.managed_lead_contact_attempts owner to postgres;
alter table public.managed_lead_operations owner to postgres;
alter table public.managed_leads enable row level security;
alter table public.managed_lead_contact_attempts enable row level security;
alter table public.managed_lead_operations enable row level security;
revoke all on table public.managed_leads,
  public.managed_lead_contact_attempts,
  public.managed_lead_operations from public, anon, authenticated, service_role;

create function public.reject_managed_lead_evidence_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  raise exception using errcode = '55000', message = 'MANAGED_LEAD_INVARIANT_FAILURE';
end
$$;

create function public.guard_managed_lead_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE'
    or pg_catalog.current_setting('atlas.managed_lead_mutation', true) <> 'allowed'
    or old.organization_id is distinct from new.organization_id
    or old.provider_organization_id is distinct from new.provider_organization_id
    or old.managed_relationship_id is distinct from new.managed_relationship_id
    or old.created_by_assignment_id is distinct from new.created_by_assignment_id
    or old.assigned_assignment_id is distinct from new.assigned_assignment_id
    or old.business_name is distinct from new.business_name
    or old.contact_name is distinct from new.contact_name
    or old.contact_email is distinct from new.contact_email
    or old.contact_phone is distinct from new.contact_phone
    or old.source_label is distinct from new.source_label
    or old.context_note is distinct from new.context_note
    or old.created_at is distinct from new.created_at
    or new.version <> old.version + 1
    or new.stage not in ('follow_up', 'qualified', 'closed_won', 'closed_lost')
    or old.stage in ('closed_won', 'closed_lost')
  then
    raise exception using errcode = '55000', message = 'MANAGED_LEAD_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

create trigger managed_leads_guard_mutation before update or delete
on public.managed_leads for each row execute function public.guard_managed_lead_mutation();
create trigger managed_lead_attempts_reject_mutation before update or delete
on public.managed_lead_contact_attempts for each row
execute function public.reject_managed_lead_evidence_mutation();
create trigger managed_lead_operations_reject_mutation before update or delete
on public.managed_lead_operations for each row
execute function public.reject_managed_lead_evidence_mutation();

create function public.managed_lead_command_fingerprint(p_request jsonb)
returns text language sql immutable security definer set search_path = '' as $$
  select pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(p_request::text, 'UTF8'), 'sha256'
  ), 'hex')
$$;

create function public.canonical_managed_lead_text(
  p_value text, p_max_length integer, p_required boolean
)
returns text language plpgsql immutable security definer set search_path = '' as $$
declare v_value text;
begin
  v_value := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
  if p_max_length is null or p_max_length < 1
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
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

create function public.resolve_managed_lead_actor_context(p_org_id uuid)
returns table(
  actor_user_id uuid, actor_membership_id uuid,
  actor_role public.organization_role, provider_organization_id uuid,
  managed_relationship_id uuid, managed_assignment_id uuid
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_managed record;
begin
  select * into v_managed
  from public.resolve_active_managed_service_context(p_org_id, 'sales');
  if v_managed.effective_role not in (
    'administrator', 'sales_manager', 'salesperson'
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  return query select v_managed.actor_user_id,
    v_managed.execution_membership_id, v_managed.effective_role,
    v_managed.provider_organization_id, v_managed.relationship_id,
    v_managed.assignment_id;
end
$$;

create function public.managed_lead_key(
  p_actor_user_id uuid, p_lead_id uuid, p_organization_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'managed-lead', p_actor_user_id, p_lead_id, p_organization_id
  )
$$;

create function public.managed_lead_assignee_key(
  p_actor_user_id uuid, p_assignment_id uuid, p_relationship_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'managed-lead-assignee', p_actor_user_id, p_assignment_id, p_relationship_id
  )
$$;

create function public.get_managed_lead_assignees(p_org_id uuid)
returns table(
  assignee_key text, assignee_name text,
  effective_role public.organization_role, is_current_actor boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  select * into v_actor from public.resolve_managed_lead_actor_context(p_org_id);
  return query
  select public.managed_lead_assignee_key(
      v_actor.actor_user_id, assignment.id, assignment.relationship_id
    ),
    coalesce(public.command_center_safe_label(profile.display_name), 'Assigned operator'),
    assignment.effective_role,
    assignment.id = v_actor.managed_assignment_id
  from public.managed_service_operator_assignments as assignment
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.provider_organization_id = assignment.provider_organization_id
    and relationship.client_organization_id = assignment.client_organization_id
    and relationship.status = 'active'
    and 'sales' = any(relationship.scopes)
  join public.organization_memberships as provider_membership
    on provider_membership.id = assignment.provider_membership_id
    and provider_membership.organization_id = assignment.provider_organization_id
    and provider_membership.user_id = assignment.operator_user_id
    and provider_membership.status = 'active'
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = assignment.client_organization_id
    and execution_membership.user_id = assignment.operator_user_id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  join public.profiles as profile on profile.id = assignment.operator_user_id
    and profile.status = 'active'
  where assignment.relationship_id = v_actor.managed_relationship_id
    and assignment.client_organization_id = p_org_id
    and assignment.status = 'active'
    and 'sales' = any(assignment.scopes)
    and assignment.scopes <@ relationship.scopes
    and assignment.effective_role in ('administrator', 'sales_manager', 'salesperson')
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
    and (
      v_actor.actor_role in ('administrator', 'sales_manager')
      or assignment.id = v_actor.managed_assignment_id
    )
  order by assignment.id <> v_actor.managed_assignment_id,
    pg_catalog.lower(coalesce(profile.display_name, '')), assignment.id;
end
$$;

create function public.create_managed_lead(
  p_org_id uuid, p_assignee_key text, p_business_name text,
  p_contact_name text, p_contact_email text, p_contact_phone text,
  p_source_label text, p_context_note text, p_next_follow_up_on date,
  p_operation_id uuid
)
returns table(
  lead_key text, lead_stage public.managed_lead_stage,
  lead_version bigint, replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_assignee public.managed_service_operator_assignments;
  v_lead public.managed_leads; v_existing public.managed_lead_operations;
  v_business text; v_contact text; v_email text; v_phone text;
  v_source text; v_note text; v_fingerprint text; v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_managed_lead_actor_context(p_org_id);
  if p_assignee_key is null or p_assignee_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operation_id is null or p_next_follow_up_on is null
  then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
  end if;
  v_business := public.canonical_managed_lead_text(p_business_name, 160, true);
  v_contact := public.canonical_managed_lead_text(p_contact_name, 160, true);
  v_source := public.canonical_managed_lead_text(p_source_label, 80, true);
  if p_context_note is not null then
    v_note := public.canonical_managed_lead_text(p_context_note, 2000, true);
  end if;
  if p_contact_email is not null then
    v_email := pg_catalog.lower(public.canonical_managed_lead_text(
      p_contact_email, 320, true
    ));
    if v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then
      raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
    end if;
  end if;
  if p_contact_phone is not null then
    v_phone := public.canonical_managed_lead_text(p_contact_phone, 40, true);
    if v_phone !~ '^\+?[0-9() .-]{7,40}$' then
      raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
    end if;
  end if;
  if v_email is null and v_phone is null then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
  end if;
  select assignment.* into v_assignee
  from public.managed_service_operator_assignments as assignment
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.status = 'active' and 'sales' = any(relationship.scopes)
  join public.organization_memberships as provider_membership
    on provider_membership.id = assignment.provider_membership_id
    and provider_membership.organization_id = assignment.provider_organization_id
    and provider_membership.user_id = assignment.operator_user_id
    and provider_membership.status = 'active'
  join public.organization_memberships as execution_membership
    on execution_membership.id = assignment.execution_membership_id
    and execution_membership.organization_id = assignment.client_organization_id
    and execution_membership.user_id = assignment.operator_user_id
    and execution_membership.status = 'archived'
    and execution_membership.role = assignment.effective_role
  where assignment.relationship_id = v_actor.managed_relationship_id
    and assignment.client_organization_id = p_org_id
    and assignment.status = 'active' and 'sales' = any(assignment.scopes)
    and assignment.scopes <@ relationship.scopes
    and assignment.effective_role in ('administrator', 'sales_manager', 'salesperson')
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
    and public.managed_lead_assignee_key(
      v_actor.actor_user_id, assignment.id, assignment.relationship_id
    ) = p_assignee_key
    and (v_actor.actor_role in ('administrator', 'sales_manager')
      or assignment.id = v_actor.managed_assignment_id)
  for share of assignment, relationship, provider_membership, execution_membership;
  if v_assignee.id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_fingerprint := public.managed_lead_command_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.managed-lead-command.v1', 'create_lead', p_assignee_key,
    v_business, v_contact, v_email, v_phone, v_source, v_note,
    p_next_follow_up_on
  ));
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing from public.managed_lead_operations
  where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.operation_type <> 'create_lead'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'MANAGED_LEAD_OPERATION_CONFLICT';
    end if;
    return query select v_existing.result_snapshot->>'lead_key',
      (v_existing.result_snapshot->>'lead_stage')::public.managed_lead_stage,
      (v_existing.result_snapshot->>'lead_version')::bigint, true;
    return;
  end if;
  insert into public.managed_leads(
    organization_id, provider_organization_id, managed_relationship_id,
    created_by_assignment_id, assigned_assignment_id, business_name,
    contact_name, contact_email, contact_phone, source_label, context_note,
    next_follow_up_on
  ) values (
    p_org_id, v_actor.provider_organization_id, v_actor.managed_relationship_id,
    v_actor.managed_assignment_id, v_assignee.id, v_business,
    v_contact, v_email, v_phone, v_source, v_note, p_next_follow_up_on
  ) returning * into v_lead;
  v_snapshot := pg_catalog.jsonb_build_object(
    'lead_key', public.managed_lead_key(v_actor.actor_user_id, v_lead.id, p_org_id),
    'lead_stage', v_lead.stage, 'lead_version', v_lead.version
  );
  insert into public.managed_lead_operations(
    organization_id, operation_id, managed_lead_id, actor_user_id,
    operation_type, request_fingerprint_sha256_checksum, result_snapshot
  ) values (p_org_id, p_operation_id, v_lead.id, v_actor.actor_user_id,
    'create_lead', v_fingerprint, v_snapshot);
  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id, scope, action
  ) values ('delegated_mutation', v_actor.actor_user_id,
    v_actor.provider_organization_id, p_org_id, v_actor.managed_relationship_id,
    v_actor.managed_assignment_id, 'sales', 'create_managed_lead');
  return query select v_snapshot->>'lead_key', v_lead.stage, v_lead.version, false;
end
$$;

create function public.record_managed_lead_contact_attempt(
  p_org_id uuid, p_lead_key text,
  p_channel public.managed_lead_contact_channel,
  p_outcome public.managed_lead_contact_outcome, p_summary text,
  p_resulting_stage public.managed_lead_stage, p_next_follow_up_on date,
  p_operation_id uuid, p_expected_version bigint
)
returns table(
  lead_key text, lead_stage public.managed_lead_stage,
  lead_version bigint, replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_lead public.managed_leads;
  v_existing public.managed_lead_operations; v_summary text;
  v_fingerprint text; v_attempt_id uuid; v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_managed_lead_actor_context(p_org_id);
  if p_lead_key is null or p_lead_key !~ '^msp1_[0-9a-f]{64}$'
    or p_channel is null or p_outcome is null or p_operation_id is null
    or p_expected_version is null
    or p_resulting_stage not in ('follow_up', 'qualified', 'closed_won', 'closed_lost')
    or ((p_resulting_stage in ('follow_up', 'qualified')) <> (p_next_follow_up_on is not null))
  then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
  end if;
  v_summary := public.canonical_managed_lead_text(p_summary, 2000, true);
  v_fingerprint := public.managed_lead_command_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.managed-lead-command.v1', 'record_contact_attempt', p_lead_key,
    p_channel, p_outcome, v_summary, p_resulting_stage,
    p_next_follow_up_on, p_expected_version
  ));
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select * into v_existing from public.managed_lead_operations
  where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.operation_type <> 'record_contact_attempt'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using errcode = '23505', message = 'MANAGED_LEAD_OPERATION_CONFLICT';
    end if;
    return query select v_existing.result_snapshot->>'lead_key',
      (v_existing.result_snapshot->>'lead_stage')::public.managed_lead_stage,
      (v_existing.result_snapshot->>'lead_version')::bigint, true;
    return;
  end if;
  select lead.* into v_lead from public.managed_leads as lead
  where lead.organization_id = p_org_id
    and lead.managed_relationship_id = v_actor.managed_relationship_id
    and public.managed_lead_key(v_actor.actor_user_id, lead.id, p_org_id) = p_lead_key
    and (v_actor.actor_role in ('administrator', 'sales_manager')
      or lead.assigned_assignment_id = v_actor.managed_assignment_id)
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_lead.version <> p_expected_version then
    raise exception using errcode = '40001', message = 'MANAGED_LEAD_STALE_VERSION';
  end if;
  if v_lead.stage in ('closed_won', 'closed_lost') then
    raise exception using errcode = '55000', message = 'MANAGED_LEAD_INVALID_TRANSITION';
  end if;
  perform pg_catalog.set_config('atlas.managed_lead_mutation', 'allowed', true);
  update public.managed_leads set stage = p_resulting_stage,
    next_follow_up_on = p_next_follow_up_on, version = version + 1,
    updated_at = pg_catalog.transaction_timestamp()
  where organization_id = p_org_id and id = v_lead.id returning * into v_lead;
  perform pg_catalog.set_config('atlas.managed_lead_mutation', '', true);
  insert into public.managed_lead_contact_attempts(
    organization_id, managed_lead_id, actor_membership_id,
    actor_assignment_id, channel, outcome, summary, resulting_stage,
    next_follow_up_on, lead_version
  ) values (p_org_id, v_lead.id, v_actor.actor_membership_id,
    v_actor.managed_assignment_id, p_channel, p_outcome, v_summary,
    p_resulting_stage, p_next_follow_up_on, v_lead.version)
  returning id into v_attempt_id;
  v_snapshot := pg_catalog.jsonb_build_object('lead_key', p_lead_key,
    'lead_stage', v_lead.stage, 'lead_version', v_lead.version);
  insert into public.managed_lead_operations(
    organization_id, operation_id, managed_lead_id, actor_user_id,
    operation_type, request_fingerprint_sha256_checksum,
    contact_attempt_id, result_snapshot
  ) values (p_org_id, p_operation_id, v_lead.id, v_actor.actor_user_id,
    'record_contact_attempt', v_fingerprint, v_attempt_id, v_snapshot);
  insert into public.managed_service_events(
    event_kind, actor_user_id, provider_organization_id,
    client_organization_id, relationship_id, assignment_id, scope, action
  ) values ('delegated_mutation', v_actor.actor_user_id,
    v_actor.provider_organization_id, p_org_id, v_actor.managed_relationship_id,
    v_actor.managed_assignment_id, 'sales', 'record_managed_lead_contact_attempt');
  return query select p_lead_key, v_lead.stage, v_lead.version, false;
end
$$;

create function public.get_managed_leads(p_org_id uuid, p_limit integer default 100)
returns table(
  lead_key text, business_name text, contact_name text,
  contact_email text, contact_phone text, source_label text,
  context_note text, lead_stage public.managed_lead_stage,
  assigned_operator_name text, next_follow_up_on date,
  lead_version bigint, contact_attempt_count integer,
  last_contact_attempt_at timestamptz, urgency_code text,
  evaluated_lead_count integer, is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_count integer; v_local_today date;
  v_timezone_complete boolean;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_managed_lead_actor_context(p_org_id);
  select case when organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names where name = organization.timezone
    ) then pg_catalog.timezone(
      organization.timezone, pg_catalog.statement_timestamp()
    )::date end,
    organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names where name = organization.timezone
    )
  into v_local_today, v_timezone_complete
  from public.organizations as organization where organization.id = p_org_id;
  select pg_catalog.count(*)::integer into v_count
  from public.managed_leads as lead
  where lead.organization_id = p_org_id
    and lead.managed_relationship_id = v_actor.managed_relationship_id
    and (v_actor.actor_role in ('administrator', 'sales_manager')
      or lead.assigned_assignment_id = v_actor.managed_assignment_id);
  return query
  select public.managed_lead_key(v_actor.actor_user_id, lead.id, p_org_id),
    lead.business_name, lead.contact_name, lead.contact_email,
    lead.contact_phone, lead.source_label, lead.context_note, lead.stage,
    coalesce(public.command_center_safe_label(profile.display_name), 'Assigned operator'),
    lead.next_follow_up_on, lead.version,
    pg_catalog.count(attempt.id)::integer, pg_catalog.max(attempt.attempted_at),
    case when lead.stage in ('closed_won', 'closed_lost') then 'closed'
      when lead.next_follow_up_on < v_local_today then 'overdue'
      when lead.next_follow_up_on = v_local_today then 'due_today'
      else 'upcoming' end,
    v_count, v_count > p_limit, v_timezone_complete and v_count <= p_limit
  from public.managed_leads as lead
  join public.managed_service_operator_assignments as assignment
    on assignment.id = lead.assigned_assignment_id
    and assignment.relationship_id = lead.managed_relationship_id
    and assignment.status = 'active'
    and 'sales' = any(assignment.scopes)
  join public.profiles as profile on profile.id = assignment.operator_user_id
  left join public.managed_lead_contact_attempts as attempt
    on attempt.organization_id = lead.organization_id
    and attempt.managed_lead_id = lead.id
  where lead.organization_id = p_org_id
    and lead.managed_relationship_id = v_actor.managed_relationship_id
    and (v_actor.actor_role in ('administrator', 'sales_manager')
      or lead.assigned_assignment_id = v_actor.managed_assignment_id)
  group by lead.id, profile.display_name
  order by lead.stage in ('closed_won', 'closed_lost'),
    lead.next_follow_up_on nulls last, lead.created_at, lead.id
  limit p_limit;
  if not found then
    return query select null::text, null::text, null::text,
      null::text, null::text, null::text, null::text,
      null::public.managed_lead_stage, null::text, null::date,
      null::bigint, null::integer, null::timestamptz, null::text,
      v_count, false, v_timezone_complete;
  end if;
end
$$;

alter function public.reject_managed_lead_evidence_mutation() owner to postgres;
alter function public.guard_managed_lead_mutation() owner to postgres;
alter function public.managed_lead_command_fingerprint(jsonb) owner to postgres;
alter function public.canonical_managed_lead_text(text, integer, boolean) owner to postgres;
alter function public.resolve_managed_lead_actor_context(uuid) owner to postgres;
alter function public.managed_lead_key(uuid, uuid, uuid) owner to postgres;
alter function public.managed_lead_assignee_key(uuid, uuid, uuid) owner to postgres;
alter function public.get_managed_lead_assignees(uuid) owner to postgres;
alter function public.create_managed_lead(
  uuid, text, text, text, text, text, text, text, date, uuid
) owner to postgres;
alter function public.record_managed_lead_contact_attempt(
  uuid, text, public.managed_lead_contact_channel,
  public.managed_lead_contact_outcome, text, public.managed_lead_stage,
  date, uuid, bigint
) owner to postgres;
alter function public.get_managed_leads(uuid, integer) owner to postgres;

revoke all on function public.reject_managed_lead_evidence_mutation(),
  public.guard_managed_lead_mutation(),
  public.managed_lead_command_fingerprint(jsonb),
  public.canonical_managed_lead_text(text, integer, boolean),
  public.resolve_managed_lead_actor_context(uuid),
  public.managed_lead_key(uuid, uuid, uuid),
  public.managed_lead_assignee_key(uuid, uuid, uuid)
from public, anon, authenticated, service_role;
revoke all on function public.get_managed_lead_assignees(uuid),
  public.create_managed_lead(
    uuid, text, text, text, text, text, text, text, date, uuid
  ),
  public.record_managed_lead_contact_attempt(
    uuid, text, public.managed_lead_contact_channel,
    public.managed_lead_contact_outcome, text, public.managed_lead_stage,
    date, uuid, bigint
  ), public.get_managed_leads(uuid, integer)
from public, anon, service_role;
grant execute on function public.get_managed_lead_assignees(uuid),
  public.create_managed_lead(
    uuid, text, text, text, text, text, text, text, date, uuid
  ),
  public.record_managed_lead_contact_attempt(
    uuid, text, public.managed_lead_contact_channel,
    public.managed_lead_contact_outcome, text, public.managed_lead_stage,
    date, uuid, bigint
  ), public.get_managed_leads(uuid, integer)
to authenticated;

comment on table public.managed_leads is
  'Private managed-service lead intake, intentionally separate from Direct Mail Opportunities and financial fields.';
comment on table public.managed_lead_contact_attempts is
  'Immutable evidence of managed lead contact attempts and resulting follow-up state.';
comment on table public.managed_lead_operations is
  'Immutable exact-replay evidence for managed lead commands.';
comment on function public.get_managed_leads(uuid, integer) is
  'Bounded selected-managed-context lead projection with Client-local urgency and explicit completeness.';

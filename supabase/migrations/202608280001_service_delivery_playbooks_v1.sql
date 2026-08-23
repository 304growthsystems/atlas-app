-- Service Delivery Playbooks V1. Playbooks configure existing authoritative
-- Service, Obligation, and Client Request aggregates; they are not workflows.

create type public.service_delivery_playbook_state as enum (
  'draft', 'active', 'retired'
);

create table public.service_delivery_playbooks (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  service_definition_id uuid not null,
  created_by_membership_id uuid not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_delivery_playbooks_organization_id_key
    unique (organization_id, id),
  constraint service_delivery_playbooks_definition_fk
    foreign key (organization_id, service_definition_id)
    references public.service_definitions(organization_id, id),
  constraint service_delivery_playbooks_creator_fk
    foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_delivery_playbooks_one_definition_key
    unique (organization_id, service_definition_id)
);

create table public.service_delivery_playbook_versions (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  playbook_id uuid not null,
  version_number integer not null check (version_number > 0),
  state public.service_delivery_playbook_state not null default 'draft',
  revision bigint not null default 1 check (revision > 0),
  name text not null,
  description text,
  created_by_membership_id uuid not null,
  activated_by_membership_id uuid,
  activated_at timestamptz,
  retired_by_membership_id uuid,
  retired_at timestamptz,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_delivery_playbook_versions_organization_id_key
    unique (organization_id, id),
  constraint service_delivery_playbook_versions_lineage_key
    unique (organization_id, playbook_id, version_number),
  constraint service_delivery_playbook_versions_playbook_fk
    foreign key (organization_id, playbook_id)
    references public.service_delivery_playbooks(organization_id, id),
  constraint service_delivery_playbook_versions_creator_fk
    foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_delivery_playbook_versions_activator_fk
    foreign key (organization_id, activated_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_delivery_playbook_versions_retirer_fk
    foreign key (organization_id, retired_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_delivery_playbook_versions_name_check check (
    name = pg_catalog.btrim(pg_catalog.normalize(name, 'NFKC'))
    and pg_catalog.char_length(name) between 1 and 160
    and name !~ '[<>[:cntrl:]]'
  ),
  constraint service_delivery_playbook_versions_description_check check (
    description is null or (
      description = pg_catalog.btrim(pg_catalog.normalize(description, 'NFKC'))
      and pg_catalog.char_length(description) between 1 and 2000
      and description !~ '[<>[:cntrl:]]'
    )
  ),
  constraint service_delivery_playbook_versions_state_evidence_check check (
    (state = 'draft' and activated_by_membership_id is null
      and activated_at is null and retired_by_membership_id is null
      and retired_at is null)
    or (state = 'active' and activated_by_membership_id is not null
      and activated_at is not null and retired_by_membership_id is null
      and retired_at is null)
    or (state = 'retired' and activated_by_membership_id is not null
      and activated_at is not null and retired_by_membership_id is not null
      and retired_at is not null)
  )
);

create unique index service_delivery_playbook_versions_one_draft_idx
  on public.service_delivery_playbook_versions(organization_id, playbook_id)
  where state = 'draft';
create unique index service_delivery_playbook_versions_one_active_idx
  on public.service_delivery_playbook_versions(organization_id, playbook_id)
  where state = 'active';

create table public.service_delivery_playbook_obligation_templates (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  playbook_version_id uuid not null,
  family_code text not null,
  title text not null,
  instructions text,
  schedule_type text not null,
  first_due_offset_days integer not null,
  completion_evidence_required boolean not null,
  responsible_role public.organization_role not null,
  display_order integer not null,
  constraint service_delivery_playbook_obligation_templates_org_id_key
    unique (organization_id, id),
  constraint service_delivery_playbook_obligation_templates_lineage_key
    unique (organization_id, playbook_version_id, id),
  constraint service_delivery_playbook_obligation_templates_family_key
    unique (organization_id, playbook_version_id, family_code),
  constraint service_delivery_playbook_obligation_templates_order_key
    unique (organization_id, playbook_version_id, display_order),
  constraint service_delivery_playbook_obligation_templates_version_fk
    foreign key (organization_id, playbook_version_id)
    references public.service_delivery_playbook_versions(organization_id, id),
  constraint service_delivery_playbook_obligation_templates_family_check
    check (family_code ~ '^[a-z][a-z0-9_]{0,39}$'),
  constraint service_delivery_playbook_obligation_templates_schedule_check
    check (schedule_type in ('one_time', 'weekly', 'monthly')),
  constraint service_delivery_playbook_obligation_templates_offset_check
    check (first_due_offset_days between 0 and 3650),
  constraint service_delivery_playbook_obligation_templates_evidence_check
    check (completion_evidence_required),
  constraint service_delivery_playbook_obligation_templates_role_check
    check (responsible_role in ('owner', 'administrator')),
  constraint service_delivery_playbook_obligation_templates_order_check
    check (display_order between 1 and 1000)
);

create table public.service_delivery_playbook_request_templates (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  playbook_version_id uuid not null,
  family_code text not null,
  kind public.client_request_kind not null,
  title text not null,
  instructions text not null,
  channel public.client_request_channel not null,
  sensitivity public.client_request_sensitivity not null,
  first_due_offset_days integer not null,
  responsible_role public.organization_role not null,
  display_order integer not null,
  constraint service_delivery_playbook_request_templates_org_id_key
    unique (organization_id, id),
  constraint service_delivery_playbook_request_templates_lineage_key
    unique (organization_id, playbook_version_id, id),
  constraint service_delivery_playbook_request_templates_family_key
    unique (organization_id, playbook_version_id, family_code),
  constraint service_delivery_playbook_request_templates_order_key
    unique (organization_id, playbook_version_id, display_order),
  constraint service_delivery_playbook_request_templates_version_fk
    foreign key (organization_id, playbook_version_id)
    references public.service_delivery_playbook_versions(organization_id, id),
  constraint service_delivery_playbook_request_templates_family_check
    check (family_code ~ '^[a-z][a-z0-9_]{0,39}$'),
  constraint service_delivery_playbook_request_templates_offset_check
    check (first_due_offset_days between 0 and 3650),
  constraint service_delivery_playbook_request_templates_role_check
    check (responsible_role in ('owner', 'administrator')),
  constraint service_delivery_playbook_request_templates_order_check
    check (display_order between 1 and 1000)
);

create table public.service_delivery_playbook_applications (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  playbook_version_id uuid not null,
  client_service_id uuid not null,
  primary_owner_membership_id uuid not null,
  first_due_on date not null,
  applied_by_membership_id uuid not null,
  applied_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_delivery_playbook_applications_organization_id_key
    unique (organization_id, id),
  constraint service_delivery_playbook_applications_version_lineage_key
    unique (organization_id, id, playbook_version_id),
  constraint service_delivery_playbook_applications_client_service_key
    unique (organization_id, client_service_id),
  constraint service_delivery_playbook_applications_version_fk
    foreign key (organization_id, playbook_version_id)
    references public.service_delivery_playbook_versions(organization_id, id),
  constraint service_delivery_playbook_applications_client_service_fk
    foreign key (organization_id, client_service_id)
    references public.client_services(organization_id, id),
  constraint service_delivery_playbook_applications_owner_fk
    foreign key (organization_id, primary_owner_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_delivery_playbook_applications_actor_fk
    foreign key (organization_id, applied_by_membership_id)
    references public.organization_memberships(organization_id, id)
);

create table public.service_delivery_playbook_application_obligations (
  organization_id uuid not null,
  application_id uuid not null,
  playbook_version_id uuid not null,
  template_id uuid not null,
  service_obligation_id uuid not null,
  constraint service_delivery_playbook_application_obligations_pkey
    primary key (organization_id, application_id, template_id),
  constraint service_delivery_playbook_application_obligations_application_fk
    foreign key (organization_id, application_id, playbook_version_id)
    references public.service_delivery_playbook_applications(
      organization_id, id, playbook_version_id
    ),
  constraint service_delivery_playbook_application_obligations_template_fk
    foreign key (organization_id, playbook_version_id, template_id)
    references public.service_delivery_playbook_obligation_templates(
      organization_id, playbook_version_id, id
    ),
  constraint service_delivery_playbook_application_obligations_obligation_fk
    foreign key (organization_id, service_obligation_id)
    references public.service_obligations(organization_id, id),
  constraint service_delivery_playbook_application_obligations_result_key
    unique (organization_id, service_obligation_id)
);

create table public.service_delivery_playbook_application_requests (
  organization_id uuid not null,
  application_id uuid not null,
  playbook_version_id uuid not null,
  template_id uuid not null,
  client_request_id uuid not null,
  constraint service_delivery_playbook_application_requests_pkey
    primary key (organization_id, application_id, template_id),
  constraint service_delivery_playbook_application_requests_application_fk
    foreign key (organization_id, application_id, playbook_version_id)
    references public.service_delivery_playbook_applications(
      organization_id, id, playbook_version_id
    ),
  constraint service_delivery_playbook_application_requests_template_fk
    foreign key (organization_id, playbook_version_id, template_id)
    references public.service_delivery_playbook_request_templates(
      organization_id, playbook_version_id, id
    ),
  constraint service_delivery_playbook_application_requests_request_fk
    foreign key (organization_id, client_request_id)
    references public.client_requests(organization_id, id),
  constraint service_delivery_playbook_application_requests_result_key
    unique (organization_id, client_request_id)
);

create table public.service_delivery_playbook_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  playbook_version_id uuid not null,
  application_id uuid,
  actor_membership_id uuid not null,
  event_type text not null check (event_type in (
    'draft_created', 'draft_replaced', 'activated', 'retired', 'applied'
  )),
  previous_revision bigint,
  current_revision bigint not null check (current_revision > 0),
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_delivery_playbook_events_version_fk
    foreign key (organization_id, playbook_version_id)
    references public.service_delivery_playbook_versions(organization_id, id),
  constraint service_delivery_playbook_events_application_fk
    foreign key (organization_id, application_id)
    references public.service_delivery_playbook_applications(organization_id, id),
  constraint service_delivery_playbook_events_actor_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint service_delivery_playbook_events_lineage_key
    unique (organization_id, playbook_version_id, id)
);

create table public.service_delivery_playbook_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  operation_type text not null check (operation_type in (
    'create_draft', 'replace_draft', 'activate_version', 'apply_version'
  )),
  request_fingerprint_sha256_checksum text not null check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  playbook_version_id uuid not null,
  event_id uuid not null,
  result_snapshot jsonb not null check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  ),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint service_delivery_playbook_operations_pkey
    primary key (organization_id, operation_id),
  constraint service_delivery_playbook_operations_version_fk
    foreign key (organization_id, playbook_version_id)
    references public.service_delivery_playbook_versions(organization_id, id),
  constraint service_delivery_playbook_operations_event_fk
    foreign key (organization_id, playbook_version_id, event_id)
    references public.service_delivery_playbook_events(
      organization_id, playbook_version_id, id
    ),
  constraint service_delivery_playbook_operations_event_key unique (event_id)
);

alter table public.service_delivery_playbooks owner to postgres;
alter table public.service_delivery_playbook_versions owner to postgres;
alter table public.service_delivery_playbook_obligation_templates owner to postgres;
alter table public.service_delivery_playbook_request_templates owner to postgres;
alter table public.service_delivery_playbook_applications owner to postgres;
alter table public.service_delivery_playbook_application_obligations owner to postgres;
alter table public.service_delivery_playbook_application_requests owner to postgres;
alter table public.service_delivery_playbook_events owner to postgres;
alter table public.service_delivery_playbook_operations owner to postgres;

alter table public.service_delivery_playbooks enable row level security;
alter table public.service_delivery_playbook_versions enable row level security;
alter table public.service_delivery_playbook_obligation_templates enable row level security;
alter table public.service_delivery_playbook_request_templates enable row level security;
alter table public.service_delivery_playbook_applications enable row level security;
alter table public.service_delivery_playbook_application_obligations enable row level security;
alter table public.service_delivery_playbook_application_requests enable row level security;
alter table public.service_delivery_playbook_events enable row level security;
alter table public.service_delivery_playbook_operations enable row level security;

revoke all on table public.service_delivery_playbooks,
  public.service_delivery_playbook_versions,
  public.service_delivery_playbook_obligation_templates,
  public.service_delivery_playbook_request_templates,
  public.service_delivery_playbook_applications,
  public.service_delivery_playbook_application_obligations,
  public.service_delivery_playbook_application_requests,
  public.service_delivery_playbook_events,
  public.service_delivery_playbook_operations
from public, anon, authenticated, service_role;

create function public.reject_service_delivery_playbook_evidence_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  raise exception using
    errcode = '55000', message = 'SERVICE_PLAYBOOK_EVIDENCE_IMMUTABLE';
end
$$;

create function public.guard_service_delivery_playbook_identity_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  raise exception using
    errcode = '55000', message = 'SERVICE_PLAYBOOK_IDENTITY_IMMUTABLE';
end
$$;

create function public.guard_service_delivery_playbook_version_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if pg_catalog.current_setting('atlas.service_playbook_mutation', true)
    is distinct from 'allowed'
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_PLAYBOOK_VERSION_IMMUTABLE';
  end if;
  if old.id is distinct from new.id
    or old.organization_id is distinct from new.organization_id
    or old.playbook_id is distinct from new.playbook_id
    or old.version_number is distinct from new.version_number
    or old.created_by_membership_id is distinct from new.created_by_membership_id
    or old.created_at is distinct from new.created_at
    or new.revision <> old.revision + 1
    or new.updated_at <= old.updated_at
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_PLAYBOOK_VERSION_INVARIANT_FAILURE';
  end if;
  if old.state = 'draft' and new.state = 'draft' then
    if new.activated_by_membership_id is not null or new.activated_at is not null
      or new.retired_by_membership_id is not null or new.retired_at is not null
    then
      raise exception using errcode = '55000',
        message = 'SERVICE_PLAYBOOK_VERSION_INVARIANT_FAILURE';
    end if;
  elsif old.state = 'draft' and new.state = 'active' then
    if new.name is distinct from old.name or new.description is distinct from old.description
      or new.activated_by_membership_id is null or new.activated_at is null
      or new.retired_by_membership_id is not null or new.retired_at is not null
    then
      raise exception using errcode = '55000',
        message = 'SERVICE_PLAYBOOK_VERSION_INVARIANT_FAILURE';
    end if;
  elsif old.state = 'active' and new.state = 'retired' then
    if new.name is distinct from old.name or new.description is distinct from old.description
      or new.activated_by_membership_id is distinct from old.activated_by_membership_id
      or new.activated_at is distinct from old.activated_at
      or new.retired_by_membership_id is null or new.retired_at is null
    then
      raise exception using errcode = '55000',
        message = 'SERVICE_PLAYBOOK_VERSION_INVARIANT_FAILURE';
    end if;
  else
    raise exception using
      errcode = '55000', message = 'SERVICE_PLAYBOOK_VERSION_IMMUTABLE';
  end if;
  return new;
end
$$;

create function public.guard_service_delivery_playbook_template_mutation()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare v_version_id uuid; v_state public.service_delivery_playbook_state;
begin
  if pg_catalog.current_setting('atlas.service_playbook_mutation', true)
    is distinct from 'allowed'
  then
    raise exception using
      errcode = '55000', message = 'SERVICE_PLAYBOOK_TEMPLATE_IMMUTABLE';
  end if;
  v_version_id := case when tg_op = 'DELETE'
    then old.playbook_version_id else new.playbook_version_id end;
  select version.state into v_state
  from public.service_delivery_playbook_versions as version
  where version.id = v_version_id
  for share;
  if not found or v_state <> 'draft' then
    raise exception using
      errcode = '55000', message = 'SERVICE_PLAYBOOK_TEMPLATE_IMMUTABLE';
  end if;
  if tg_op = 'UPDATE' then
    raise exception using
      errcode = '55000', message = 'SERVICE_PLAYBOOK_TEMPLATE_REPLACE_REQUIRED';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end
$$;

create trigger service_delivery_playbooks_reject_mutation
before update or delete on public.service_delivery_playbooks
for each row execute function public.guard_service_delivery_playbook_identity_mutation();
create trigger service_delivery_playbook_versions_guard_mutation
before update or delete on public.service_delivery_playbook_versions
for each row execute function public.guard_service_delivery_playbook_version_mutation();
create trigger service_delivery_playbook_obligation_templates_guard_mutation
before insert or update or delete on public.service_delivery_playbook_obligation_templates
for each row execute function public.guard_service_delivery_playbook_template_mutation();
create trigger service_delivery_playbook_request_templates_guard_mutation
before insert or update or delete on public.service_delivery_playbook_request_templates
for each row execute function public.guard_service_delivery_playbook_template_mutation();
create trigger service_delivery_playbook_applications_reject_mutation
before update or delete on public.service_delivery_playbook_applications
for each row execute function public.reject_service_delivery_playbook_evidence_mutation();
create trigger service_delivery_playbook_application_obligations_reject_mutation
before update or delete on public.service_delivery_playbook_application_obligations
for each row execute function public.reject_service_delivery_playbook_evidence_mutation();
create trigger service_delivery_playbook_application_requests_reject_mutation
before update or delete on public.service_delivery_playbook_application_requests
for each row execute function public.reject_service_delivery_playbook_evidence_mutation();
create trigger service_delivery_playbook_events_reject_mutation
before update or delete on public.service_delivery_playbook_events
for each row execute function public.reject_service_delivery_playbook_evidence_mutation();
create trigger service_delivery_playbook_operations_reject_mutation
before update or delete on public.service_delivery_playbook_operations
for each row execute function public.reject_service_delivery_playbook_evidence_mutation();

create function public.canonical_service_delivery_playbook_text(
  p_value text, p_max_length integer, p_required boolean
)
returns text language plpgsql immutable security definer set search_path = '' as $$
declare v_value text;
begin
  if p_value is null then
    if p_required then
      raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_INPUT';
    end if;
    return null;
  end if;
  v_value := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
  if p_max_length is null or p_max_length < 1 or v_value = ''
    or pg_catalog.char_length(v_value) > p_max_length
    or v_value ~ '[<>[:cntrl:]]'
    or v_value ~ U&'[\00AD\061C\200B-\200F\202A-\202E\2060-\206F\FEFF\FFF9-\FFFB]'
    or v_value ~* '(password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)[[:space:]]*[:=]'
    or v_value ~ '(^|[^0-9])[0-9][0-9 -]{11,23}[0-9]([^0-9]|$)'
    or v_value ~ '(^|[^A-Za-z0-9])(sk|pk|rk)_[A-Za-z0-9_-]{16,}'
    or v_value ~ 'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'
  then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

create function public.service_delivery_playbook_fingerprint(p_request jsonb)
returns text language sql immutable security definer set search_path = '' as $$
  select pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(p_request::text, 'UTF8'), 'sha256'
  ), 'hex')
$$;

create function public.service_delivery_playbook_child_operation_id(
  p_operation_id uuid, p_label text
)
returns uuid language plpgsql immutable security definer set search_path = '' as $$
declare v_hash text;
begin
  if p_operation_id is null or p_label is null then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_INPUT';
  end if;
  v_hash := public.service_delivery_playbook_fingerprint(
    pg_catalog.jsonb_build_array('atlas.service-playbook-child.v1', p_operation_id, p_label)
  );
  return (pg_catalog.substr(v_hash, 1, 8) || '-' ||
    pg_catalog.substr(v_hash, 9, 4) || '-5' ||
    pg_catalog.substr(v_hash, 14, 3) || '-8' ||
    pg_catalog.substr(v_hash, 18, 3) || '-' ||
    pg_catalog.substr(v_hash, 21, 12))::uuid;
end
$$;

create function public.service_delivery_playbook_key(
  p_actor_user_id uuid, p_version_id uuid, p_org_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'service-playbook-version', p_actor_user_id, p_version_id, p_org_id
  )
$$;

create function public.service_delivery_playbook_application_key(
  p_actor_user_id uuid, p_application_id uuid, p_org_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'service-playbook-application', p_actor_user_id, p_application_id, p_org_id
  )
$$;

create function public.service_delivery_playbook_client_key(
  p_actor_user_id uuid, p_client_id uuid, p_org_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'service-playbook-client', p_actor_user_id, p_client_id, p_org_id
  )
$$;

create function public.service_delivery_playbook_owner_key(
  p_actor_user_id uuid, p_membership_id uuid, p_org_id uuid
)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'service-playbook-owner', p_actor_user_id, p_membership_id, p_org_id
  )
$$;

create function public.canonical_service_delivery_obligation_templates(p_templates jsonb)
returns jsonb language plpgsql immutable security definer set search_path = '' as $$
declare
  v_item jsonb; v_result jsonb := '[]'::jsonb; v_keys text[];
  v_family text; v_title text; v_instructions text; v_schedule text;
  v_offset integer; v_role text; v_order integer;
begin
  if p_templates is null or pg_catalog.jsonb_typeof(p_templates) <> 'array'
    or pg_catalog.jsonb_array_length(p_templates) not between 1 and 50
  then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
  end if;
  for v_item in select value from pg_catalog.jsonb_array_elements(p_templates) loop
    if pg_catalog.jsonb_typeof(v_item) <> 'object' then
      raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
    end if;
    select pg_catalog.array_agg(key order by key) into v_keys
    from pg_catalog.jsonb_object_keys(v_item) as keys(key);
    if v_keys is distinct from array[
      'completion_evidence_required','display_order','family_code',
      'first_due_offset_days','instructions','responsible_role','schedule_type','title'
    ]::text[]
      or pg_catalog.jsonb_typeof(v_item->'family_code') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'title') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'instructions') not in ('string','null')
      or pg_catalog.jsonb_typeof(v_item->'schedule_type') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'first_due_offset_days') <> 'number'
      or pg_catalog.jsonb_typeof(v_item->'completion_evidence_required') <> 'boolean'
      or pg_catalog.jsonb_typeof(v_item->'responsible_role') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'display_order') <> 'number'
      or (v_item->>'first_due_offset_days') !~ '^(0|[1-9][0-9]*)$'
      or (v_item->>'display_order') !~ '^[1-9][0-9]*$'
      or (v_item->>'completion_evidence_required') <> 'true'
    then
      raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
    end if;
    v_family := v_item->>'family_code';
    v_title := public.canonical_service_delivery_playbook_text(v_item->>'title',160,true);
    v_instructions := public.canonical_service_delivery_playbook_text(
      case when pg_catalog.jsonb_typeof(v_item->'instructions') = 'null'
        then null else v_item->>'instructions' end, 1000, false
    );
    v_schedule := v_item->>'schedule_type';
    v_offset := (v_item->>'first_due_offset_days')::integer;
    v_role := v_item->>'responsible_role';
    v_order := (v_item->>'display_order')::integer;
    if v_family !~ '^[a-z][a-z0-9_]{0,39}$'
      or v_schedule not in ('one_time','weekly','monthly')
      or v_offset not between 0 and 3650
      or v_role not in ('owner','administrator')
      or v_order not between 1 and 1000
    then
      raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
    end if;
    v_result := v_result || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'family_code',v_family,'title',v_title,'instructions',v_instructions,
      'schedule_type',v_schedule,'first_due_offset_days',v_offset,
      'completion_evidence_required',true,'responsible_role',v_role,
      'display_order',v_order
    ));
  end loop;
  if exists (
    select 1 from pg_catalog.jsonb_array_elements(v_result) as item(value)
    group by value->>'family_code' having count(*) > 1
  ) or exists (
    select 1 from pg_catalog.jsonb_array_elements(v_result) as item(value)
    group by value->>'display_order' having count(*) > 1
  ) then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
  end if;
  return (select pg_catalog.jsonb_agg(value order by
    (value->>'display_order')::integer, value->>'family_code')
    from pg_catalog.jsonb_array_elements(v_result));
end
$$;

create function public.canonical_service_delivery_request_templates(p_templates jsonb)
returns jsonb language plpgsql immutable security definer set search_path = '' as $$
declare
  v_item jsonb; v_result jsonb := '[]'::jsonb; v_keys text[];
  v_family text; v_kind text; v_title text; v_instructions text;
  v_channel text; v_sensitivity text; v_role text; v_offset integer; v_order integer;
begin
  if p_templates is null or pg_catalog.jsonb_typeof(p_templates) <> 'array'
    or pg_catalog.jsonb_array_length(p_templates) > 25
  then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
  end if;
  for v_item in select value from pg_catalog.jsonb_array_elements(p_templates) loop
    if pg_catalog.jsonb_typeof(v_item) <> 'object' then
      raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
    end if;
    select pg_catalog.array_agg(key order by key) into v_keys
    from pg_catalog.jsonb_object_keys(v_item) as keys(key);
    if v_keys is distinct from array[
      'channel','display_order','family_code','first_due_offset_days','instructions',
      'kind','responsible_role','sensitivity','title'
    ]::text[]
      or pg_catalog.jsonb_typeof(v_item->'family_code') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'kind') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'title') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'instructions') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'channel') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'sensitivity') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'first_due_offset_days') <> 'number'
      or pg_catalog.jsonb_typeof(v_item->'responsible_role') <> 'string'
      or pg_catalog.jsonb_typeof(v_item->'display_order') <> 'number'
      or (v_item->>'first_due_offset_days') !~ '^(0|[1-9][0-9]*)$'
      or (v_item->>'display_order') !~ '^[1-9][0-9]*$'
    then
      raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
    end if;
    v_family := v_item->>'family_code'; v_kind := v_item->>'kind';
    v_title := public.canonical_client_request_text(v_item->>'title',200,true);
    v_instructions := public.canonical_client_request_text(v_item->>'instructions',4000,true);
    v_channel := v_item->>'channel'; v_sensitivity := v_item->>'sensitivity';
    v_offset := (v_item->>'first_due_offset_days')::integer;
    v_role := v_item->>'responsible_role'; v_order := (v_item->>'display_order')::integer;
    if v_family !~ '^[a-z][a-z0-9_]{0,39}$'
      or v_kind not in ('information','asset','document','approval','confirmation')
      or v_channel not in ('email','phone','meeting','other')
      or v_sensitivity not in ('standard','restricted')
      or v_offset not between 0 and 3650
      or v_role not in ('owner','administrator')
      or v_order not between 1 and 1000
    then
      raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
    end if;
    v_result := v_result || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'family_code',v_family,'kind',v_kind,'title',v_title,
      'instructions',v_instructions,'channel',v_channel,'sensitivity',v_sensitivity,
      'first_due_offset_days',v_offset,'responsible_role',v_role,'display_order',v_order
    ));
  end loop;
  if exists (
    select 1 from pg_catalog.jsonb_array_elements(v_result) as item(value)
    group by value->>'family_code' having count(*) > 1
  ) or exists (
    select 1 from pg_catalog.jsonb_array_elements(v_result) as item(value)
    group by value->>'display_order' having count(*) > 1
  ) then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
  end if;
  return coalesce((select pg_catalog.jsonb_agg(value order by
    (value->>'display_order')::integer, value->>'family_code')
    from pg_catalog.jsonb_array_elements(v_result)), '[]'::jsonb);
end
$$;

create function public.claim_service_delivery_playbook_operation(
  p_org_id uuid, p_operation_id uuid, p_actor_user_id uuid,
  p_operation_type text, p_fingerprint text
)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_operation public.service_delivery_playbook_operations;
begin
  if p_operation_id is null then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_INPUT';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'atlas_service_playbook_operation:' || p_org_id::text || ':' || p_operation_id::text, 0
  ));
  select operation.* into v_operation
  from public.service_delivery_playbook_operations as operation
  where operation.organization_id = p_org_id and operation.operation_id = p_operation_id;
  if found then
    if v_operation.actor_user_id is distinct from p_actor_user_id
      or v_operation.operation_type is distinct from p_operation_type
      or v_operation.request_fingerprint_sha256_checksum is distinct from p_fingerprint
    then
      raise exception using errcode = '55000', message = 'SERVICE_PLAYBOOK_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.finish_service_delivery_playbook_operation(
  p_org_id uuid, p_operation_id uuid, p_actor_user_id uuid,
  p_actor_membership_id uuid, p_operation_type text, p_fingerprint text,
  p_version_id uuid, p_application_id uuid, p_event_type text,
  p_previous_revision bigint, p_current_revision bigint, p_snapshot jsonb
)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_event_id uuid;
begin
  insert into public.service_delivery_playbook_events(
    organization_id,playbook_version_id,application_id,actor_membership_id,
    event_type,previous_revision,current_revision
  ) values (
    p_org_id,p_version_id,p_application_id,p_actor_membership_id,
    p_event_type,p_previous_revision,p_current_revision
  ) returning id into v_event_id;
  insert into public.service_delivery_playbook_operations(
    organization_id,operation_id,actor_user_id,operation_type,
    request_fingerprint_sha256_checksum,playbook_version_id,event_id,result_snapshot
  ) values (
    p_org_id,p_operation_id,p_actor_user_id,p_operation_type,
    p_fingerprint,p_version_id,v_event_id,p_snapshot
  );
  return p_snapshot;
end
$$;

create function public.service_delivery_playbook_version_result(
  p_snapshot jsonb, p_replayed boolean
)
returns table(
  service_code text, playbook_key text, playbook_version integer,
  playbook_state public.service_delivery_playbook_state,
  playbook_revision bigint, name text, description text,
  obligation_template_count integer, request_template_count integer,
  replayed boolean
)
language sql immutable security definer set search_path = '' as $$
  select p_snapshot->>'service_code', p_snapshot->>'playbook_key',
    (p_snapshot->>'playbook_version')::integer,
    (p_snapshot->>'playbook_state')::public.service_delivery_playbook_state,
    (p_snapshot->>'playbook_revision')::bigint,
    p_snapshot->>'name', p_snapshot->>'description',
    (p_snapshot->>'obligation_template_count')::integer,
    (p_snapshot->>'request_template_count')::integer, p_replayed
$$;

create function public.create_service_delivery_playbook_draft(
  p_org_id uuid, p_service_code text, p_operation_id uuid,
  p_name text, p_description text
)
returns table(
  service_code text, playbook_key text, playbook_version integer,
  playbook_state public.service_delivery_playbook_state,
  playbook_revision bigint, name text, description text,
  obligation_template_count integer, request_template_count integer,
  replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_code text; v_name text; v_description text;
  v_definition public.service_definitions; v_playbook public.service_delivery_playbooks;
  v_version public.service_delivery_playbook_versions; v_fingerprint text; v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_service_definition_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_code := public.canonical_service_definition_code(p_service_code);
  v_name := public.canonical_service_delivery_playbook_text(p_name,160,true);
  v_description := public.canonical_service_delivery_playbook_text(p_description,2000,false);
  v_fingerprint := public.service_delivery_playbook_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.service-playbook-command.v1','create_draft',v_code,v_name,v_description
  ));
  v_snapshot := public.claim_service_delivery_playbook_operation(
    p_org_id,p_operation_id,v_actor.actor_user_id,'create_draft',v_fingerprint
  );
  if v_snapshot is not null then
    return query select * from public.service_delivery_playbook_version_result(v_snapshot,true);
    return;
  end if;
  select definition.* into v_definition from public.service_definitions as definition
  where definition.organization_id=p_org_id and definition.code=v_code for share;
  if not found or v_definition.status <> 'active' then
    raise exception using errcode = '55000', message = 'SERVICE_PLAYBOOK_SERVICE_INACTIVE';
  end if;
  insert into public.service_delivery_playbooks(
    organization_id,service_definition_id,created_by_membership_id
  ) values (p_org_id,v_definition.id,v_actor.actor_membership_id)
  on conflict (organization_id,service_definition_id) do nothing;
  select playbook.* into v_playbook from public.service_delivery_playbooks as playbook
  where playbook.organization_id=p_org_id
    and playbook.service_definition_id=v_definition.id for update;
  if exists (select 1 from public.service_delivery_playbook_versions as version
    where version.organization_id=p_org_id and version.playbook_id=v_playbook.id
      and version.state='draft')
  then
    raise exception using errcode = '55000', message = 'SERVICE_PLAYBOOK_DRAFT_EXISTS';
  end if;
  insert into public.service_delivery_playbook_versions(
    organization_id,playbook_id,version_number,name,description,created_by_membership_id
  ) values (
    p_org_id,v_playbook.id,
    coalesce((select max(version.version_number)+1
      from public.service_delivery_playbook_versions as version
      where version.organization_id=p_org_id and version.playbook_id=v_playbook.id),1),
    v_name,v_description,v_actor.actor_membership_id
  ) returning * into v_version;
  v_snapshot := pg_catalog.jsonb_build_object(
    'service_code',v_code,
    'playbook_key',public.service_delivery_playbook_key(v_actor.actor_user_id,v_version.id,p_org_id),
    'playbook_version',v_version.version_number,'playbook_state',v_version.state,
    'playbook_revision',v_version.revision,'name',v_version.name,
    'description',v_version.description,'obligation_template_count',0,
    'request_template_count',0
  );
  v_snapshot := public.finish_service_delivery_playbook_operation(
    p_org_id,p_operation_id,v_actor.actor_user_id,v_actor.actor_membership_id,
    'create_draft',v_fingerprint,v_version.id,null,'draft_created',null,1,v_snapshot
  );
  return query select * from public.service_delivery_playbook_version_result(v_snapshot,false);
end
$$;

create function public.replace_service_delivery_playbook_draft(
  p_org_id uuid, p_service_code text, p_playbook_key text,
  p_expected_revision bigint, p_operation_id uuid,
  p_name text, p_description text,
  p_obligation_templates jsonb, p_request_templates jsonb
)
returns table(
  service_code text, playbook_key text, playbook_version integer,
  playbook_state public.service_delivery_playbook_state,
  playbook_revision bigint, name text, description text,
  obligation_template_count integer, request_template_count integer,
  replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_code text; v_name text; v_description text;
  v_obligations jsonb; v_requests jsonb; v_item jsonb;
  v_version public.service_delivery_playbook_versions; v_fingerprint text; v_snapshot jsonb;
  v_roles integer;
begin
  select * into v_actor from public.resolve_service_definition_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_code := public.canonical_service_definition_code(p_service_code);
  v_name := public.canonical_service_delivery_playbook_text(p_name,160,true);
  v_description := public.canonical_service_delivery_playbook_text(p_description,2000,false);
  v_obligations := public.canonical_service_delivery_obligation_templates(p_obligation_templates);
  v_requests := public.canonical_service_delivery_request_templates(p_request_templates);
  select count(distinct role) into v_roles from (
    select value->>'responsible_role' as role from pg_catalog.jsonb_array_elements(v_obligations)
    union all
    select value->>'responsible_role' as role from pg_catalog.jsonb_array_elements(v_requests)
  ) as roles;
  if v_roles <> 1 or p_playbook_key is null or p_expected_revision is null then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_TEMPLATES';
  end if;
  v_fingerprint := public.service_delivery_playbook_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.service-playbook-command.v1','replace_draft',v_code,p_playbook_key,
    p_expected_revision,v_name,v_description,v_obligations,v_requests
  ));
  v_snapshot := public.claim_service_delivery_playbook_operation(
    p_org_id,p_operation_id,v_actor.actor_user_id,'replace_draft',v_fingerprint
  );
  if v_snapshot is not null then
    return query select * from public.service_delivery_playbook_version_result(v_snapshot,true);
    return;
  end if;
  select version.* into v_version
  from public.service_delivery_playbook_versions as version
  join public.service_delivery_playbooks as playbook
    on playbook.organization_id=version.organization_id and playbook.id=version.playbook_id
  join public.service_definitions as definition
    on definition.organization_id=playbook.organization_id
      and definition.id=playbook.service_definition_id
  where version.organization_id=p_org_id and definition.code=v_code
    and public.service_delivery_playbook_key(
      v_actor.actor_user_id,version.id,p_org_id)=p_playbook_key
  for update of version;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_version.revision <> p_expected_revision then
    raise exception using errcode = '40001', message = 'SERVICE_PLAYBOOK_STALE_VERSION';
  end if;
  if v_version.state <> 'draft' then
    raise exception using errcode = '55000', message = 'SERVICE_PLAYBOOK_VERSION_IMMUTABLE';
  end if;
  perform pg_catalog.set_config('atlas.service_playbook_mutation','allowed',true);
  delete from public.service_delivery_playbook_obligation_templates
  where organization_id=p_org_id and playbook_version_id=v_version.id;
  delete from public.service_delivery_playbook_request_templates
  where organization_id=p_org_id and playbook_version_id=v_version.id;
  for v_item in select value from pg_catalog.jsonb_array_elements(v_obligations) loop
    insert into public.service_delivery_playbook_obligation_templates(
      organization_id,playbook_version_id,family_code,title,instructions,
      schedule_type,first_due_offset_days,completion_evidence_required,
      responsible_role,display_order
    ) values (
      p_org_id,v_version.id,v_item->>'family_code',v_item->>'title',v_item->>'instructions',
      v_item->>'schedule_type',(v_item->>'first_due_offset_days')::integer,true,
      (v_item->>'responsible_role')::public.organization_role,
      (v_item->>'display_order')::integer
    );
  end loop;
  for v_item in select value from pg_catalog.jsonb_array_elements(v_requests) loop
    insert into public.service_delivery_playbook_request_templates(
      organization_id,playbook_version_id,family_code,kind,title,instructions,
      channel,sensitivity,first_due_offset_days,responsible_role,display_order
    ) values (
      p_org_id,v_version.id,v_item->>'family_code',
      (v_item->>'kind')::public.client_request_kind,v_item->>'title',v_item->>'instructions',
      (v_item->>'channel')::public.client_request_channel,
      (v_item->>'sensitivity')::public.client_request_sensitivity,
      (v_item->>'first_due_offset_days')::integer,
      (v_item->>'responsible_role')::public.organization_role,
      (v_item->>'display_order')::integer
    );
  end loop;
  update public.service_delivery_playbook_versions as version set
    name=v_name,description=v_description,revision=revision+1,
    updated_at=pg_catalog.statement_timestamp()
  where version.organization_id=p_org_id and version.id=v_version.id
  returning * into v_version;
  perform pg_catalog.set_config('atlas.service_playbook_mutation','',true);
  v_snapshot := pg_catalog.jsonb_build_object(
    'service_code',v_code,'playbook_key',p_playbook_key,
    'playbook_version',v_version.version_number,'playbook_state',v_version.state,
    'playbook_revision',v_version.revision,'name',v_version.name,
    'description',v_version.description,
    'obligation_template_count',pg_catalog.jsonb_array_length(v_obligations),
    'request_template_count',pg_catalog.jsonb_array_length(v_requests)
  );
  v_snapshot := public.finish_service_delivery_playbook_operation(
    p_org_id,p_operation_id,v_actor.actor_user_id,v_actor.actor_membership_id,
    'replace_draft',v_fingerprint,v_version.id,null,'draft_replaced',
    p_expected_revision,v_version.revision,v_snapshot
  );
  return query select * from public.service_delivery_playbook_version_result(v_snapshot,false);
end
$$;

create function public.activate_service_delivery_playbook_version(
  p_org_id uuid, p_service_code text, p_playbook_key text,
  p_expected_revision bigint, p_operation_id uuid
)
returns table(
  service_code text, playbook_key text, playbook_version integer,
  playbook_state public.service_delivery_playbook_state,
  playbook_revision bigint, name text, description text,
  obligation_template_count integer, request_template_count integer,
  replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_code text; v_version public.service_delivery_playbook_versions;
  v_previous public.service_delivery_playbook_versions; v_fingerprint text; v_snapshot jsonb;
  v_obligation_count integer; v_request_count integer; v_now timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor from public.resolve_service_definition_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_code := public.canonical_service_definition_code(p_service_code);
  if p_playbook_key is null or p_expected_revision is null then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_INPUT';
  end if;
  v_fingerprint := public.service_delivery_playbook_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.service-playbook-command.v1','activate_version',v_code,p_playbook_key,p_expected_revision
  ));
  v_snapshot := public.claim_service_delivery_playbook_operation(
    p_org_id,p_operation_id,v_actor.actor_user_id,'activate_version',v_fingerprint
  );
  if v_snapshot is not null then
    return query select * from public.service_delivery_playbook_version_result(v_snapshot,true);
    return;
  end if;
  select version.* into v_version
  from public.service_delivery_playbook_versions as version
  join public.service_delivery_playbooks as playbook
    on playbook.organization_id=version.organization_id and playbook.id=version.playbook_id
  join public.service_definitions as definition
    on definition.organization_id=playbook.organization_id
      and definition.id=playbook.service_definition_id
  where version.organization_id=p_org_id and definition.code=v_code
    and definition.status='active'
    and public.service_delivery_playbook_key(
      v_actor.actor_user_id,version.id,p_org_id)=p_playbook_key
  for update of version;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_version.revision <> p_expected_revision then
    raise exception using errcode = '40001', message = 'SERVICE_PLAYBOOK_STALE_VERSION';
  end if;
  if v_version.state <> 'draft' then
    raise exception using errcode = '55000', message = 'SERVICE_PLAYBOOK_INVALID_STATE';
  end if;
  select count(*) into v_obligation_count
  from public.service_delivery_playbook_obligation_templates
  where organization_id=p_org_id and playbook_version_id=v_version.id;
  select count(*) into v_request_count
  from public.service_delivery_playbook_request_templates
  where organization_id=p_org_id and playbook_version_id=v_version.id;
  if v_obligation_count < 1 then
    raise exception using errcode = '55000', message = 'SERVICE_PLAYBOOK_TEMPLATES_REQUIRED';
  end if;
  perform pg_catalog.set_config('atlas.service_playbook_mutation','allowed',true);
  select version.* into v_previous
  from public.service_delivery_playbook_versions as version
  where version.organization_id=p_org_id and version.playbook_id=v_version.playbook_id
    and version.state='active' for update;
  if found then
    update public.service_delivery_playbook_versions as version set
      state='retired',revision=revision+1,retired_by_membership_id=v_actor.actor_membership_id,
      retired_at=v_now,updated_at=v_now
    where version.organization_id=p_org_id and version.id=v_previous.id;
    insert into public.service_delivery_playbook_events(
      organization_id,playbook_version_id,actor_membership_id,event_type,
      previous_revision,current_revision
    ) values (
      p_org_id,v_previous.id,v_actor.actor_membership_id,'retired',
      v_previous.revision,v_previous.revision+1
    );
  end if;
  update public.service_delivery_playbook_versions as version set
    state='active',revision=revision+1,
    activated_by_membership_id=v_actor.actor_membership_id,activated_at=v_now,
    updated_at=v_now
  where version.organization_id=p_org_id and version.id=v_version.id
  returning * into v_version;
  perform pg_catalog.set_config('atlas.service_playbook_mutation','',true);
  v_snapshot := pg_catalog.jsonb_build_object(
    'service_code',v_code,'playbook_key',p_playbook_key,
    'playbook_version',v_version.version_number,'playbook_state',v_version.state,
    'playbook_revision',v_version.revision,'name',v_version.name,
    'description',v_version.description,'obligation_template_count',v_obligation_count,
    'request_template_count',v_request_count
  );
  v_snapshot := public.finish_service_delivery_playbook_operation(
    p_org_id,p_operation_id,v_actor.actor_user_id,v_actor.actor_membership_id,
    'activate_version',v_fingerprint,v_version.id,null,'activated',
    p_expected_revision,v_version.revision,v_snapshot
  );
  return query select * from public.service_delivery_playbook_version_result(v_snapshot,false);
end
$$;

create function public.get_service_delivery_playbooks(
  p_org_id uuid, p_service_code text
)
returns table(
  service_code text, playbook_key text, playbook_version integer,
  playbook_state public.service_delivery_playbook_state,
  playbook_revision bigint, name text, description text,
  obligation_templates jsonb, request_templates jsonb,
  can_replace boolean, can_activate boolean,
  created_at timestamptz, activated_at timestamptz, retired_at timestamptz
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_code text;
begin
  select * into v_actor from public.resolve_service_definition_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_code := public.canonical_service_definition_code(p_service_code);
  return query
  select v_code,
    public.service_delivery_playbook_key(v_actor.actor_user_id,version.id,p_org_id),
    version.version_number,version.state,version.revision,version.name,version.description,
    coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'family_code',template.family_code,'title',template.title,
      'instructions',template.instructions,'schedule_type',template.schedule_type,
      'first_due_offset_days',template.first_due_offset_days,
      'completion_evidence_required',template.completion_evidence_required,
      'responsible_role',template.responsible_role,'display_order',template.display_order
    ) order by template.display_order,template.family_code)
    from public.service_delivery_playbook_obligation_templates as template
    where template.organization_id=p_org_id and template.playbook_version_id=version.id),'[]'::jsonb),
    coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'family_code',template.family_code,'kind',template.kind,'title',template.title,
      'instructions',template.instructions,'channel',template.channel,
      'sensitivity',template.sensitivity,
      'first_due_offset_days',template.first_due_offset_days,
      'responsible_role',template.responsible_role,'display_order',template.display_order
    ) order by template.display_order,template.family_code)
    from public.service_delivery_playbook_request_templates as template
    where template.organization_id=p_org_id and template.playbook_version_id=version.id),'[]'::jsonb),
    version.state='draft',version.state='draft',
    version.created_at,version.activated_at,version.retired_at
  from public.service_delivery_playbook_versions as version
  join public.service_delivery_playbooks as playbook
    on playbook.organization_id=version.organization_id and playbook.id=version.playbook_id
  join public.service_definitions as definition
    on definition.organization_id=playbook.organization_id
      and definition.id=playbook.service_definition_id
  where version.organization_id=p_org_id and definition.code=v_code
  order by version.version_number desc;
end
$$;

create function public.get_service_delivery_playbook_application_options(
  p_org_id uuid, p_service_code text, p_playbook_key text, p_limit integer default 100
)
returns table(
  service_code text, playbook_version integer, playbook_revision bigint,
  eligible_clients jsonb, eligible_owners jsonb
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_code text; v_version public.service_delivery_playbook_versions;
begin
  select * into v_actor from public.resolve_client_service_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator') or p_limit not between 1 and 200 then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_code := public.canonical_service_definition_code(p_service_code);
  select version.* into v_version
  from public.service_delivery_playbook_versions as version
  join public.service_delivery_playbooks as playbook
    on playbook.organization_id=version.organization_id and playbook.id=version.playbook_id
  join public.service_definitions as definition
    on definition.organization_id=playbook.organization_id
      and definition.id=playbook.service_definition_id
  where version.organization_id=p_org_id and definition.code=v_code
    and version.state='active' and definition.status='active'
    and public.service_delivery_playbook_key(
      v_actor.actor_user_id,version.id,p_org_id)=p_playbook_key;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  return query select v_code,v_version.version_number,v_version.revision,
    coalesce((select pg_catalog.jsonb_agg(option.item order by option.client_name)
      from (select client.name as client_name,pg_catalog.jsonb_build_object(
        'client_key',public.service_delivery_playbook_client_key(
          v_actor.actor_user_id,client.id,p_org_id),'name',client.name
      ) as item from public.clients as client
      where client.organization_id=p_org_id and client.status='active'
        and not exists (select 1 from public.client_services as client_service
          join public.service_definitions as definition
            on definition.organization_id=client_service.organization_id
              and definition.id=client_service.service_definition_id
          where client_service.organization_id=p_org_id and client_service.client_id=client.id
            and definition.code=v_code and client_service.status<>'ended')
      order by pg_catalog.lower(client.name) collate "C",client.id limit p_limit) as option),'[]'::jsonb),
    coalesce((select pg_catalog.jsonb_agg(option.item order by option.display_name)
      from (select profile.display_name,pg_catalog.jsonb_build_object(
        'owner_key',public.service_delivery_playbook_owner_key(
          v_actor.actor_user_id,membership.id,p_org_id),
        'display_name',profile.display_name,'role',membership.role
      ) as item from public.organization_memberships as membership
      join public.profiles as profile on profile.id=membership.user_id and profile.status='active'
      where membership.organization_id=p_org_id and membership.status='active'
        and membership.role in ('owner','administrator')
        and nullif(pg_catalog.btrim(profile.display_name),'') is not null
      order by pg_catalog.lower(profile.display_name) collate "C",membership.id limit p_limit) as option),'[]'::jsonb);
end
$$;

create function public.service_delivery_playbook_application_result(
  p_snapshot jsonb, p_replayed boolean
)
returns table(
  service_code text, playbook_version integer, application_key text,
  client_service_status text, obligation_count integer, request_count integer,
  replayed boolean
)
language sql immutable security definer set search_path = '' as $$
  select p_snapshot->>'service_code',(p_snapshot->>'playbook_version')::integer,
    p_snapshot->>'application_key',p_snapshot->>'client_service_status',
    (p_snapshot->>'obligation_count')::integer,
    (p_snapshot->>'request_count')::integer,p_replayed
$$;

create function public.apply_service_delivery_playbook(
  p_org_id uuid, p_service_code text, p_playbook_key text,
  p_expected_revision bigint, p_client_key text, p_primary_owner_key text,
  p_first_due_on date, p_operation_id uuid
)
returns table(
  service_code text, playbook_version integer, application_key text,
  client_service_status text, obligation_count integer, request_count integer,
  replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_code text; v_version public.service_delivery_playbook_versions;
  v_client public.clients; v_owner public.organization_memberships;
  v_client_service public.client_services; v_application_id uuid := pg_catalog.gen_random_uuid();
  v_obligation record; v_request record; v_obligation_id uuid; v_request_id uuid;
  v_source_reference text; v_fingerprint text; v_snapshot jsonb;
  v_obligation_count integer := 0; v_request_count integer := 0;
  v_local_today date;
begin
  select * into v_actor from public.resolve_client_service_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator')
    or p_playbook_key is null or p_expected_revision is null
    or p_client_key is null or p_primary_owner_key is null
    or p_first_due_on is null
  then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_INVALID_INPUT';
  end if;
  v_code := public.canonical_service_definition_code(p_service_code);
  v_local_today := public.client_service_effective_date(
    p_org_id,pg_catalog.statement_timestamp()
  );
  if p_first_due_on < v_local_today or p_first_due_on > v_local_today + 3650 then
    raise exception using errcode = '22023', message = 'SERVICE_PLAYBOOK_FIRST_DUE_INVALID';
  end if;
  v_fingerprint := public.service_delivery_playbook_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.service-playbook-command.v1','apply_version',v_code,p_playbook_key,
    p_expected_revision,p_client_key,p_primary_owner_key,p_first_due_on
  ));
  v_snapshot := public.claim_service_delivery_playbook_operation(
    p_org_id,p_operation_id,v_actor.actor_user_id,'apply_version',v_fingerprint
  );
  if v_snapshot is not null then
    return query select * from public.service_delivery_playbook_application_result(v_snapshot,true);
    return;
  end if;
  select version.* into v_version
  from public.service_delivery_playbook_versions as version
  join public.service_delivery_playbooks as playbook
    on playbook.organization_id=version.organization_id and playbook.id=version.playbook_id
  join public.service_definitions as definition
    on definition.organization_id=playbook.organization_id
      and definition.id=playbook.service_definition_id
  where version.organization_id=p_org_id and definition.code=v_code
    and definition.status='active'
    and public.service_delivery_playbook_key(
      v_actor.actor_user_id,version.id,p_org_id)=p_playbook_key
  for update of version;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_version.revision <> p_expected_revision then
    raise exception using errcode = '40001', message = 'SERVICE_PLAYBOOK_STALE_VERSION';
  end if;
  if v_version.state <> 'active' then
    raise exception using errcode = '55000', message = 'SERVICE_PLAYBOOK_INVALID_STATE';
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id=p_org_id and client.status='active'
    and public.service_delivery_playbook_client_key(
      v_actor.actor_user_id,client.id,p_org_id)=p_client_key
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select membership.* into v_owner
  from public.organization_memberships as membership
  join public.profiles as profile on profile.id=membership.user_id and profile.status='active'
  where membership.organization_id=p_org_id and membership.status='active'
    and membership.role in ('owner','administrator')
    and public.service_delivery_playbook_owner_key(
      v_actor.actor_user_id,membership.id,p_org_id)=p_primary_owner_key
  for share of membership,profile;
  if not found or exists (
    select 1 from (
      select template.responsible_role from public.service_delivery_playbook_obligation_templates template
      where template.organization_id=p_org_id and template.playbook_version_id=v_version.id
      union all
      select template.responsible_role from public.service_delivery_playbook_request_templates template
      where template.organization_id=p_org_id and template.playbook_version_id=v_version.id
    ) roles where roles.responsible_role <> v_owner.role
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  perform 1 from public.create_client_service_from_catalog(
    p_org_id,public.service_delivery_playbook_child_operation_id(p_operation_id,'client_service:create'),
    v_client.id,v_code
  );
  select client_service.* into v_client_service
  from public.client_services as client_service
  join public.service_definitions as definition
    on definition.organization_id=client_service.organization_id
      and definition.id=client_service.service_definition_id
  where client_service.organization_id=p_org_id and client_service.client_id=v_client.id
    and definition.code=v_code and client_service.status<>'ended' for update of client_service;
  perform 1 from public.set_client_service_owner(
    p_org_id,v_client_service.id,
    public.service_delivery_playbook_child_operation_id(p_operation_id,'client_service:owner'),
    v_owner.id
  );
  perform 1 from public.activate_client_service(
    p_org_id,v_client_service.id,
    public.service_delivery_playbook_child_operation_id(p_operation_id,'client_service:activate')
  );
  insert into public.service_delivery_playbook_applications(
    id,organization_id,playbook_version_id,client_service_id,
    primary_owner_membership_id,first_due_on,applied_by_membership_id
  ) values (
    v_application_id,p_org_id,v_version.id,v_client_service.id,
    v_owner.id,p_first_due_on,v_actor.actor_membership_id
  );
  for v_obligation in select template.*
    from public.service_delivery_playbook_obligation_templates as template
    where template.organization_id=p_org_id and template.playbook_version_id=v_version.id
    order by template.display_order,template.family_code
  loop
    select result.service_obligation_id into v_obligation_id
    from public.create_service_obligation(
      p_org_id,
      public.service_delivery_playbook_child_operation_id(
        p_operation_id,'obligation:create:'||v_obligation.family_code
      ),
      v_client_service.id,v_obligation.family_code,v_obligation.title,
      v_obligation.instructions,v_obligation.schedule_type,
      p_first_due_on+v_obligation.first_due_offset_days
    ) as result;
    perform 1 from public.activate_service_obligation(
      p_org_id,v_obligation_id,
      public.service_delivery_playbook_child_operation_id(
        p_operation_id,'obligation:activate:'||v_obligation.family_code
      )
    );
    insert into public.service_delivery_playbook_application_obligations(
      organization_id,application_id,playbook_version_id,template_id,service_obligation_id
    ) values (p_org_id,v_application_id,v_version.id,v_obligation.id,v_obligation_id);
    v_obligation_count := v_obligation_count+1;
  end loop;
  for v_request in select template.*
    from public.service_delivery_playbook_request_templates as template
    where template.organization_id=p_org_id and template.playbook_version_id=v_version.id
    order by template.display_order,template.family_code
  loop
    v_source_reference := public.service_delivery_playbook_fingerprint(
      pg_catalog.jsonb_build_array(
        'atlas.playbook-request.v1',p_org_id,v_client_service.id,
        v_version.id,v_request.family_code
      )
    );
    perform 1 from public.create_client_request(
      p_org_id,v_client.id,v_request.kind,v_request.title,v_request.instructions,
      v_owner.id,null,v_request.channel,
      p_first_due_on+v_request.first_due_offset_days,v_request.sensitivity,
      null,'atlas.playbook',v_source_reference,
      public.service_delivery_playbook_child_operation_id(
        p_operation_id,'request:create:'||v_request.family_code
      )
    );
    select request.id into v_request_id from public.client_requests as request
    where request.organization_id=p_org_id and request.source_system='atlas.playbook'
      and request.source_reference=v_source_reference;
    insert into public.service_delivery_playbook_application_requests(
      organization_id,application_id,playbook_version_id,template_id,client_request_id
    ) values (p_org_id,v_application_id,v_version.id,v_request.id,v_request_id);
    v_request_count := v_request_count+1;
  end loop;
  -- Request creation changes the delegated scope marker; restore Service Delivery
  -- before the Playbook operation trigger records its own delegated evidence.
  select * into v_actor from public.resolve_client_service_actor_context(p_org_id);
  v_snapshot := pg_catalog.jsonb_build_object(
    'service_code',v_code,'playbook_version',v_version.version_number,
    'application_key',public.service_delivery_playbook_application_key(
      v_actor.actor_user_id,v_application_id,p_org_id
    ),'client_service_status','active','obligation_count',v_obligation_count,
    'request_count',v_request_count
  );
  v_snapshot := public.finish_service_delivery_playbook_operation(
    p_org_id,p_operation_id,v_actor.actor_user_id,v_actor.actor_membership_id,
    'apply_version',v_fingerprint,v_version.id,v_application_id,'applied',
    v_version.revision,v_version.revision,v_snapshot
  );
  return query select * from public.service_delivery_playbook_application_result(v_snapshot,false);
exception
  when unique_violation then
    if exists (select 1 from public.service_delivery_playbook_applications as application
      join public.client_services as client_service
        on client_service.organization_id=application.organization_id
          and client_service.id=application.client_service_id
      join public.service_definitions as definition
        on definition.organization_id=client_service.organization_id
          and definition.id=client_service.service_definition_id
      where application.organization_id=p_org_id and client_service.client_id=v_client.id
        and definition.code=v_code)
    then
      raise exception using errcode = '23505', message = 'SERVICE_PLAYBOOK_ALREADY_APPLIED';
    end if;
    raise;
end
$$;

alter function public.reject_service_delivery_playbook_evidence_mutation() owner to postgres;
alter function public.guard_service_delivery_playbook_identity_mutation() owner to postgres;
alter function public.guard_service_delivery_playbook_version_mutation() owner to postgres;
alter function public.guard_service_delivery_playbook_template_mutation() owner to postgres;
alter function public.canonical_service_delivery_playbook_text(text,integer,boolean) owner to postgres;
alter function public.service_delivery_playbook_fingerprint(jsonb) owner to postgres;
alter function public.service_delivery_playbook_child_operation_id(uuid,text) owner to postgres;
alter function public.service_delivery_playbook_key(uuid,uuid,uuid) owner to postgres;
alter function public.service_delivery_playbook_application_key(uuid,uuid,uuid) owner to postgres;
alter function public.service_delivery_playbook_client_key(uuid,uuid,uuid) owner to postgres;
alter function public.service_delivery_playbook_owner_key(uuid,uuid,uuid) owner to postgres;
alter function public.canonical_service_delivery_obligation_templates(jsonb) owner to postgres;
alter function public.canonical_service_delivery_request_templates(jsonb) owner to postgres;
alter function public.claim_service_delivery_playbook_operation(uuid,uuid,uuid,text,text) owner to postgres;
alter function public.finish_service_delivery_playbook_operation(
  uuid,uuid,uuid,uuid,text,text,uuid,uuid,text,bigint,bigint,jsonb
) owner to postgres;
alter function public.service_delivery_playbook_version_result(jsonb,boolean) owner to postgres;
alter function public.service_delivery_playbook_application_result(jsonb,boolean) owner to postgres;
alter function public.create_service_delivery_playbook_draft(uuid,text,uuid,text,text) owner to postgres;
alter function public.replace_service_delivery_playbook_draft(
  uuid,text,text,bigint,uuid,text,text,jsonb,jsonb
) owner to postgres;
alter function public.activate_service_delivery_playbook_version(
  uuid,text,text,bigint,uuid
) owner to postgres;
alter function public.get_service_delivery_playbooks(uuid,text) owner to postgres;
alter function public.get_service_delivery_playbook_application_options(
  uuid,text,text,integer
) owner to postgres;
alter function public.apply_service_delivery_playbook(
  uuid,text,text,bigint,text,text,date,uuid
) owner to postgres;

revoke all on function public.reject_service_delivery_playbook_evidence_mutation(),
  public.guard_service_delivery_playbook_identity_mutation(),
  public.guard_service_delivery_playbook_version_mutation(),
  public.guard_service_delivery_playbook_template_mutation(),
  public.canonical_service_delivery_playbook_text(text,integer,boolean),
  public.service_delivery_playbook_fingerprint(jsonb),
  public.service_delivery_playbook_child_operation_id(uuid,text),
  public.service_delivery_playbook_key(uuid,uuid,uuid),
  public.service_delivery_playbook_application_key(uuid,uuid,uuid),
  public.service_delivery_playbook_client_key(uuid,uuid,uuid),
  public.service_delivery_playbook_owner_key(uuid,uuid,uuid),
  public.canonical_service_delivery_obligation_templates(jsonb),
  public.canonical_service_delivery_request_templates(jsonb),
  public.claim_service_delivery_playbook_operation(uuid,uuid,uuid,text,text),
  public.finish_service_delivery_playbook_operation(
    uuid,uuid,uuid,uuid,text,text,uuid,uuid,text,bigint,bigint,jsonb
  ),
  public.service_delivery_playbook_version_result(jsonb,boolean),
  public.service_delivery_playbook_application_result(jsonb,boolean)
from public, anon, authenticated, service_role;

revoke all on function public.create_service_delivery_playbook_draft(
  uuid,text,uuid,text,text
), public.replace_service_delivery_playbook_draft(
  uuid,text,text,bigint,uuid,text,text,jsonb,jsonb
), public.activate_service_delivery_playbook_version(
  uuid,text,text,bigint,uuid
), public.get_service_delivery_playbooks(uuid,text),
  public.get_service_delivery_playbook_application_options(uuid,text,text,integer),
  public.apply_service_delivery_playbook(uuid,text,text,bigint,text,text,date,uuid)
from public, anon, service_role;

grant execute on function public.create_service_delivery_playbook_draft(
  uuid,text,uuid,text,text
), public.replace_service_delivery_playbook_draft(
  uuid,text,text,bigint,uuid,text,text,jsonb,jsonb
), public.activate_service_delivery_playbook_version(
  uuid,text,text,bigint,uuid
), public.get_service_delivery_playbooks(uuid,text),
  public.get_service_delivery_playbook_application_options(uuid,text,text,integer),
  public.apply_service_delivery_playbook(uuid,text,text,bigint,text,text,date,uuid)
to authenticated;

create trigger service_delivery_playbook_operations_capture_managed_lineage
after insert on public.service_delivery_playbook_operations
for each row execute function public.capture_managed_service_delegated_mutation();

comment on table public.service_delivery_playbook_versions is
  'Versioned constrained Service delivery configuration. Activated content is immutable; adoption is not part of V1.';
comment on function public.apply_service_delivery_playbook(
  uuid,text,text,bigint,text,text,date,uuid
) is
  'Atomically creates one Client Service, assigns and activates it, creates and activates configured obligations, and creates exact-lineage Client Requests. Tasks and adoption are absent.';

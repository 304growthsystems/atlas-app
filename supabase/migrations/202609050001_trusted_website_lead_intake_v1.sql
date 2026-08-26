-- Trusted Website Lead Intake V1. Atlas derives tenant and routing authority from
-- platform-controlled source provisioning; signed bodies cannot select either.

create table public.trusted_website_lead_sources (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  source_key text not null unique,
  organization_id uuid not null references public.organizations(id),
  client_id uuid,
  provider_organization_id uuid not null references public.organizations(id),
  managed_relationship_id uuid not null,
  routing_assignment_id uuid not null,
  external_system_reference text not null,
  external_site_reference text not null,
  external_form_reference text,
  source_label text not null,
  accepted_schema_version text not null default 'atlas.website-lead.v1',
  verification_public_key bytea not null,
  status text not null default 'active',
  replay_window_seconds integer not null default 300,
  max_body_bytes integer not null default 16384,
  follow_up_days smallint not null default 1,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint trusted_website_lead_sources_org_id_key
    unique (organization_id, id),
  constraint trusted_website_lead_sources_client_fk
    foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint trusted_website_lead_sources_assignment_fk foreign key (
    routing_assignment_id, managed_relationship_id,
    provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments(
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint trusted_website_lead_sources_key_check check (
    source_key ~ '^wli1_[0-9a-f]{64}$'
  ),
  constraint trusted_website_lead_sources_external_system_check check (
    external_system_reference = pg_catalog.btrim(
      pg_catalog.normalize(external_system_reference, 'NFKC')
    ) and pg_catalog.char_length(external_system_reference) between 1 and 120
    and external_system_reference !~ '[<>[:cntrl:]]'
  ),
  constraint trusted_website_lead_sources_external_site_check check (
    external_site_reference = pg_catalog.btrim(
      pg_catalog.normalize(external_site_reference, 'NFKC')
    ) and pg_catalog.char_length(external_site_reference) between 1 and 160
    and external_site_reference !~ '[<>[:cntrl:]]'
  ),
  constraint trusted_website_lead_sources_external_form_check check (
    external_form_reference is null or (
      external_form_reference = pg_catalog.btrim(
        pg_catalog.normalize(external_form_reference, 'NFKC')
      ) and pg_catalog.char_length(external_form_reference) between 1 and 120
      and external_form_reference !~ '[<>[:cntrl:]]'
    )
  ),
  constraint trusted_website_lead_sources_label_check check (
    source_label = pg_catalog.btrim(pg_catalog.normalize(source_label, 'NFKC'))
    and pg_catalog.char_length(source_label) between 1 and 80
    and source_label !~ '[<>[:cntrl:]]'
  ),
  constraint trusted_website_lead_sources_schema_check check (
    accepted_schema_version = 'atlas.website-lead.v1'
  ),
  constraint trusted_website_lead_sources_key_length_check check (
    pg_catalog.octet_length(verification_public_key) = 32
  ),
  constraint trusted_website_lead_sources_status_check check (
    status in ('active', 'inactive')
  ),
  constraint trusted_website_lead_sources_policy_check check (
    replay_window_seconds between 60 and 900
    and max_body_bytes between 1024 and 32768
    and follow_up_days between 0 and 30
  )
);

create table public.trusted_website_lead_intakes (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  source_id uuid not null,
  source_key_snapshot text not null,
  client_id uuid,
  provider_organization_id uuid not null,
  managed_relationship_id uuid not null,
  source_submission_id text not null,
  managed_lead_id uuid not null,
  routing_assignment_id uuid not null,
  verification_key_sha256_checksum text not null,
  request_fingerprint_sha256_checksum text not null,
  normalized_payload jsonb not null,
  source_system_snapshot text not null,
  source_site_snapshot text not null,
  source_form_snapshot text,
  occurred_at timestamptz not null,
  signed_at timestamptz not null,
  accepted_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint trusted_website_lead_intakes_org_id_key unique (organization_id, id),
  constraint trusted_website_lead_intakes_identity_key unique (
    source_id, source_submission_id
  ),
  constraint trusted_website_lead_intakes_source_fk
    foreign key (organization_id, source_id)
    references public.trusted_website_lead_sources(organization_id, id),
  constraint trusted_website_lead_intakes_client_fk
    foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint trusted_website_lead_intakes_assignment_fk foreign key (
    routing_assignment_id, managed_relationship_id,
    provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments(
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint trusted_website_lead_intakes_lead_fk
    foreign key (organization_id, managed_lead_id)
    references public.managed_leads(organization_id, id),
  constraint trusted_website_lead_intakes_submission_check check (
    source_submission_id ~ '^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$'
  ),
  constraint trusted_website_lead_intakes_source_key_check check (
    source_key_snapshot ~ '^wli1_[0-9a-f]{64}$'
  ),
  constraint trusted_website_lead_intakes_key_checksum_check check (
    verification_key_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint trusted_website_lead_intakes_request_checksum_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint trusted_website_lead_intakes_payload_check check (
    pg_catalog.jsonb_typeof(normalized_payload) = 'object'
  )
);

create table public.trusted_website_lead_intake_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  intake_id uuid not null,
  source_id uuid not null,
  managed_lead_id uuid not null,
  event_type text not null check (event_type = 'lead_created'),
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint trusted_website_lead_intake_events_intake_key unique (
    organization_id, intake_id
  ),
  constraint trusted_website_lead_intake_events_intake_fk
    foreign key (organization_id, intake_id)
    references public.trusted_website_lead_intakes(organization_id, id),
  constraint trusted_website_lead_intake_events_source_fk
    foreign key (organization_id, source_id)
    references public.trusted_website_lead_sources(organization_id, id),
  constraint trusted_website_lead_intake_events_lead_fk
    foreign key (organization_id, managed_lead_id)
    references public.managed_leads(organization_id, id)
);

create index trusted_website_lead_intakes_org_accepted_idx
  on public.trusted_website_lead_intakes(organization_id, accepted_at desc, id);

alter table public.trusted_website_lead_sources owner to postgres;
alter table public.trusted_website_lead_intakes owner to postgres;
alter table public.trusted_website_lead_intake_events owner to postgres;
alter table public.trusted_website_lead_sources enable row level security;
alter table public.trusted_website_lead_intakes enable row level security;
alter table public.trusted_website_lead_intake_events enable row level security;
revoke all on table public.trusted_website_lead_sources,
  public.trusted_website_lead_intakes,
  public.trusted_website_lead_intake_events
from public, anon, authenticated, service_role;

create function public.reject_trusted_website_lead_evidence_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  raise exception using errcode = '55000', message = 'TRUSTED_INTAKE_INVARIANT_FAILURE';
end
$$;

create trigger trusted_website_lead_intakes_reject_mutation
before update or delete on public.trusted_website_lead_intakes
for each row execute function public.reject_trusted_website_lead_evidence_mutation();
create trigger trusted_website_lead_intake_events_reject_mutation
before update or delete on public.trusted_website_lead_intake_events
for each row execute function public.reject_trusted_website_lead_evidence_mutation();

create function public.trusted_website_lead_receipt_key(
  p_source_id uuid, p_source_submission_id text
)
returns text language sql immutable security definer set search_path = '' as $$
  select 'wlr1_' || pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(pg_catalog.jsonb_build_array(
      'atlas.trusted-website-lead-receipt.v1', p_source_id::text,
      p_source_submission_id
    )::text, 'UTF8'), 'sha256'
  ), 'hex')
$$;

create function public.get_trusted_website_lead_source_verification(
  p_source_key text
)
returns table(
  accepted_schema_version text,
  verification_public_key_base64 text,
  verification_key_sha256_checksum text,
  replay_window_seconds integer,
  max_body_bytes integer
)
language sql stable security definer set search_path = '' as $$
  select source.accepted_schema_version,
    pg_catalog.encode(source.verification_public_key, 'base64'),
    pg_catalog.encode(extensions.digest(source.verification_public_key, 'sha256'), 'hex'),
    source.replay_window_seconds, source.max_body_bytes
  from public.trusted_website_lead_sources as source
  join public.organizations as organization on organization.id = source.organization_id
    and organization.status = 'active'
  where source.source_key = p_source_key and source.status = 'active'
    and p_source_key ~ '^wli1_[0-9a-f]{64}$'
$$;

create function public.ingest_trusted_website_lead(
  p_source_key text,
  p_verification_key_sha256_checksum text,
  p_schema_version text,
  p_source_submission_id text,
  p_occurred_at timestamptz,
  p_site_reference text,
  p_form_reference text,
  p_contact_name text,
  p_business_name text,
  p_contact_email text,
  p_contact_phone text,
  p_message text,
  p_primary_service_code text,
  p_additional_service_codes text[],
  p_contact_permission text,
  p_consent_reference text,
  p_source_metadata jsonb,
  p_signed_at timestamptz
)
returns table(
  lead_id uuid,
  receipt_key text,
  lead_stage public.managed_lead_stage,
  replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_source public.trusted_website_lead_sources;
  v_assignment public.managed_service_operator_assignments;
  v_existing public.trusted_website_lead_intakes;
  v_lead public.managed_leads;
  v_intake public.trusted_website_lead_intakes;
  v_submission text; v_site text; v_form text; v_contact text; v_business text;
  v_email text; v_phone text; v_message text; v_primary text; v_consent text;
  v_additional text[] := array[]::text[]; v_metadata jsonb := '{}'::jsonb;
  v_payload jsonb; v_fingerprint text; v_key_fingerprint text;
  v_expected_service_count integer; v_actual_service_count integer;
begin
  if p_source_key is null or p_source_key !~ '^wli1_[0-9a-f]{64}$'
    or p_verification_key_sha256_checksum is null
    or p_verification_key_sha256_checksum !~ '^[0-9a-f]{64}$'
    or p_occurred_at is null or p_signed_at is null
  then
    raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
  end if;

  select source.* into v_source
  from public.trusted_website_lead_sources as source
  join public.organizations as organization on organization.id = source.organization_id
    and organization.status = 'active'
  where source.source_key = p_source_key and source.status = 'active'
  for share of source, organization;
  if v_source.id is null then
    raise exception using errcode = '42501', message = 'TRUSTED_INTAKE_NOT_AUTHORIZED';
  end if;

  v_key_fingerprint := pg_catalog.encode(
    extensions.digest(v_source.verification_public_key, 'sha256'), 'hex'
  );
  if v_key_fingerprint <> p_verification_key_sha256_checksum
    or p_schema_version is distinct from v_source.accepted_schema_version
  then
    raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
  end if;

  v_submission := public.canonical_managed_lead_text(
    p_source_submission_id, 128, true
  );
  if v_submission !~ '^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$' then
    raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
  end if;
  v_site := public.canonical_managed_lead_text(p_site_reference, 160, true);
  if p_form_reference is not null then
    v_form := public.canonical_managed_lead_text(p_form_reference, 120, true);
  end if;
  if v_site <> v_source.external_site_reference
    or v_form is distinct from v_source.external_form_reference
  then
    raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
  end if;

  v_contact := public.canonical_managed_lead_text(p_contact_name, 160, true);
  if p_business_name is not null then
    v_business := public.canonical_managed_lead_text(p_business_name, 160, true);
  end if;
  v_business := coalesce(v_business, v_contact);
  if p_contact_email is not null then
    v_email := pg_catalog.lower(public.canonical_managed_lead_text(
      p_contact_email, 320, true
    ));
    if v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then
      raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
    end if;
  end if;
  if p_contact_phone is not null then
    v_phone := public.canonical_managed_lead_text(p_contact_phone, 40, true);
    if v_phone !~ '^\+?[0-9() .-]{7,40}$' then
      raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
    end if;
  end if;
  if v_email is null and v_phone is null then
    raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
  end if;
  if p_message is not null then
    v_message := public.canonical_managed_lead_text(p_message, 2000, true);
  end if;
  if p_consent_reference is not null then
    v_consent := public.canonical_managed_lead_text(p_consent_reference, 160, true);
  end if;
  if p_contact_permission is null
    or p_contact_permission not in ('email', 'phone', 'email_and_phone')
    or (p_contact_permission in ('email', 'email_and_phone') and v_email is null)
    or (p_contact_permission in ('phone', 'email_and_phone') and v_phone is null)
  then
    raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
  end if;

  if p_primary_service_code is not null then
    v_primary := pg_catalog.lower(public.canonical_managed_lead_text(
      p_primary_service_code, 64, true
    ));
    if v_primary !~ '^[a-z][a-z0-9_]{0,63}$' then
      raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
    end if;
  end if;
  if p_additional_service_codes is not null then
    if pg_catalog.cardinality(p_additional_service_codes) > 5
      or pg_catalog.array_position(p_additional_service_codes, null) is not null
    then
      raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
    end if;
    select coalesce(pg_catalog.array_agg(code order by code), array[]::text[])
    into v_additional
    from (
      select distinct pg_catalog.lower(public.canonical_managed_lead_text(
        requested.code, 64, true
      )) as code
      from pg_catalog.unnest(p_additional_service_codes) as requested(code)
    ) as canonical;
    if pg_catalog.cardinality(v_additional) <> pg_catalog.cardinality(p_additional_service_codes)
      or pg_catalog.array_position(v_additional, v_primary) is not null
      or exists(select 1 from pg_catalog.unnest(v_additional) code where code !~ '^[a-z][a-z0-9_]{0,63}$')
    then
      raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
    end if;
  end if;

  if p_source_metadata is not null then
    if pg_catalog.jsonb_typeof(p_source_metadata) <> 'object'
      or (select pg_catalog.count(*) from pg_catalog.jsonb_each(p_source_metadata)) > 8
      or exists(
        select 1 from pg_catalog.jsonb_each(p_source_metadata) as item
        where pg_catalog.jsonb_typeof(item.value) <> 'string'
          or item.key !~ '^[a-z][a-z0-9_]{0,31}$'
          or pg_catalog.char_length(item.value #>> '{}') > 160
      )
    then
      raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
    end if;
    select coalesce(pg_catalog.jsonb_object_agg(
      item.key,
      public.canonical_managed_lead_text(item.value #>> '{}', 160, true)
      order by item.key
    ), '{}'::jsonb) into v_metadata
    from pg_catalog.jsonb_each(p_source_metadata) as item;
  end if;

  if p_signed_at < pg_catalog.transaction_timestamp()
      - pg_catalog.make_interval(secs => v_source.replay_window_seconds)
    or p_signed_at > pg_catalog.transaction_timestamp() + interval '60 seconds'
    or p_occurred_at < pg_catalog.transaction_timestamp() - interval '90 days'
    or p_occurred_at > pg_catalog.transaction_timestamp() + interval '5 minutes'
  then
    raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
  end if;

  if v_source.client_id is not null and not exists(
    select 1 from public.clients as client
    where client.organization_id = v_source.organization_id
      and client.id = v_source.client_id and client.status = 'active'
  ) then
    raise exception using errcode = '55000', message = 'TRUSTED_INTAKE_CONFIGURATION_UNAVAILABLE';
  end if;

  select assignment.* into v_assignment
  from public.managed_service_operator_assignments as assignment
  join public.managed_service_relationships as relationship
    on relationship.id = assignment.relationship_id
    and relationship.provider_organization_id = assignment.provider_organization_id
    and relationship.client_organization_id = assignment.client_organization_id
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
  join public.profiles as profile on profile.id = assignment.operator_user_id
    and profile.status = 'active'
  where assignment.id = v_source.routing_assignment_id
    and assignment.relationship_id = v_source.managed_relationship_id
    and assignment.provider_organization_id = v_source.provider_organization_id
    and assignment.client_organization_id = v_source.organization_id
    and assignment.status = 'active' and 'sales' = any(assignment.scopes)
    and assignment.scopes <@ relationship.scopes
    and assignment.effective_role in ('administrator', 'sales_manager', 'salesperson')
    and public.managed_service_role_permitted(
      provider_membership.role, assignment.effective_role
    )
  for share of assignment, relationship, provider_membership, execution_membership, profile;
  if v_assignment.id is null then
    raise exception using errcode = '55000', message = 'TRUSTED_INTAKE_CONFIGURATION_UNAVAILABLE';
  end if;

  v_expected_service_count := pg_catalog.cardinality(v_additional)
    + case when v_primary is null then 0 else 1 end;
  if v_expected_service_count > 0 then
    select pg_catalog.count(*)::integer into v_actual_service_count
    from public.service_definitions as definition
    where definition.organization_id = v_source.organization_id
      and definition.status = 'active'
      and definition.code = any(v_additional || coalesce(array[v_primary], array[]::text[]));
    if v_actual_service_count <> v_expected_service_count then
      raise exception using errcode = '22023', message = 'TRUSTED_INTAKE_INVALID_INPUT';
    end if;
  end if;

  v_payload := pg_catalog.jsonb_build_object(
    'schema_version', p_schema_version,
    'source_submission_id', v_submission,
    'occurred_at', p_occurred_at,
    'site_reference', v_site,
    'form_reference', v_form,
    'contact_name', v_contact,
    'business_name', v_business,
    'email', v_email,
    'phone', v_phone,
    'message', v_message,
    'primary_service_code', v_primary,
    'additional_service_codes', v_additional,
    'contact_permission', p_contact_permission,
    'consent_reference', v_consent,
    'source_metadata', v_metadata
  );
  v_fingerprint := public.managed_lead_command_fingerprint(
    pg_catalog.jsonb_build_array('atlas.trusted-website-lead-intake.v1', v_payload)
  );

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    v_source.id::text || ':' || v_submission, 0
  ));
  select intake.* into v_existing
  from public.trusted_website_lead_intakes as intake
  where intake.source_id = v_source.id
    and intake.source_submission_id = v_submission;
  if found then
    if v_existing.request_fingerprint_sha256_checksum <> v_fingerprint then
      raise exception using errcode = '23505', message = 'TRUSTED_INTAKE_OPERATION_CONFLICT';
    end if;
    select lead.* into v_lead from public.managed_leads as lead
    where lead.organization_id = v_existing.organization_id
      and lead.id = v_existing.managed_lead_id;
    if v_lead.id is null then
      raise exception using errcode = '55000', message = 'TRUSTED_INTAKE_INVARIANT_FAILURE';
    end if;
    return query select v_lead.id,
      public.trusted_website_lead_receipt_key(v_source.id, v_submission),
      v_lead.stage, true;
    return;
  end if;

  insert into public.managed_leads(
    organization_id, provider_organization_id, managed_relationship_id,
    created_by_assignment_id, assigned_assignment_id, business_name,
    contact_name, contact_email, contact_phone, source_label, context_note,
    next_follow_up_on
  ) values (
    v_source.organization_id, v_source.provider_organization_id,
    v_source.managed_relationship_id, v_assignment.id, v_assignment.id,
    v_business, v_contact, v_email, v_phone, v_source.source_label, v_message,
    pg_catalog.timezone((select organization.timezone from public.organizations organization
      where organization.id = v_source.organization_id), pg_catalog.transaction_timestamp())::date
      + v_source.follow_up_days
  ) returning * into v_lead;

  insert into public.trusted_website_lead_intakes(
    organization_id, source_id, source_key_snapshot, client_id,
    provider_organization_id, managed_relationship_id,
    source_submission_id, managed_lead_id, routing_assignment_id,
    verification_key_sha256_checksum,
    request_fingerprint_sha256_checksum, normalized_payload,
    source_system_snapshot, source_site_snapshot, source_form_snapshot,
    occurred_at, signed_at
  ) values (
    v_source.organization_id, v_source.id, v_source.source_key, v_source.client_id,
    v_source.provider_organization_id, v_source.managed_relationship_id,
    v_submission, v_lead.id, v_assignment.id, v_key_fingerprint, v_fingerprint, v_payload,
    v_source.external_system_reference, v_source.external_site_reference,
    v_source.external_form_reference, p_occurred_at, p_signed_at
  ) returning * into v_intake;

  insert into public.trusted_website_lead_intake_events(
    organization_id, intake_id, source_id, managed_lead_id, event_type
  ) values (
    v_source.organization_id, v_intake.id, v_source.id, v_lead.id, 'lead_created'
  );

  return query select v_lead.id,
    public.trusted_website_lead_receipt_key(v_source.id, v_submission),
    v_lead.stage, false;
end
$$;

alter function public.reject_trusted_website_lead_evidence_mutation() owner to postgres;
alter function public.trusted_website_lead_receipt_key(uuid, text) owner to postgres;
alter function public.get_trusted_website_lead_source_verification(text) owner to postgres;
alter function public.ingest_trusted_website_lead(
  text, text, text, text, timestamptz, text, text, text, text, text, text,
  text, text, text[], text, text, jsonb, timestamptz
) owner to postgres;

revoke all on function public.reject_trusted_website_lead_evidence_mutation(),
  public.trusted_website_lead_receipt_key(uuid, text)
from public, anon, authenticated, service_role;
revoke all on function public.get_trusted_website_lead_source_verification(text),
  public.ingest_trusted_website_lead(
    text, text, text, text, timestamptz, text, text, text, text, text, text,
    text, text, text[], text, text, jsonb, timestamptz
  )
from public, anon, authenticated;
grant execute on function public.get_trusted_website_lead_source_verification(text),
  public.ingest_trusted_website_lead(
    text, text, text, text, timestamptz, text, text, text, text, text, text,
    text, text, text[], text, text, jsonb, timestamptz
  )
to service_role;

comment on table public.trusted_website_lead_sources is
  'Platform-controlled Ed25519 source registry; ordinary users cannot provision or mutate sources.';
comment on table public.trusted_website_lead_intakes is
  'Private immutable normalized website submission and exact-replay evidence.';
comment on table public.trusted_website_lead_intake_events is
  'Private immutable evidence linking one accepted website intake to one Managed Lead.';
comment on function public.ingest_trusted_website_lead(
  text, text, text, text, timestamptz, text, text, text, text, text, text,
  text, text, text[], text, text, jsonb, timestamptz
) is 'Service-role-only transactional website intake with source-derived tenant and routing authority.';

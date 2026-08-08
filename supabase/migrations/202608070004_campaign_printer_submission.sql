-- Phase E4 records one immutable, replay-safe manual printer handoff for the
-- exact immutable production package belonging to a Campaign release.

create table public.campaign_printer_submissions (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  campaign_production_release_id uuid not null,
  campaign_production_package_id uuid not null,
  operation_id uuid not null,
  source_status public.campaign_status not null,
  target_status public.campaign_status not null,
  submitted_at timestamptz not null
    default pg_catalog.transaction_timestamp(),
  submitting_membership_id uuid not null,
  submission_method text not null,
  printer_name text not null,
  external_reference text,
  request_fingerprint_sha256_checksum text not null,
  constraint campaign_printer_submissions_organization_fk
    foreign key (organization_id)
    references public.organizations(id),
  constraint campaign_printer_submissions_campaign_fk
    foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id),
  constraint campaign_printer_submissions_release_campaign_fk
    foreign key (organization_id, campaign_id)
    references public.campaign_production_releases(
      organization_id,
      campaign_id
    ),
  constraint campaign_printer_submissions_release_id_fk
    foreign key (campaign_production_release_id)
    references public.campaign_production_releases(id),
  constraint campaign_printer_submissions_package_fk
    foreign key (organization_id, campaign_production_package_id)
    references public.campaign_production_packages(organization_id, id),
  constraint campaign_printer_submissions_package_release_fk
    foreign key (organization_id, campaign_production_release_id)
    references public.campaign_production_packages(
      organization_id,
      campaign_production_release_id
    ),
  constraint campaign_printer_submissions_membership_fk
    foreign key (organization_id, submitting_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint campaign_printer_submissions_package_key
    unique (organization_id, campaign_production_package_id),
  constraint campaign_printer_submissions_release_key
    unique (organization_id, campaign_production_release_id),
  constraint campaign_printer_submissions_operation_key
    unique (organization_id, operation_id),
  constraint campaign_printer_submissions_organization_id_key
    unique (organization_id, id),
  constraint campaign_printer_submissions_source_status_check
    check (source_status = 'ready_for_print'),
  constraint campaign_printer_submissions_target_status_check
    check (target_status = 'sent_to_printer'),
  constraint campaign_printer_submissions_method_check
    check (
      submission_method in (
        'email',
        'printer_portal',
        'secure_file_transfer',
        'other'
      )
    ),
  constraint campaign_printer_submissions_printer_name_check
    check (
      printer_name = pg_catalog.btrim(
        pg_catalog.normalize(printer_name, 'NFKC')
      )
      and pg_catalog.char_length(printer_name) between 1 and 160
      and printer_name !~ '[<>[:cntrl:]]'
    ),
  constraint campaign_printer_submissions_external_reference_check
    check (
      external_reference is null
      or (
        external_reference = pg_catalog.btrim(
          pg_catalog.normalize(external_reference, 'NFKC')
        )
        and pg_catalog.char_length(external_reference) between 1 and 200
        and external_reference !~ '[<>[:cntrl:]]'
        and external_reference !~* '(^|[[:space:]])[a-z][a-z0-9+.-]*://'
        and external_reference !~* '(^|[[:space:]])www\.'
      )
    ),
  constraint campaign_printer_submissions_request_fingerprint_check
    check (request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$')
);

create index campaign_printer_submissions_membership_idx
  on public.campaign_printer_submissions(
    organization_id,
    submitting_membership_id
  );

create index campaign_printer_submissions_release_id_idx
  on public.campaign_printer_submissions(campaign_production_release_id);

comment on table public.campaign_printer_submissions is
  'Internal immutable evidence for one exact production-package handoff to one named printer.';
comment on column public.campaign_printer_submissions.external_reference is
  'Optional normalized non-sensitive printer job or confirmation reference; URLs and secrets are outside this field contract.';
comment on column public.campaign_printer_submissions.request_fingerprint_sha256_checksum is
  'Lowercase SHA-256 of UTF-8 canonical JSON with C-sorted keys external_reference, printer_name, and submission_method after database NFKC/trim/null normalization.';

-- Phase D and E1 have frozen exact unique-index inventories. Their accepted
-- schemas expose tenant-safe campaign and package identities separately from
-- UUID release identity. This insert guard binds all of those FK-backed
-- identities to the same immutable release/package row without adding a new
-- key to either accepted catalog.
create function public.require_campaign_printer_submission_lineage()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from public.campaign_production_releases as release
    join public.campaign_production_packages as package
      on package.organization_id = release.organization_id
      and package.campaign_id = release.campaign_id
      and package.campaign_production_release_id = release.id
    where release.organization_id = new.organization_id
      and release.campaign_id = new.campaign_id
      and release.id = new.campaign_production_release_id
      and release.source_status = 'proofing'
      and release.target_status = 'ready_for_print'
      and package.id = new.campaign_production_package_id
  ) then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_INVARIANT_FAILURE';
  end if;

  return new;
end
$$;

alter function public.require_campaign_printer_submission_lineage()
  owner to postgres;
revoke all on function public.require_campaign_printer_submission_lineage()
  from public, anon, authenticated, service_role;

create trigger campaign_printer_submissions_require_lineage
before insert on public.campaign_printer_submissions
for each row
execute function public.require_campaign_printer_submission_lineage();

create function public.reject_campaign_printer_submission_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000',
    message = 'CAMPAIGN_PRINTER_SUBMISSION_IMMUTABLE';
end
$$;

alter function public.reject_campaign_printer_submission_mutation()
  owner to postgres;
revoke all on function public.reject_campaign_printer_submission_mutation()
  from public, anon, authenticated, service_role;

create trigger campaign_printer_submissions_reject_mutation
before update or delete on public.campaign_printer_submissions
for each row
execute function public.reject_campaign_printer_submission_mutation();

alter table public.campaign_printer_submissions owner to postgres;
alter table public.campaign_printer_submissions enable row level security;
revoke all on public.campaign_printer_submissions
  from public, anon, authenticated, service_role;

-- This canonical representation is the E4 authority for future cross-language
-- fingerprint implementations. Inputs are already normalized by the RPC.
create function public.canonicalize_campaign_printer_submission_request(
  p_submission_method text,
  p_printer_name text,
  p_external_reference text
)
returns text
language sql
immutable
security invoker
set search_path = ''
as $$
  select public.canonicalize_campaign_production_json(
    pg_catalog.jsonb_build_object(
      'external_reference', p_external_reference,
      'printer_name', p_printer_name,
      'submission_method', p_submission_method
    )
  )
$$;

alter function public.canonicalize_campaign_printer_submission_request(
  text,
  text,
  text
) owner to postgres;
revoke all on function public.canonicalize_campaign_printer_submission_request(
  text,
  text,
  text
) from public, anon, authenticated, service_role;

-- The existing Phase D proofing -> ready_for_print guard remains independent.
-- Trigger names order alphabetically, but the guards protect disjoint edges so
-- neither execution order nor unrelated Campaign updates weaken either proof.
create function public.require_campaign_printer_submission_evidence()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'ready_for_print'
    and new.status = 'sent_to_printer'
    and not exists (
      select 1
      from public.campaign_printer_submissions as submission
      join public.campaign_production_releases as release
        on release.organization_id = submission.organization_id
        and release.campaign_id = submission.campaign_id
        and release.id = submission.campaign_production_release_id
      join public.campaign_production_packages as package
        on package.organization_id = submission.organization_id
        and package.campaign_id = submission.campaign_id
        and package.campaign_production_release_id = release.id
        and package.id = submission.campaign_production_package_id
      where submission.organization_id = new.organization_id
        and submission.campaign_id = new.id
        and submission.source_status = old.status
        and submission.target_status = new.status
    )
  then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_REQUIRED';
  end if;

  return new;
end
$$;

alter function public.require_campaign_printer_submission_evidence()
  owner to postgres;
revoke all on function public.require_campaign_printer_submission_evidence()
  from public, anon, authenticated, service_role;

create trigger campaigns_require_printer_submission
before update on public.campaigns
for each row
execute function public.require_campaign_printer_submission_evidence();

create function public.submit_campaign_to_printer(
  p_org_id uuid,
  p_campaign_id uuid,
  p_operation_id uuid,
  p_submission_method text,
  p_printer_name text,
  p_external_reference text default null
)
returns table(
  campaign_id uuid,
  previous_status public.campaign_status,
  current_status public.campaign_status,
  submitted_at timestamptz,
  submission_method text,
  printer_name text,
  external_reference text,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_membership_id uuid;
  v_actor_role public.organization_role;
  v_actor_membership_count integer;
  v_campaign public.campaigns;
  v_release public.campaign_production_releases;
  v_package public.campaign_production_packages;
  v_existing_operation public.campaign_printer_submissions;
  v_existing_submission public.campaign_printer_submissions;
  v_normalized_printer_name text;
  v_normalized_external_reference text;
  v_request_fingerprint text;
  v_submitted_at timestamptz := pg_catalog.transaction_timestamp();
  v_changed_count integer;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null
    or p_campaign_id is null
    or p_operation_id is null
  then
    raise exception using
      errcode = '22023',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID';
  end if;

  select pg_catalog.count(*)
  into v_actor_membership_count
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id
    and membership.user_id = v_actor_user_id
    and membership.status = 'active';

  if v_actor_membership_count <> 1 then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID';
  end if;

  select membership.id, membership.role
  into v_actor_membership_id, v_actor_role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
  join public.profiles as profile
    on profile.id = membership.user_id
  where membership.organization_id = p_org_id
    and membership.user_id = v_actor_user_id
    and membership.status = 'active'
    and organization.status = 'active'
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  for share of membership, organization, profile;

  if not found then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID';
  end if;

  if v_actor_role not in ('owner', 'administrator', 'designer') then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED';
  end if;

  if p_submission_method is null
    or p_submission_method not in (
      'email',
      'printer_portal',
      'secure_file_transfer',
      'other'
    )
  then
    raise exception using
      errcode = '22023',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_INVALID';
  end if;

  if p_printer_name is null then
    raise exception using
      errcode = '22023',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_INVALID';
  end if;

  v_normalized_printer_name := pg_catalog.btrim(
    pg_catalog.normalize(p_printer_name, 'NFKC')
  );

  if pg_catalog.char_length(v_normalized_printer_name) not between 1 and 160
    or v_normalized_printer_name ~ '[<>[:cntrl:]]'
  then
    raise exception using
      errcode = '22023',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_INVALID';
  end if;

  if p_external_reference is null then
    v_normalized_external_reference := null;
  else
    v_normalized_external_reference := pg_catalog.btrim(
      pg_catalog.normalize(p_external_reference, 'NFKC')
    );
    if v_normalized_external_reference = '' then
      v_normalized_external_reference := null;
    end if;
  end if;

  if v_normalized_external_reference is not null
    and (
      pg_catalog.char_length(v_normalized_external_reference) > 200
      or v_normalized_external_reference ~ '[<>[:cntrl:]]'
      or v_normalized_external_reference
        ~* '(^|[[:space:]])[a-z][a-z0-9+.-]*://'
      or v_normalized_external_reference ~* '(^|[[:space:]])www\.'
    )
  then
    raise exception using
      errcode = '22023',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_INVALID';
  end if;

  v_request_fingerprint := pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        public.canonicalize_campaign_printer_submission_request(
          p_submission_method,
          v_normalized_printer_name,
          v_normalized_external_reference
        ),
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  );

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'campaign_printer_submission_operation:'
        || p_org_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select campaign.*
  into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'CAMPAIGN_NOT_FOUND';
  end if;

  select submission.*
  into v_existing_operation
  from public.campaign_printer_submissions as submission
  where submission.organization_id = p_org_id
    and submission.operation_id = p_operation_id
  for update;

  if found then
    if v_existing_operation.campaign_id is distinct from p_campaign_id
      or v_existing_operation.request_fingerprint_sha256_checksum
        is distinct from v_request_fingerprint
      or v_existing_operation.submission_method
        is distinct from p_submission_method
      or v_existing_operation.printer_name
        is distinct from v_normalized_printer_name
      or v_existing_operation.external_reference
        is distinct from v_normalized_external_reference
    then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT';
    end if;

    return query
    select
      v_existing_operation.campaign_id,
      v_existing_operation.source_status,
      v_existing_operation.target_status,
      v_existing_operation.submitted_at,
      v_existing_operation.submission_method,
      v_existing_operation.printer_name,
      v_existing_operation.external_reference,
      true;
    return;
  end if;

  select release.*
  into v_release
  from public.campaign_production_releases as release
  where release.organization_id = p_org_id
    and release.campaign_id = p_campaign_id;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED';
  end if;

  select package.*
  into v_package
  from public.campaign_production_packages as package
  where package.organization_id = p_org_id
    and package.campaign_production_release_id = v_release.id;

  if not found then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED';
  end if;

  select submission.*
  into v_existing_submission
  from public.campaign_printer_submissions as submission
  where submission.organization_id = p_org_id
    and (
      submission.campaign_production_release_id = v_release.id
      or submission.campaign_production_package_id = v_package.id
    )
  for update;

  if found then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_ALREADY_SUBMITTED_TO_PRINTER';
  end if;

  if v_release.campaign_id is distinct from p_campaign_id
    or v_release.source_status <> 'proofing'
    or v_release.target_status <> 'ready_for_print'
    or v_package.campaign_id is distinct from p_campaign_id
    or v_package.campaign_production_release_id is distinct from v_release.id
  then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE';
  end if;

  if v_campaign.status <> 'ready_for_print' then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_SOURCE_STATUS_INVALID';
  end if;

  insert into public.campaign_printer_submissions(
    organization_id,
    campaign_id,
    campaign_production_release_id,
    campaign_production_package_id,
    operation_id,
    source_status,
    target_status,
    submitted_at,
    submitting_membership_id,
    submission_method,
    printer_name,
    external_reference,
    request_fingerprint_sha256_checksum
  ) values (
    p_org_id,
    p_campaign_id,
    v_release.id,
    v_package.id,
    p_operation_id,
    'ready_for_print',
    'sent_to_printer',
    v_submitted_at,
    v_actor_membership_id,
    p_submission_method,
    v_normalized_printer_name,
    v_normalized_external_reference,
    v_request_fingerprint
  );

  update public.campaigns as campaign
  set status = 'sent_to_printer'
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id
    and campaign.status = 'ready_for_print';
  get diagnostics v_changed_count = row_count;

  if v_changed_count <> 1 then
    raise exception using
      errcode = '40001',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_CONCURRENT_STATE_CHANGE';
  end if;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  ) values (
    p_org_id,
    v_actor_user_id,
    'campaign.printer_submitted',
    'campaign',
    p_campaign_id,
    pg_catalog.jsonb_build_object(
      'previous_status', 'ready_for_print',
      'current_status', 'sent_to_printer',
      'submission_method', p_submission_method,
      'printer_name', v_normalized_printer_name,
      'external_reference', v_normalized_external_reference
    )
  );

  return query
  select
    p_campaign_id,
    'ready_for_print'::public.campaign_status,
    'sent_to_printer'::public.campaign_status,
    v_submitted_at,
    p_submission_method,
    v_normalized_printer_name,
    v_normalized_external_reference,
    false;
exception
  when unique_violation then
    select submission.*
    into v_existing_operation
    from public.campaign_printer_submissions as submission
    where submission.organization_id = p_org_id
      and submission.operation_id = p_operation_id;

    if found then
      if v_existing_operation.campaign_id is distinct from p_campaign_id
        or v_existing_operation.request_fingerprint_sha256_checksum
          is distinct from v_request_fingerprint
        or v_existing_operation.submission_method
          is distinct from p_submission_method
        or v_existing_operation.printer_name
          is distinct from v_normalized_printer_name
        or v_existing_operation.external_reference
          is distinct from v_normalized_external_reference
      then
        raise exception using
          errcode = '55000',
          message = 'CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT';
      end if;

      return query
      select
        v_existing_operation.campaign_id,
        v_existing_operation.source_status,
        v_existing_operation.target_status,
        v_existing_operation.submitted_at,
        v_existing_operation.submission_method,
        v_existing_operation.printer_name,
        v_existing_operation.external_reference,
        true;
      return;
    end if;

    if exists (
      select 1
      from public.campaign_printer_submissions as submission
      where submission.organization_id = p_org_id
        and submission.campaign_id = p_campaign_id
    ) then
      raise exception using
        errcode = '55000',
        message = 'CAMPAIGN_ALREADY_SUBMITTED_TO_PRINTER';
    end if;

    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_INVARIANT_FAILURE';
  when serialization_failure or deadlock_detected then
    raise exception using
      errcode = '40001',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_CONCURRENT_STATE_CHANGE';
  when others then
    if sqlerrm in (
      'AUTH_REQUIRED',
      'CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID',
      'CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED',
      'CAMPAIGN_PRINTER_SUBMISSION_INVALID',
      'CAMPAIGN_NOT_FOUND',
      'CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED',
      'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE',
      'CAMPAIGN_PRINTER_SUBMISSION_SOURCE_STATUS_INVALID',
      'CAMPAIGN_ALREADY_SUBMITTED_TO_PRINTER',
      'CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT',
      'CAMPAIGN_PRINTER_SUBMISSION_CONCURRENT_STATE_CHANGE',
      'CAMPAIGN_PRINTER_SUBMISSION_INVARIANT_FAILURE',
      'CAMPAIGN_PRINTER_SUBMISSION_REQUIRED'
    ) then
      raise;
    end if;

    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_INVARIANT_FAILURE';
end
$$;

alter function public.submit_campaign_to_printer(
  uuid,
  uuid,
  uuid,
  text,
  text,
  text
) owner to postgres;

comment on function public.submit_campaign_to_printer(
  uuid,
  uuid,
  uuid,
  text,
  text,
  text
) is
  'Atomically records one normalized manual printer handoff, advances ready_for_print to sent_to_printer, and exactly replays the immutable historical result.';

revoke all on function public.submit_campaign_to_printer(
  uuid,
  uuid,
  uuid,
  text,
  text,
  text
) from public, anon, authenticated, service_role;
grant execute on function public.submit_campaign_to_printer(
  uuid,
  uuid,
  uuid,
  text,
  text,
  text
) to authenticated;

-- Reserve both evidence-protected Campaign edges for their dedicated atomic
-- RPCs while preserving every remaining established transition and role rule.
create or replace function public.transition_campaign_status(
  org_id uuid,
  campaign_id uuid,
  new_status public.campaign_status
)
returns table(
  authoritative_campaign_id uuid,
  status public.campaign_status
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  old_status public.campaign_status;
  actor_role public.organization_role;
begin
  if uid is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.role
  into actor_role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = org_id
    and membership.user_id = uid
    and membership.status = 'active';

  if actor_role is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select campaign.status
  into old_status
  from public.campaigns as campaign
  where campaign.id = transition_campaign_status.campaign_id
    and campaign.organization_id = transition_campaign_status.org_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_CAMPAIGN';
  end if;

  if old_status in ('completed', 'canceled') then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_ALREADY_TERMINAL';
  end if;

  if new_status = 'canceled' then
    raise exception using
      errcode = '22023',
      message = 'INVALID_CAMPAIGN_TRANSITION';
  end if;

  if not (
    (old_status = 'draft' and new_status = 'selling')
    or (old_status = 'selling' and new_status = 'artwork_collection')
    or (old_status = 'artwork_collection' and new_status = 'proofing')
    or (old_status = 'proofing' and new_status = 'ready_for_print')
    or (old_status = 'ready_for_print' and new_status = 'sent_to_printer')
    or (
      old_status = 'sent_to_printer'
      and new_status = 'mailed_or_published'
    )
    or (
      old_status = 'mailed_or_published'
      and new_status = 'completed'
    )
  ) then
    raise exception using
      errcode = '55000',
      message = 'INVALID_CAMPAIGN_TRANSITION';
  end if;

  if not (
    actor_role in ('owner', 'administrator')
    or (
      actor_role = 'sales_manager'
      and old_status in ('draft', 'selling', 'artwork_collection')
    )
    or (
      actor_role = 'designer'
      and old_status in ('proofing', 'ready_for_print')
    )
  ) then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED';
  end if;

  if old_status = 'proofing' and new_status = 'ready_for_print' then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED';
  end if;

  if old_status = 'ready_for_print' and new_status = 'sent_to_printer' then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED';
  end if;

  update public.campaigns as campaign
  set status = new_status
  where campaign.id = transition_campaign_status.campaign_id;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  ) values (
    org_id,
    uid,
    'campaign.status_changed',
    'campaign',
    campaign_id,
    pg_catalog.jsonb_build_object(
      'old_status', old_status,
      'new_status', new_status
    )
  );

  return query
  select transition_campaign_status.campaign_id, new_status;
end
$$;

alter function public.transition_campaign_status(
  uuid,
  uuid,
  public.campaign_status
) owner to postgres;

revoke all on function public.transition_campaign_status(
  uuid,
  uuid,
  public.campaign_status
) from public, anon, authenticated, service_role;
grant execute on function public.transition_campaign_status(
  uuid,
  uuid,
  public.campaign_status
) to authenticated;

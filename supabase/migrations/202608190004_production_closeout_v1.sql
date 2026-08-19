-- Production Closeout V1 extends the accepted release/package/submission
-- evidence chain without adding another Campaign lifecycle.

create table public.campaign_fulfillment_evidence (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  campaign_printer_submission_id uuid not null,
  campaign_production_release_id uuid not null,
  campaign_production_package_id uuid not null,
  operation_id uuid not null,
  source_status public.campaign_status not null,
  target_status public.campaign_status not null,
  fulfillment_kind text not null,
  occurred_at timestamptz not null,
  actual_quantity integer,
  confirmation_source text not null,
  evidence_reference text not null,
  discrepancy_note text,
  recorded_at timestamptz not null default pg_catalog.transaction_timestamp(),
  recording_membership_id uuid not null,
  request_fingerprint_sha256_checksum text not null,
  constraint campaign_fulfillment_evidence_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint campaign_fulfillment_evidence_campaign_fk
    foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id),
  constraint campaign_fulfillment_evidence_submission_fk
    foreign key (organization_id, campaign_printer_submission_id)
    references public.campaign_printer_submissions(organization_id, id),
  constraint campaign_fulfillment_evidence_release_fk
    foreign key (campaign_production_release_id)
    references public.campaign_production_releases(id),
  constraint campaign_fulfillment_evidence_package_fk
    foreign key (organization_id, campaign_production_package_id)
    references public.campaign_production_packages(organization_id, id),
  constraint campaign_fulfillment_evidence_membership_fk
    foreign key (organization_id, recording_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint campaign_fulfillment_evidence_campaign_key
    unique (organization_id, campaign_id),
  constraint campaign_fulfillment_evidence_submission_key
    unique (organization_id, campaign_printer_submission_id),
  constraint campaign_fulfillment_evidence_operation_key
    unique (organization_id, operation_id),
  constraint campaign_fulfillment_evidence_organization_id_key
    unique (organization_id, id),
  constraint campaign_fulfillment_evidence_source_status_check
    check (source_status = 'sent_to_printer'),
  constraint campaign_fulfillment_evidence_target_status_check
    check (target_status = 'mailed_or_published'),
  constraint campaign_fulfillment_evidence_kind_check
    check (fulfillment_kind in ('mailed', 'published')),
  constraint campaign_fulfillment_evidence_quantity_check
    check (actual_quantity is null or actual_quantity between 1 and 10000000),
  constraint campaign_fulfillment_evidence_confirmation_source_check
    check (
      confirmation_source = pg_catalog.btrim(
        pg_catalog.normalize(confirmation_source, 'NFKC')
      )
      and pg_catalog.char_length(confirmation_source) between 1 and 160
      and confirmation_source !~ '[<>[:cntrl:]]'
    ),
  constraint campaign_fulfillment_evidence_reference_check
    check (
      evidence_reference = pg_catalog.btrim(
        pg_catalog.normalize(evidence_reference, 'NFKC')
      )
      and pg_catalog.char_length(evidence_reference) between 1 and 500
      and evidence_reference !~ '[<>[:cntrl:]]'
      and evidence_reference !~* '(^|[[:space:]])[a-z][a-z0-9+.-]*://'
      and evidence_reference !~* '(^|[[:space:]])www\.'
    ),
  constraint campaign_fulfillment_evidence_discrepancy_note_check
    check (
      discrepancy_note is null
      or (
        discrepancy_note = pg_catalog.btrim(
          pg_catalog.normalize(discrepancy_note, 'NFKC')
        )
        and pg_catalog.char_length(discrepancy_note) between 1 and 2000
        and discrepancy_note !~ '[<>[:cntrl:]]'
      )
    ),
  constraint campaign_fulfillment_evidence_fingerprint_check
    check (request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'),
  constraint campaign_fulfillment_evidence_time_check
    check (occurred_at <= recorded_at)
);

create index campaign_fulfillment_evidence_membership_idx
  on public.campaign_fulfillment_evidence(
    organization_id, recording_membership_id
  );

create table public.campaign_closeout_completions (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  campaign_fulfillment_evidence_id uuid not null,
  campaign_printer_submission_id uuid not null,
  campaign_production_release_id uuid not null,
  campaign_production_package_id uuid not null,
  operation_id uuid not null,
  source_status public.campaign_status not null,
  target_status public.campaign_status not null,
  completed_at timestamptz not null default pg_catalog.transaction_timestamp(),
  completing_membership_id uuid not null,
  completed_placement_count integer not null,
  request_fingerprint_sha256_checksum text not null,
  constraint campaign_closeout_completions_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint campaign_closeout_completions_campaign_fk
    foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id),
  constraint campaign_closeout_completions_fulfillment_fk
    foreign key (organization_id, campaign_fulfillment_evidence_id)
    references public.campaign_fulfillment_evidence(organization_id, id),
  constraint campaign_closeout_completions_submission_fk
    foreign key (organization_id, campaign_printer_submission_id)
    references public.campaign_printer_submissions(organization_id, id),
  constraint campaign_closeout_completions_release_fk
    foreign key (campaign_production_release_id)
    references public.campaign_production_releases(id),
  constraint campaign_closeout_completions_package_fk
    foreign key (organization_id, campaign_production_package_id)
    references public.campaign_production_packages(organization_id, id),
  constraint campaign_closeout_completions_membership_fk
    foreign key (organization_id, completing_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint campaign_closeout_completions_campaign_key
    unique (organization_id, campaign_id),
  constraint campaign_closeout_completions_fulfillment_key
    unique (organization_id, campaign_fulfillment_evidence_id),
  constraint campaign_closeout_completions_operation_key
    unique (organization_id, operation_id),
  constraint campaign_closeout_completions_organization_id_key
    unique (organization_id, id),
  constraint campaign_closeout_completions_source_status_check
    check (source_status = 'mailed_or_published'),
  constraint campaign_closeout_completions_target_status_check
    check (target_status = 'completed'),
  constraint campaign_closeout_completions_placement_count_check
    check (completed_placement_count between 1 and 500),
  constraint campaign_closeout_completions_fingerprint_check
    check (request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$')
);

create index campaign_closeout_completions_membership_idx
  on public.campaign_closeout_completions(
    organization_id, completing_membership_id
  );

alter table public.campaign_fulfillment_evidence owner to postgres;
alter table public.campaign_closeout_completions owner to postgres;
alter table public.campaign_fulfillment_evidence enable row level security;
alter table public.campaign_closeout_completions enable row level security;
revoke all on public.campaign_fulfillment_evidence,
  public.campaign_closeout_completions
from public, anon, authenticated, service_role;

create function public.require_campaign_closeout_lineage()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_table_name = 'campaign_fulfillment_evidence' then
    if not exists (
      select 1
      from public.campaign_printer_submissions as submission
      join public.campaign_production_releases as release
        on release.organization_id = submission.organization_id
        and release.campaign_id = submission.campaign_id
        and release.id = submission.campaign_production_release_id
      join public.campaign_production_packages as package
        on package.organization_id = submission.organization_id
        and package.campaign_id = submission.campaign_id
        and package.id = submission.campaign_production_package_id
        and package.campaign_production_release_id = release.id
      where submission.organization_id = new.organization_id
        and submission.campaign_id = new.campaign_id
        and submission.id = new.campaign_printer_submission_id
        and release.id = new.campaign_production_release_id
        and package.id = new.campaign_production_package_id
        and submission.source_status = 'ready_for_print'
        and submission.target_status = 'sent_to_printer'
        and release.source_status = 'proofing'
        and release.target_status = 'ready_for_print'
    ) then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_FULFILLMENT_INVARIANT_FAILURE';
    end if;
  elsif not exists (
    select 1
    from public.campaign_fulfillment_evidence as fulfillment
    where fulfillment.organization_id = new.organization_id
      and fulfillment.campaign_id = new.campaign_id
      and fulfillment.id = new.campaign_fulfillment_evidence_id
      and fulfillment.campaign_printer_submission_id
        = new.campaign_printer_submission_id
      and fulfillment.campaign_production_release_id
        = new.campaign_production_release_id
      and fulfillment.campaign_production_package_id
        = new.campaign_production_package_id
      and fulfillment.source_status = 'sent_to_printer'
      and fulfillment.target_status = 'mailed_or_published'
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

alter function public.require_campaign_closeout_lineage() owner to postgres;
revoke all on function public.require_campaign_closeout_lineage()
  from public, anon, authenticated, service_role;

create trigger campaign_fulfillment_evidence_require_lineage
before insert on public.campaign_fulfillment_evidence
for each row execute function public.require_campaign_closeout_lineage();
create trigger campaign_closeout_completions_require_lineage
before insert on public.campaign_closeout_completions
for each row execute function public.require_campaign_closeout_lineage();

create function public.reject_campaign_closeout_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using errcode = '55000',
    message = case when tg_table_name = 'campaign_fulfillment_evidence'
      then 'CAMPAIGN_FULFILLMENT_EVIDENCE_IMMUTABLE'
      else 'CAMPAIGN_CLOSEOUT_COMPLETION_IMMUTABLE' end;
end
$$;

alter function public.reject_campaign_closeout_evidence_mutation()
  owner to postgres;
revoke all on function public.reject_campaign_closeout_evidence_mutation()
  from public, anon, authenticated, service_role;

create trigger campaign_fulfillment_evidence_reject_mutation
before update or delete on public.campaign_fulfillment_evidence
for each row execute function public.reject_campaign_closeout_evidence_mutation();
create trigger campaign_closeout_completions_reject_mutation
before update or delete on public.campaign_closeout_completions
for each row execute function public.reject_campaign_closeout_evidence_mutation();

-- Completed Placements remain valid historical members of the exact package.
create or replace function public.campaign_production_package_integrity_valid(
  p_org_id uuid,
  p_campaign_id uuid,
  p_release_id uuid,
  p_package_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_package public.campaign_production_packages;
  v_child_count bigint;
  v_total_bytes numeric;
  v_invalid_count bigint;
begin
  select package.* into v_package
  from public.campaign_production_packages as package
  join public.campaign_production_releases as release
    on release.organization_id = package.organization_id
    and release.campaign_id = package.campaign_id
    and release.id = package.campaign_production_release_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print'
  where package.organization_id = p_org_id
    and package.campaign_id = p_campaign_id
    and package.campaign_production_release_id = p_release_id
    and package.id = p_package_id;
  if not found then return false; end if;

  select pg_catalog.count(*),
    coalesce(pg_catalog.sum(asset.byte_size::numeric), 0),
    pg_catalog.count(*) filter (where
      object.id is null
      or object.id is distinct from child.storage_object_id
      or object.version::text is null
      or object.version::text is distinct from child.storage_object_version
      or object.metadata is null
      or pg_catalog.jsonb_typeof(object.metadata) <> 'object'
      or not (object.metadata ?& array['size', 'mimetype'])
      or (object.metadata->>'size') !~ '^[0-9]+$'
      or pg_catalog.char_length(object.metadata->>'size') > 19
      or (case when (object.metadata->>'size') ~ '^[0-9]+$'
        and pg_catalog.char_length(object.metadata->>'size') <= 19
        then (object.metadata->>'size')::numeric <> asset.byte_size::numeric
        else true end)
      or pg_catalog.lower(pg_catalog.btrim(object.metadata->>'mimetype'))
        is distinct from asset.mime_type
      or v_package.manifest_json->'slots'->(child.slot_sequence - 1)
        ->'artwork'->(child.asset_sequence - 1)->>'sequence'
        is distinct from child.asset_sequence::text
      or v_package.manifest_json->'slots'->(child.slot_sequence - 1)
        ->'artwork'->(child.asset_sequence - 1)->>'path'
        is distinct from child.package_path
      or v_package.manifest_json->'slots'->(child.slot_sequence - 1)
        ->'artwork'->(child.asset_sequence - 1)->>'sha256'
        is distinct from child.sha256_checksum
      or v_package.manifest_json->'slots'->(child.slot_sequence - 1)
        ->'artwork'->(child.asset_sequence - 1)->>'media_type'
        is distinct from asset.mime_type
      or v_package.manifest_json->'slots'->(child.slot_sequence - 1)
        ->'artwork'->(child.asset_sequence - 1)->>'bytes'
        is distinct from asset.byte_size::text
      or not exists (
        select 1
        from public.artwork_versions as version
        join public.artwork_packages as artwork_package
          on artwork_package.organization_id = version.organization_id
          and artwork_package.id = version.artwork_package_id
          and artwork_package.current_version_id = version.id
        join public.placements as placement
          on placement.organization_id = artwork_package.organization_id
          and placement.id = artwork_package.placement_id
          and placement.campaign_id = p_campaign_id
          and placement.status in ('confirmed', 'completed')
          and placement.artwork_status = 'print_ready'
        join public.artwork_print_ready_releases as artwork_release
          on artwork_release.organization_id = placement.organization_id
          and artwork_release.placement_id = placement.id
          and artwork_release.artwork_package_id = artwork_package.id
          and artwork_release.artwork_version_id = version.id
        where version.organization_id = p_org_id
          and version.id = asset.artwork_version_id
      )
    )
  into v_child_count, v_total_bytes, v_invalid_count
  from public.campaign_production_package_assets as child
  join public.artwork_assets as asset
    on asset.organization_id = child.organization_id
    and asset.id = child.source_artwork_asset_id
  left join storage.objects as object
    on object.bucket_id = asset.storage_bucket
    and object.name = asset.storage_object_path
  where child.organization_id = p_org_id
    and child.campaign_production_package_id = p_package_id;

  return v_child_count = v_package.asset_count
    and v_total_bytes = v_package.total_asset_bytes::numeric
    and v_invalid_count = 0;
end
$$;

alter function public.campaign_production_package_integrity_valid(
  uuid, uuid, uuid, uuid
) owner to postgres;
revoke all on function public.campaign_production_package_integrity_valid(
  uuid, uuid, uuid, uuid
) from public, anon, authenticated, service_role;

-- Completion may change only Placement status, only while the matching
-- uncommitted completion evidence is visible in this transaction.
create or replace function public.guard_placement_production_composition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old_protected boolean := false;
  v_new_protected boolean := false;
  v_completion_setting text;
begin
  if tg_op <> 'INSERT' then
    v_old_protected := public.is_campaign_in_protected_production_state(
      old.organization_id, old.campaign_id
    );
  end if;
  if tg_op <> 'DELETE' then
    v_new_protected := public.is_campaign_in_protected_production_state(
      new.organization_id, new.campaign_id
    );
  end if;

  if tg_op = 'UPDATE'
    and old.status = 'confirmed'
    and new.status = 'completed'
    and pg_catalog.to_jsonb(new) - array['status', 'updated_at']
      = pg_catalog.to_jsonb(old) - array['status', 'updated_at']
  then
    v_completion_setting := pg_catalog.current_setting(
      'atlas.production_closeout_completion_id', true
    );
    if v_completion_setting ~
      '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      and exists (
        select 1
        from public.campaign_closeout_completions as completion
        join public.campaigns as campaign
          on campaign.organization_id = completion.organization_id
          and campaign.id = completion.campaign_id
          and campaign.status = 'mailed_or_published'
        where completion.id = v_completion_setting::uuid
          and completion.organization_id = old.organization_id
          and completion.campaign_id = old.campaign_id
          and completion.source_status = 'mailed_or_published'
          and completion.target_status = 'completed'
      )
    then
      return new;
    end if;
  end if;

  if tg_op = 'INSERT' and v_new_protected then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  elsif tg_op = 'DELETE' and v_old_protected then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  elsif tg_op = 'UPDATE' and (v_old_protected or v_new_protected)
    and pg_catalog.to_jsonb(new) - 'updated_at'
      is distinct from pg_catalog.to_jsonb(old) - 'updated_at'
  then
    if new.artwork_status is distinct from old.artwork_status then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE';
    end if;
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end
$$;

alter function public.guard_placement_production_composition()
  owner to postgres;
revoke all on function public.guard_placement_production_composition()
  from public, anon, authenticated, service_role;

create function public.require_campaign_fulfillment_evidence()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'sent_to_printer' and new.status = 'mailed_or_published'
    and not exists (
      select 1 from public.campaign_fulfillment_evidence as evidence
      where evidence.organization_id = new.organization_id
        and evidence.campaign_id = new.id
        and evidence.source_status = old.status
        and evidence.target_status = new.status
    )
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_FULFILLMENT_EVIDENCE_REQUIRED';
  end if;
  return new;
end
$$;

create function public.require_campaign_closeout_completion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'mailed_or_published' and new.status = 'completed'
    and not exists (
      select 1 from public.campaign_closeout_completions as completion
      where completion.organization_id = new.organization_id
        and completion.campaign_id = new.id
        and completion.source_status = old.status
        and completion.target_status = new.status
    )
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_CLOSEOUT_COMPLETION_REQUIRED';
  end if;
  return new;
end
$$;

alter function public.require_campaign_fulfillment_evidence() owner to postgres;
alter function public.require_campaign_closeout_completion() owner to postgres;
revoke all on function public.require_campaign_fulfillment_evidence(),
  public.require_campaign_closeout_completion()
from public, anon, authenticated, service_role;

create trigger campaigns_require_fulfillment_evidence
before update on public.campaigns
for each row execute function public.require_campaign_fulfillment_evidence();
create trigger campaigns_require_closeout_completion
before update on public.campaigns
for each row execute function public.require_campaign_closeout_completion();

create or replace function public.transition_campaign_status(
  org_id uuid,
  campaign_id uuid,
  new_status public.campaign_status
)
returns table(authoritative_campaign_id uuid, status public.campaign_status)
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
  select membership.role into actor_role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = org_id
    and membership.user_id = uid and membership.status = 'active';
  if actor_role is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select campaign.status into old_status
  from public.campaigns as campaign
  where campaign.id = transition_campaign_status.campaign_id
    and campaign.organization_id = transition_campaign_status.org_id
  for update;
  if not found then
    raise exception using errcode = '22023', message = 'INVALID_CAMPAIGN';
  end if;
  if not (
    actor_role in ('owner', 'administrator')
    or (actor_role = 'sales_manager'
      and old_status in ('draft', 'selling', 'artwork_collection'))
    or (actor_role = 'designer'
      and old_status in ('proofing', 'ready_for_print'))
  ) then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED';
  end if;
  if new_status = 'ready_for_print'
    and old_status in ('proofing', 'ready_for_print')
    and actor_role in ('owner', 'administrator', 'designer')
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED';
  end if;
  if new_status = 'sent_to_printer'
    and old_status in ('ready_for_print', 'sent_to_printer')
    and actor_role in ('owner', 'administrator', 'designer')
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED';
  end if;
  if new_status = 'mailed_or_published'
    and old_status in ('sent_to_printer', 'mailed_or_published')
    and actor_role in ('owner', 'administrator')
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_FULFILLMENT_RPC_REQUIRED';
  end if;
  if new_status = 'completed'
    and old_status in ('mailed_or_published', 'completed')
    and actor_role in ('owner', 'administrator')
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_CLOSEOUT_RPC_REQUIRED';
  end if;
  if old_status in ('completed', 'canceled') then
    raise exception using errcode = '55000', message = 'CAMPAIGN_ALREADY_TERMINAL';
  end if;
  if new_status = 'canceled' then
    raise exception using errcode = '22023', message = 'INVALID_CAMPAIGN_TRANSITION';
  end if;
  if not (
    (old_status = 'draft' and new_status = 'selling')
    or (old_status = 'selling' and new_status = 'artwork_collection')
    or (old_status = 'artwork_collection' and new_status = 'proofing')
  ) then
    raise exception using errcode = '55000', message = 'INVALID_CAMPAIGN_TRANSITION';
  end if;
  if not (actor_role in ('owner', 'administrator') or (
    actor_role = 'sales_manager'
    and old_status in ('draft', 'selling', 'artwork_collection')
  )) then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED';
  end if;
  update public.campaigns as campaign set status = new_status
  where campaign.id = transition_campaign_status.campaign_id;
  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (org_id, uid, 'campaign.status_changed', 'campaign', campaign_id,
    pg_catalog.jsonb_build_object('old_status', old_status, 'new_status', new_status));
  return query select transition_campaign_status.campaign_id, new_status;
end
$$;

alter function public.transition_campaign_status(
  uuid, uuid, public.campaign_status
) owner to postgres;
revoke all on function public.transition_campaign_status(
  uuid, uuid, public.campaign_status
) from public, anon;
grant execute on function public.transition_campaign_status(
  uuid, uuid, public.campaign_status
) to authenticated;

create function public.record_campaign_fulfillment(
  p_org_id uuid,
  p_campaign_id uuid,
  p_operation_id uuid,
  p_fulfillment_kind text,
  p_occurred_at timestamptz,
  p_actual_quantity integer,
  p_confirmation_source text,
  p_evidence_reference text,
  p_discrepancy_note text default null
)
returns table(
  campaign_id uuid,
  previous_status public.campaign_status,
  current_status public.campaign_status,
  fulfillment_kind text,
  occurred_at timestamptz,
  actual_quantity integer,
  confirmation_source text,
  evidence_reference text,
  discrepancy_note text,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_membership public.organization_memberships;
  v_membership_count integer;
  v_campaign public.campaigns;
  v_release public.campaign_production_releases;
  v_package public.campaign_production_packages;
  v_submission public.campaign_printer_submissions;
  v_existing public.campaign_fulfillment_evidence;
  v_source text;
  v_reference text;
  v_note text;
  v_fingerprint text;
  v_recorded_at timestamptz := pg_catalog.transaction_timestamp();
  v_timezone text;
  v_timezone_valid boolean := false;
  v_occurred_local_date date;
  v_changed integer;
begin
  if v_uid is null then raise exception using errcode = '28000', message = 'AUTH_REQUIRED'; end if;
  if p_org_id is null or p_campaign_id is null or p_operation_id is null
    or p_occurred_at is null or p_fulfillment_kind not in ('mailed', 'published')
    or p_confirmation_source is null or p_evidence_reference is null
  then raise exception using errcode = '22023', message = 'CAMPAIGN_FULFILLMENT_INVALID'; end if;

  v_source := pg_catalog.btrim(pg_catalog.normalize(p_confirmation_source, 'NFKC'));
  v_reference := pg_catalog.btrim(pg_catalog.normalize(p_evidence_reference, 'NFKC'));
  if p_discrepancy_note is not null then
    v_note := pg_catalog.btrim(pg_catalog.normalize(p_discrepancy_note, 'NFKC'));
    if v_note = '' then v_note := null; end if;
  end if;
  if pg_catalog.char_length(v_source) not between 1 and 160
    or v_source ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(v_reference) not between 1 and 500
    or v_reference ~ '[<>[:cntrl:]]'
    or v_reference ~* '(^|[[:space:]])[a-z][a-z0-9+.-]*://'
    or v_reference ~* '(^|[[:space:]])www\.'
    or (v_note is not null and (
      pg_catalog.char_length(v_note) > 2000 or v_note ~ '[<>[:cntrl:]]'
    ))
    or (p_actual_quantity is not null
      and p_actual_quantity not between 1 and 10000000)
    or p_occurred_at > v_recorded_at
  then raise exception using errcode = '22023', message = 'CAMPAIGN_FULFILLMENT_INVALID'; end if;

  select pg_catalog.count(*) into v_membership_count
  from public.organization_memberships as membership
  join public.organizations as organization on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id and membership.user_id = v_uid
    and membership.status = 'active';
  if v_membership_count = 1 then
    select membership.* into v_membership
    from public.organization_memberships as membership
    join public.organizations as organization on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    where membership.organization_id = p_org_id and membership.user_id = v_uid
      and membership.status = 'active'
    for share of membership, organization, profile;
  end if;
  if v_membership_count <> 1 then raise exception using errcode = '42501',
    message = 'CAMPAIGN_FULFILLMENT_TRUSTED_CONTEXT_INVALID'; end if;
  if v_membership.role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'CAMPAIGN_FULFILLMENT_NOT_AUTHORIZED';
  end if;

  v_fingerprint := pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
    public.canonicalize_campaign_production_json(pg_catalog.jsonb_build_object(
      'actual_quantity', p_actual_quantity,
      'confirmation_source', v_source,
      'discrepancy_note', v_note,
      'evidence_reference', v_reference,
      'fulfillment_kind', p_fulfillment_kind,
      'occurred_at', p_occurred_at
    )), 'UTF8'), 'sha256'), 'hex');
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'campaign_fulfillment_operation:' || p_org_id::text || ':' || p_operation_id::text, 0
  ));
  select campaign.* into v_campaign from public.campaigns as campaign
  where campaign.organization_id = p_org_id and campaign.id = p_campaign_id for update;
  if not found then raise exception using errcode = '22023', message = 'CAMPAIGN_NOT_FOUND'; end if;
  select evidence.* into v_existing from public.campaign_fulfillment_evidence as evidence
  where evidence.organization_id = p_org_id and evidence.operation_id = p_operation_id for update;
  if found then
    if v_existing.campaign_id is distinct from p_campaign_id
      or v_existing.request_fingerprint_sha256_checksum is distinct from v_fingerprint
      or v_existing.fulfillment_kind is distinct from p_fulfillment_kind
      or v_existing.occurred_at is distinct from p_occurred_at
      or v_existing.actual_quantity is distinct from p_actual_quantity
      or v_existing.confirmation_source is distinct from v_source
      or v_existing.evidence_reference is distinct from v_reference
      or v_existing.discrepancy_note is distinct from v_note
    then raise exception using errcode = '55000', message = 'CAMPAIGN_FULFILLMENT_OPERATION_CONFLICT'; end if;
    return query select v_existing.campaign_id, v_existing.source_status,
      v_existing.target_status, v_existing.fulfillment_kind, v_existing.occurred_at,
      v_existing.actual_quantity, v_existing.confirmation_source,
      v_existing.evidence_reference, v_existing.discrepancy_note, true;
    return;
  end if;
  if v_campaign.status <> 'sent_to_printer' then raise exception using errcode = '55000',
    message = 'CAMPAIGN_FULFILLMENT_SOURCE_STATUS_INVALID'; end if;

  select organization.timezone into v_timezone
  from public.organizations as organization
  where organization.id = p_org_id;
  select exists (
    select 1 from pg_catalog.pg_timezone_names as timezone_name
    where timezone_name.name = v_timezone
  ) into v_timezone_valid;
  if not v_timezone_valid then raise exception using errcode = '22023',
    message = 'CAMPAIGN_FULFILLMENT_INVALID'; end if;
  v_occurred_local_date := (p_occurred_at at time zone v_timezone)::date;
  if (
    v_occurred_local_date is distinct from v_campaign.publication_date
    or (
      p_actual_quantity is not null
      and p_actual_quantity is distinct from v_campaign.mailing_quantity
    )
  ) and v_note is null
  then raise exception using errcode = '22023',
    message = 'CAMPAIGN_FULFILLMENT_INVALID'; end if;

  select release.* into v_release from public.campaign_production_releases as release
  where release.organization_id = p_org_id and release.campaign_id = p_campaign_id for update;
  select package.* into v_package from public.campaign_production_packages as package
  where package.organization_id = p_org_id and package.campaign_id = p_campaign_id
    and package.campaign_production_release_id = v_release.id for update;
  select submission.* into v_submission from public.campaign_printer_submissions as submission
  where submission.organization_id = p_org_id and submission.campaign_id = p_campaign_id
    and submission.campaign_production_release_id = v_release.id
    and submission.campaign_production_package_id = v_package.id for update;
  if v_release.id is null or v_package.id is null or v_submission.id is null then
    raise exception using errcode = '55000', message = 'CAMPAIGN_FULFILLMENT_INVARIANT_FAILURE';
  end if;
  if p_occurred_at < v_submission.submitted_at then raise exception using errcode = '22023',
    message = 'CAMPAIGN_FULFILLMENT_INVALID'; end if;
  if exists (select 1 from public.campaign_fulfillment_evidence as evidence
    where evidence.organization_id = p_org_id and evidence.campaign_id = p_campaign_id)
  then raise exception using errcode = '55000', message = 'CAMPAIGN_FULFILLMENT_ALREADY_RECORDED'; end if;
  perform 1 from storage.objects as object where exists (
    select 1 from public.campaign_production_package_assets as child
    join public.artwork_assets as asset on asset.organization_id = child.organization_id
      and asset.id = child.source_artwork_asset_id
    where child.organization_id = p_org_id
      and child.campaign_production_package_id = v_package.id
      and object.bucket_id = asset.storage_bucket and object.name = asset.storage_object_path
  ) order by object.id for share of object;
  if not public.campaign_production_package_integrity_valid(
    p_org_id, p_campaign_id, v_release.id, v_package.id
  ) then raise exception using errcode = '55000', message = 'CAMPAIGN_PRODUCTION_PACKAGE_STALE'; end if;

  insert into public.campaign_fulfillment_evidence(
    organization_id, campaign_id, campaign_printer_submission_id,
    campaign_production_release_id, campaign_production_package_id, operation_id,
    source_status, target_status, fulfillment_kind, occurred_at, actual_quantity,
    confirmation_source, evidence_reference, discrepancy_note, recorded_at,
    recording_membership_id, request_fingerprint_sha256_checksum
  ) values (p_org_id, p_campaign_id, v_submission.id, v_release.id, v_package.id,
    p_operation_id, 'sent_to_printer', 'mailed_or_published', p_fulfillment_kind,
    p_occurred_at, p_actual_quantity, v_source, v_reference, v_note, v_recorded_at,
    v_membership.id, v_fingerprint);
  update public.campaigns as campaign set status = 'mailed_or_published'
  where campaign.organization_id = p_org_id and campaign.id = p_campaign_id
    and campaign.status = 'sent_to_printer';
  get diagnostics v_changed = row_count;
  if v_changed <> 1 then raise exception using errcode = '40001',
    message = 'CAMPAIGN_FULFILLMENT_CONCURRENT_STATE_CHANGE'; end if;
  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (p_org_id, v_uid, 'campaign.fulfillment_recorded', 'campaign', p_campaign_id,
    pg_catalog.jsonb_build_object('previous_status','sent_to_printer',
      'current_status','mailed_or_published','fulfillment_kind',p_fulfillment_kind,
      'occurred_at',p_occurred_at,'actual_quantity',p_actual_quantity,
      'confirmation_source',v_source,'evidence_reference',v_reference,
      'discrepancy_note',v_note));
  return query select p_campaign_id, 'sent_to_printer'::public.campaign_status,
    'mailed_or_published'::public.campaign_status, p_fulfillment_kind,
    p_occurred_at, p_actual_quantity, v_source, v_reference, v_note, false;
exception when unique_violation then
  raise exception using errcode = '55000', message = 'CAMPAIGN_FULFILLMENT_INVARIANT_FAILURE';
when serialization_failure or deadlock_detected then
  raise exception using errcode = '40001', message = 'CAMPAIGN_FULFILLMENT_CONCURRENT_STATE_CHANGE';
when others then
  if sqlerrm in ('AUTH_REQUIRED','CAMPAIGN_FULFILLMENT_INVALID',
    'CAMPAIGN_FULFILLMENT_TRUSTED_CONTEXT_INVALID','CAMPAIGN_FULFILLMENT_NOT_AUTHORIZED',
    'CAMPAIGN_NOT_FOUND','CAMPAIGN_FULFILLMENT_OPERATION_CONFLICT',
    'CAMPAIGN_FULFILLMENT_SOURCE_STATUS_INVALID','CAMPAIGN_FULFILLMENT_INVARIANT_FAILURE',
    'CAMPAIGN_FULFILLMENT_ALREADY_RECORDED','CAMPAIGN_PRODUCTION_PACKAGE_STALE',
    'CAMPAIGN_FULFILLMENT_CONCURRENT_STATE_CHANGE','CAMPAIGN_FULFILLMENT_EVIDENCE_REQUIRED')
  then raise; end if;
  raise exception using errcode = '55000', message = 'CAMPAIGN_FULFILLMENT_INVARIANT_FAILURE';
end
$$;

alter function public.record_campaign_fulfillment(
  uuid, uuid, uuid, text, timestamptz, integer, text, text, text
) owner to postgres;
revoke all on function public.record_campaign_fulfillment(
  uuid, uuid, uuid, text, timestamptz, integer, text, text, text
) from public, anon, service_role;
grant execute on function public.record_campaign_fulfillment(
  uuid, uuid, uuid, text, timestamptz, integer, text, text, text
) to authenticated;

create function public.complete_campaign_closeout(
  p_org_id uuid, p_campaign_id uuid, p_operation_id uuid
)
returns table(
  campaign_id uuid,
  previous_status public.campaign_status,
  current_status public.campaign_status,
  completed_at timestamptz,
  completed_placement_count integer,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_membership public.organization_memberships;
  v_membership_count integer;
  v_campaign public.campaigns;
  v_fulfillment public.campaign_fulfillment_evidence;
  v_release public.campaign_production_releases;
  v_package public.campaign_production_packages;
  v_submission public.campaign_printer_submissions;
  v_existing public.campaign_closeout_completions;
  v_completion_id uuid := pg_catalog.gen_random_uuid();
  v_completed_at timestamptz := pg_catalog.transaction_timestamp();
  v_fingerprint text;
  v_placement_count integer;
  v_changed integer;
  v_placement record;
begin
  if v_uid is null then raise exception using errcode = '28000', message = 'AUTH_REQUIRED'; end if;
  if p_org_id is null or p_campaign_id is null or p_operation_id is null then
    raise exception using errcode = '22023', message = 'CAMPAIGN_CLOSEOUT_INVALID'; end if;
  select pg_catalog.count(*) into v_membership_count
  from public.organization_memberships as membership
  join public.organizations as organization on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile on profile.id = membership.user_id
    and profile.status = 'active' and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id and membership.user_id = v_uid
    and membership.status = 'active';
  if v_membership_count = 1 then
    select membership.* into v_membership
    from public.organization_memberships as membership
    join public.organizations as organization on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile on profile.id = membership.user_id
      and profile.status = 'active' and profile.active_organization_id = membership.organization_id
    where membership.organization_id = p_org_id and membership.user_id = v_uid
      and membership.status = 'active'
    for share of membership, organization, profile;
  end if;
  if v_membership_count <> 1 then raise exception using errcode = '42501',
    message = 'CAMPAIGN_CLOSEOUT_TRUSTED_CONTEXT_INVALID'; end if;
  if v_membership.role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'CAMPAIGN_CLOSEOUT_NOT_AUTHORIZED'; end if;
  v_fingerprint := pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
    public.canonicalize_campaign_production_json(pg_catalog.jsonb_build_object(
      'campaign_id', p_campaign_id::text
    )), 'UTF8'), 'sha256'), 'hex');
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'campaign_closeout_operation:' || p_org_id::text || ':' || p_operation_id::text, 0
  ));
  select campaign.* into v_campaign from public.campaigns as campaign
  where campaign.organization_id = p_org_id and campaign.id = p_campaign_id for update;
  if not found then raise exception using errcode = '22023', message = 'CAMPAIGN_NOT_FOUND'; end if;
  select completion.* into v_existing from public.campaign_closeout_completions as completion
  where completion.organization_id = p_org_id and completion.operation_id = p_operation_id for update;
  if found then
    if v_existing.campaign_id is distinct from p_campaign_id
      or v_existing.request_fingerprint_sha256_checksum is distinct from v_fingerprint
    then raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_OPERATION_CONFLICT'; end if;
    return query select v_existing.campaign_id, v_existing.source_status,
      v_existing.target_status, v_existing.completed_at,
      v_existing.completed_placement_count, true;
    return;
  end if;
  if v_campaign.status <> 'mailed_or_published' then raise exception using errcode = '55000',
    message = 'CAMPAIGN_CLOSEOUT_SOURCE_STATUS_INVALID'; end if;
  select fulfillment.* into v_fulfillment from public.campaign_fulfillment_evidence as fulfillment
  where fulfillment.organization_id = p_org_id and fulfillment.campaign_id = p_campaign_id for update;
  select release.* into v_release from public.campaign_production_releases as release
  where release.organization_id = p_org_id and release.campaign_id = p_campaign_id for update;
  select package.* into v_package from public.campaign_production_packages as package
  where package.organization_id = p_org_id and package.campaign_id = p_campaign_id
    and package.campaign_production_release_id = v_release.id for update;
  select submission.* into v_submission from public.campaign_printer_submissions as submission
  where submission.organization_id = p_org_id and submission.campaign_id = p_campaign_id
    and submission.id = v_fulfillment.campaign_printer_submission_id
    and submission.campaign_production_release_id = v_release.id
    and submission.campaign_production_package_id = v_package.id for update;
  if v_fulfillment.id is null or v_release.id is null or v_package.id is null
    or v_submission.id is null
  then raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE'; end if;
  if exists (select 1 from public.campaign_closeout_completions as completion
    where completion.organization_id = p_org_id and completion.campaign_id = p_campaign_id)
  then raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_ALREADY_COMPLETED'; end if;
  perform 1 from storage.objects as object where exists (
    select 1 from public.campaign_production_package_assets as child
    join public.artwork_assets as asset on asset.organization_id = child.organization_id
      and asset.id = child.source_artwork_asset_id
    where child.organization_id = p_org_id
      and child.campaign_production_package_id = v_package.id
      and object.bucket_id = asset.storage_bucket and object.name = asset.storage_object_path
  ) order by object.id for share of object;
  if not public.campaign_production_package_integrity_valid(
    p_org_id, p_campaign_id, v_release.id, v_package.id
  ) then raise exception using errcode = '55000', message = 'CAMPAIGN_PRODUCTION_PACKAGE_STALE'; end if;
  perform 1 from public.campaign_slots as slot
  where slot.organization_id = p_org_id and slot.campaign_id = p_campaign_id
  order by slot.id for update;
  perform 1 from public.placements as placement
  where placement.organization_id = p_org_id and placement.campaign_id = p_campaign_id
  order by placement.id for update;
  select pg_catalog.count(*)::integer into v_placement_count
  from public.placements as placement
  where placement.organization_id = p_org_id and placement.campaign_id = p_campaign_id;
  if v_placement_count not between 1 and 500 or exists (
    select 1 from public.placements as placement
    where placement.organization_id = p_org_id and placement.campaign_id = p_campaign_id
      and placement.status <> 'confirmed'
  ) then raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_PLACEMENT_INVARIANT_FAILURE'; end if;

  insert into public.campaign_closeout_completions(
    id, organization_id, campaign_id, campaign_fulfillment_evidence_id,
    campaign_printer_submission_id, campaign_production_release_id,
    campaign_production_package_id, operation_id, source_status, target_status,
    completed_at, completing_membership_id, completed_placement_count,
    request_fingerprint_sha256_checksum
  ) values (v_completion_id, p_org_id, p_campaign_id, v_fulfillment.id,
    v_submission.id, v_release.id, v_package.id, p_operation_id,
    'mailed_or_published', 'completed', v_completed_at, v_membership.id,
    v_placement_count, v_fingerprint);
  perform pg_catalog.set_config(
    'atlas.production_closeout_completion_id', v_completion_id::text, true
  );
  for v_placement in
    select placement.id from public.placements as placement
    where placement.organization_id = p_org_id and placement.campaign_id = p_campaign_id
      and placement.status = 'confirmed' order by placement.id
  loop
    update public.placements as placement set status = 'completed'
    where placement.id = v_placement.id and placement.status = 'confirmed';
    insert into public.audit_events(
      organization_id, actor_user_id, event_type, entity_type, entity_id, details
    ) values (p_org_id, v_uid, 'placement.completed', 'placement', v_placement.id,
      pg_catalog.jsonb_build_object('campaign_status','completed'));
  end loop;
  get diagnostics v_changed = row_count;
  if (select pg_catalog.count(*) from public.placements as placement
      where placement.organization_id = p_org_id and placement.campaign_id = p_campaign_id
        and placement.status = 'completed') <> v_placement_count
  then raise exception using errcode = '40001', message = 'CAMPAIGN_CLOSEOUT_CONCURRENT_STATE_CHANGE'; end if;
  update public.campaigns as campaign set status = 'completed'
  where campaign.organization_id = p_org_id and campaign.id = p_campaign_id
    and campaign.status = 'mailed_or_published';
  get diagnostics v_changed = row_count;
  if v_changed <> 1 then raise exception using errcode = '40001',
    message = 'CAMPAIGN_CLOSEOUT_CONCURRENT_STATE_CHANGE'; end if;
  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (p_org_id, v_uid, 'campaign.closeout_completed', 'campaign', p_campaign_id,
    pg_catalog.jsonb_build_object('previous_status','mailed_or_published',
      'current_status','completed','completed_placement_count',v_placement_count));
  return query select p_campaign_id, 'mailed_or_published'::public.campaign_status,
    'completed'::public.campaign_status, v_completed_at, v_placement_count, false;
exception when unique_violation then
  raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE';
when serialization_failure or deadlock_detected then
  raise exception using errcode = '40001', message = 'CAMPAIGN_CLOSEOUT_CONCURRENT_STATE_CHANGE';
when others then
  if sqlerrm in ('AUTH_REQUIRED','CAMPAIGN_CLOSEOUT_INVALID',
    'CAMPAIGN_CLOSEOUT_TRUSTED_CONTEXT_INVALID','CAMPAIGN_CLOSEOUT_NOT_AUTHORIZED',
    'CAMPAIGN_NOT_FOUND','CAMPAIGN_CLOSEOUT_OPERATION_CONFLICT',
    'CAMPAIGN_CLOSEOUT_SOURCE_STATUS_INVALID','CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE',
    'CAMPAIGN_CLOSEOUT_ALREADY_COMPLETED','CAMPAIGN_CLOSEOUT_PLACEMENT_INVARIANT_FAILURE',
    'CAMPAIGN_PRODUCTION_PACKAGE_STALE','CAMPAIGN_CLOSEOUT_CONCURRENT_STATE_CHANGE',
    'CAMPAIGN_CLOSEOUT_COMPLETION_REQUIRED','CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE')
  then raise; end if;
  raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE';
end
$$;

alter function public.complete_campaign_closeout(uuid, uuid, uuid)
  owner to postgres;
revoke all on function public.complete_campaign_closeout(uuid, uuid, uuid)
  from public, anon, service_role;
grant execute on function public.complete_campaign_closeout(uuid, uuid, uuid)
  to authenticated;

create function public.get_campaign_production_closeout(
  p_org_id uuid, p_campaign_id uuid
)
returns table(
  campaign_id uuid,
  campaign_status public.campaign_status,
  package_integrity_verified boolean,
  submission_present boolean,
  fulfillment_present boolean,
  fulfillment_kind text,
  occurred_at timestamptz,
  actual_quantity integer,
  confirmation_source text,
  evidence_reference text,
  discrepancy_note text,
  recorded_by_display_name text,
  completion_present boolean,
  completed_at timestamptz,
  completed_by_display_name text,
  confirmed_placement_count integer,
  completed_placement_count integer
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_role public.organization_role;
  v_membership_count integer;
  v_campaign public.campaigns;
  v_release public.campaign_production_releases;
  v_package public.campaign_production_packages;
  v_submission public.campaign_printer_submissions;
  v_fulfillment public.campaign_fulfillment_evidence;
  v_completion public.campaign_closeout_completions;
  v_submission_count integer;
  v_fulfillment_count integer;
  v_completion_count integer;
  v_recorded_by text;
  v_completed_by text;
  v_confirmed integer;
  v_completed integer;
begin
  if v_uid is null then raise exception using errcode = '28000', message = 'AUTH_REQUIRED'; end if;
  if p_org_id is null or p_campaign_id is null then raise exception using errcode = '22023',
    message = 'CAMPAIGN_CLOSEOUT_TRUSTED_CONTEXT_INVALID'; end if;
  select pg_catalog.count(*), pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_role
  from public.organization_memberships as membership
  join public.organizations as organization on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile on profile.id = membership.user_id
    and profile.status = 'active' and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id and membership.user_id = v_uid
    and membership.status = 'active';
  if v_membership_count <> 1 then raise exception using errcode = '42501',
    message = 'CAMPAIGN_CLOSEOUT_TRUSTED_CONTEXT_INVALID'; end if;
  if v_role not in ('owner','administrator','designer','finance') then
    raise exception using errcode = '42501', message = 'CAMPAIGN_CLOSEOUT_NOT_AUTHORIZED'; end if;
  select campaign.* into v_campaign from public.campaigns as campaign
  where campaign.organization_id = p_org_id and campaign.id = p_campaign_id;
  if not found then raise exception using errcode = 'P0002', message = 'CAMPAIGN_NOT_FOUND'; end if;
  if v_campaign.status not in (
    'ready_for_print','sent_to_printer','mailed_or_published','completed','canceled'
  ) then raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_UNAVAILABLE'; end if;
  select release.* into v_release from public.campaign_production_releases as release
  where release.organization_id = p_org_id and release.campaign_id = p_campaign_id;
  select package.* into v_package from public.campaign_production_packages as package
  where package.organization_id = p_org_id and package.campaign_id = p_campaign_id
    and package.campaign_production_release_id = v_release.id;
  if v_release.id is null or v_package.id is null then raise exception using errcode = '55000',
    message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE'; end if;
  select pg_catalog.count(*) into v_submission_count
  from public.campaign_printer_submissions as submission
  where submission.organization_id = p_org_id and submission.campaign_id = p_campaign_id
    and submission.campaign_production_release_id = v_release.id
    and submission.campaign_production_package_id = v_package.id;
  if v_submission_count = 1 then
    select submission.* into strict v_submission
    from public.campaign_printer_submissions as submission
    where submission.organization_id = p_org_id and submission.campaign_id = p_campaign_id
      and submission.campaign_production_release_id = v_release.id
      and submission.campaign_production_package_id = v_package.id;
  elsif v_submission_count <> 0 then
    raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE';
  end if;
  select pg_catalog.count(*) into v_fulfillment_count
  from public.campaign_fulfillment_evidence as fulfillment
  where fulfillment.organization_id = p_org_id and fulfillment.campaign_id = p_campaign_id;
  if v_fulfillment_count = 1 then
    select fulfillment.* into strict v_fulfillment
    from public.campaign_fulfillment_evidence as fulfillment
    where fulfillment.organization_id = p_org_id and fulfillment.campaign_id = p_campaign_id;
    if v_submission_count <> 1
      or v_fulfillment.campaign_printer_submission_id <> v_submission.id
      or v_fulfillment.campaign_production_release_id <> v_release.id
      or v_fulfillment.campaign_production_package_id <> v_package.id
    then raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE'; end if;
    select coalesce(public.command_center_safe_label(profile.display_name),'Team member')
    into v_recorded_by from public.organization_memberships as membership
    join public.profiles as profile on profile.id = membership.user_id
    where membership.organization_id = p_org_id
      and membership.id = v_fulfillment.recording_membership_id;
    v_recorded_by := coalesce(v_recorded_by, 'Team member');
  elsif v_fulfillment_count <> 0 then
    raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE';
  end if;
  select pg_catalog.count(*) into v_completion_count
  from public.campaign_closeout_completions as completion
  where completion.organization_id = p_org_id and completion.campaign_id = p_campaign_id;
  if v_completion_count = 1 then
    select completion.* into strict v_completion
    from public.campaign_closeout_completions as completion
    where completion.organization_id = p_org_id and completion.campaign_id = p_campaign_id;
    if v_fulfillment_count <> 1
      or v_completion.campaign_fulfillment_evidence_id <> v_fulfillment.id
    then raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE'; end if;
    select coalesce(public.command_center_safe_label(profile.display_name),'Team member')
    into v_completed_by from public.organization_memberships as membership
    join public.profiles as profile on profile.id = membership.user_id
    where membership.organization_id = p_org_id
      and membership.id = v_completion.completing_membership_id;
    v_completed_by := coalesce(v_completed_by, 'Team member');
  elsif v_completion_count <> 0 then
    raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE';
  end if;
  if v_campaign.status in ('mailed_or_published','completed') and v_fulfillment_count <> 1
    or v_campaign.status = 'completed' and v_completion_count <> 1
    or v_campaign.status = 'sent_to_printer' and (v_fulfillment_count <> 0 or v_completion_count <> 0)
  then raise exception using errcode = '55000', message = 'CAMPAIGN_CLOSEOUT_INVARIANT_FAILURE'; end if;
  select pg_catalog.count(*) filter (where placement.status = 'confirmed')::integer,
    pg_catalog.count(*) filter (where placement.status = 'completed')::integer
  into v_confirmed, v_completed from public.placements as placement
  where placement.organization_id = p_org_id and placement.campaign_id = p_campaign_id;
  return query select v_campaign.id, v_campaign.status,
    public.campaign_production_package_integrity_valid(
      p_org_id, p_campaign_id, v_release.id, v_package.id
    ), v_submission_count = 1, v_fulfillment_count = 1,
    case when v_fulfillment_count = 1 then v_fulfillment.fulfillment_kind else null end,
    case when v_fulfillment_count = 1 then v_fulfillment.occurred_at else null end,
    case when v_fulfillment_count = 1 then v_fulfillment.actual_quantity else null end,
    case when v_fulfillment_count = 1 then v_fulfillment.confirmation_source else null end,
    case when v_fulfillment_count = 1 then v_fulfillment.evidence_reference else null end,
    case when v_fulfillment_count = 1 then v_fulfillment.discrepancy_note else null end,
    case when v_fulfillment_count = 1 then v_recorded_by else null end,
    v_completion_count = 1,
    case when v_completion_count = 1 then v_completion.completed_at else null end,
    case when v_completion_count = 1 then v_completed_by else null end,
    coalesce(v_confirmed,0), coalesce(v_completed,0);
end
$$;

alter function public.get_campaign_production_closeout(uuid, uuid)
  owner to postgres;
revoke all on function public.get_campaign_production_closeout(uuid, uuid)
  from public, anon, service_role;
grant execute on function public.get_campaign_production_closeout(uuid, uuid)
  to authenticated;

-- Permit attention-derived Task correlation for the new completion condition.
create or replace function public.command_center_attention_family_from_key(
  p_org_id uuid, p_subject_type text, p_subject_id uuid, p_attention_key text
)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare v_condition text; v_candidate_key text;
begin
  foreach v_condition in array array[
    'sales_inventory_overdue','sales_inventory_due_today','placement_confirmation_required',
    'artwork_request_overdue','artwork_request_due_today','artwork_submission_overdue',
    'artwork_submission_due_today','artwork_revision_overdue','artwork_revision_due_today',
    'artwork_uploaded_intake_waiting','artwork_review_required',
    'artwork_print_release_required','artwork_evidence_conflict',
    'financial_requirement_missing','financial_receipt_clearance_required',
    'financial_receipt_allocation_required','financial_payment_unsatisfied',
    'financial_evidence_conflict','financial_resolve','campaign_production_blocked',
    'campaign_release_required','production_package_required','printer_submission_required',
    'campaign_mailing_record_overdue','campaign_mailing_record_due_today',
    'campaign_mailing_record_upcoming','campaign_completion_required'
  ] loop
    v_candidate_key := 'oa1_' || pg_catalog.encode(extensions.digest(
      pg_catalog.convert_to(pg_catalog.jsonb_build_array(
        'oa1',p_org_id::text,v_condition,p_subject_type,p_subject_id::text
      )::text,'UTF8'),'sha256'),'hex');
    if v_candidate_key = p_attention_key then
      return public.command_center_condition_family(v_condition);
    end if;
  end loop;
  return null;
end
$$;

alter function public.command_center_attention_family_from_key(
  uuid, text, uuid, text
) owner to postgres;
revoke all on function public.command_center_attention_family_from_key(
  uuid, text, uuid, text
) from public, anon, authenticated, service_role;

alter function public.get_command_center_operational_attention(uuid, integer)
  rename to get_command_center_operational_attention_production_closeout_v1;
revoke all on function public.get_command_center_operational_attention_production_closeout_v1(
  uuid, integer
) from public, anon, authenticated, service_role;

create function public.get_command_center_operational_attention(
  p_org_id uuid, p_limit integer default 100
)
returns table(
  attention_key text, correlation_key text, navigation_key text,
  urgency_window text, condition_code text, kind text, severity text,
  queue_scope text, subject_type text, subject_id uuid, campaign_id uuid,
  display_title text, display_detail text, context_label text, due_on date,
  due_at timestamptz, days_until_due integer, action_code text, can_act boolean,
  has_active_task_handoff boolean, active_task_handoff_status text,
  active_task_handoff_title text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_actor record;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'OPERATIONAL_ATTENTION_INVALID';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  return query
  with stale_sent as materialized (
    select campaign.id
    from public.campaigns as campaign
    where campaign.organization_id = p_org_id and campaign.status = 'sent_to_printer'
      and not exists (
        select 1 from public.campaign_production_releases as release
        join public.campaign_production_packages as package
          on package.organization_id = release.organization_id
          and package.campaign_id = release.campaign_id
          and package.campaign_production_release_id = release.id
        join public.campaign_printer_submissions as submission
          on submission.organization_id = package.organization_id
          and submission.campaign_id = package.campaign_id
          and submission.campaign_production_release_id = release.id
          and submission.campaign_production_package_id = package.id
        where release.organization_id = p_org_id and release.campaign_id = campaign.id
          and public.campaign_production_package_integrity_valid(
            p_org_id, campaign.id, release.id, package.id
          )
      )
  ), base as materialized (
    select attention.*
    from public.get_command_center_operational_attention_production_closeout_v1(
      p_org_id, 200
    ) as attention
    where not exists (select 1 from stale_sent where id = attention.campaign_id)
  ), additions as (
    select
      'oa1_' || pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
        pg_catalog.jsonb_build_array('oa1',p_org_id::text,
          'campaign_production_blocked','campaign',campaign.id::text)::text,
        'UTF8'),'sha256'),'hex') as attention_key,
      public.command_center_key(p_org_id,'condition',
        'campaign_production_blocked:campaign:' || campaign.id::text) as correlation_key,
      public.command_center_navigation_key(p_org_id,'campaign',campaign.id) as navigation_key,
      'immediate'::text as urgency_window,
      'campaign_production_blocked'::text as condition_code,
      'production'::text as kind, 'critical'::text as severity,
      'organization'::text as queue_scope, 'campaign'::text as subject_type,
      campaign.id as subject_id, campaign.id as campaign_id,
      'Production package needs review'::text as display_title,
      'The submitted production package no longer matches its verified source evidence.'::text as display_detail,
      public.command_center_safe_label(campaign.name) as context_label,
      null::date as due_on, null::timestamptz as due_at,
      null::integer as days_until_due, 'campaign_production_review'::text as action_code,
      false as can_act, false as has_active_task_handoff,
      null::text as active_task_handoff_status, null::text as active_task_handoff_title
    from public.campaigns as campaign join stale_sent on stale_sent.id = campaign.id
    where v_actor.actor_role in ('owner','administrator','designer')
    union all
    select
      'oa1_' || pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
        pg_catalog.jsonb_build_array('oa1',p_org_id::text,
          'campaign_completion_required','campaign',campaign.id::text)::text,
        'UTF8'),'sha256'),'hex'),
      public.command_center_key(p_org_id,'condition',
        'campaign_completion_required:campaign:' || campaign.id::text),
      public.command_center_navigation_key(p_org_id,'campaign',campaign.id),
      'immediate','campaign_completion_required','production','action_required',
      'organization','campaign',campaign.id,campaign.id,
      'Campaign closeout required',
      'Fulfillment evidence is recorded and the Campaign is ready for controlled completion.',
      public.command_center_safe_label(campaign.name),
      null::date,null::timestamptz,null::integer,
      'campaign_complete_closeout',true,false,null::text,null::text
    from public.campaigns as campaign
    where campaign.organization_id = p_org_id
      and campaign.status = 'mailed_or_published'
      and v_actor.actor_role in ('owner','administrator')
      and exists (select 1 from public.campaign_fulfillment_evidence as evidence
        where evidence.organization_id = p_org_id and evidence.campaign_id = campaign.id)
      and not exists (select 1 from public.campaign_closeout_completions as completion
        where completion.organization_id = p_org_id and completion.campaign_id = campaign.id)
  ), combined as (
    select * from base union all select * from additions
  )
  select combined.* from combined
  order by case when combined.severity='critical' then 1
    when combined.condition_code like '%_overdue' then 2
    when combined.condition_code like '%_due_today' then 3
    when combined.urgency_window='immediate' then 4 else 5 end,
    combined.due_on asc nulls last, combined.due_at asc nulls last,
    combined.attention_key collate pg_catalog."C"
  limit p_limit;
end
$$;

alter function public.get_command_center_operational_attention(uuid, integer)
  owner to postgres;
revoke all on function public.get_command_center_operational_attention(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_command_center_operational_attention(uuid, integer)
  to authenticated;

comment on table public.campaign_fulfillment_evidence is
  'Immutable evidence that the exact submitted production package was mailed or published.';
comment on table public.campaign_closeout_completions is
  'Immutable evidence for atomic operational completion after fulfillment.';
comment on function public.get_campaign_production_closeout(uuid, uuid) is
  'Selected-Organization safe production closeout projection with no evidence IDs, operation IDs, hashes, or Storage locators.';

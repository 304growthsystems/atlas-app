-- Production Handoff V1 keeps the accepted release/package/submission model
-- while hardening replay, first submission integrity, and operator readback.

-- Same-state application replay must re-enter the full preflight comparison.
-- Historical replay after progression/cancellation remains a no-download read.
alter function public.resolve_campaign_production_package_source(
  uuid, uuid, uuid, uuid
) rename to resolve_campaign_production_package_source_v1;

revoke all on function public.resolve_campaign_production_package_source_v1(
  uuid, uuid, uuid, uuid
) from public, anon, authenticated, service_role;

create function public.resolve_campaign_production_package_source(
  p_trusted_organization_id uuid,
  p_campaign_id uuid,
  p_operation_id uuid,
  p_trusted_actor_user_id uuid
)
returns table(
  replayed boolean,
  production_package_id uuid,
  created_at timestamptz,
  asset_count integer,
  total_asset_bytes bigint,
  manifest_sha256_checksum text,
  package_fingerprint_sha256_checksum text,
  manifest_json jsonb,
  source_json jsonb
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result record;
  v_campaign_status public.campaign_status;
  v_source jsonb;
begin
  select * into strict v_result
  from public.resolve_campaign_production_package_source_v1(
    p_trusted_organization_id,
    p_campaign_id,
    p_operation_id,
    p_trusted_actor_user_id
  );

  v_source := v_result.source_json;
  if v_result.replayed then
    select campaign.status into v_campaign_status
    from public.campaigns as campaign
    where campaign.organization_id = p_trusted_organization_id
      and campaign.id = p_campaign_id;
    if v_campaign_status = 'ready_for_print' then
      v_source := public.build_campaign_production_package_source(
        p_trusted_organization_id, p_campaign_id, true
      );
    end if;
  end if;

  return query select
    v_result.replayed,
    v_result.production_package_id,
    v_result.created_at,
    v_result.asset_count,
    v_result.total_asset_bytes,
    v_result.manifest_sha256_checksum,
    v_result.package_fingerprint_sha256_checksum,
    v_result.manifest_json,
    v_source;
end
$$;

alter function public.resolve_campaign_production_package_source(
  uuid, uuid, uuid, uuid
) owner to postgres;
revoke all on function public.resolve_campaign_production_package_source(
  uuid, uuid, uuid, uuid
) from public, anon, authenticated;
grant execute on function public.resolve_campaign_production_package_source(
  uuid, uuid, uuid, uuid
) to service_role;

create function public.campaign_production_package_replay_matches(
  p_package_id uuid,
  p_manifest_json jsonb,
  p_manifest_sha256_checksum text,
  p_package_fingerprint_sha256_checksum text,
  p_preflight_assets jsonb
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.campaign_production_packages as package
    where package.id = p_package_id
      and package.manifest_json = p_manifest_json
      and package.manifest_sha256_checksum = p_manifest_sha256_checksum
      and package.package_fingerprint_sha256_checksum
        = p_package_fingerprint_sha256_checksum
      and pg_catalog.jsonb_typeof(p_preflight_assets) = 'array'
      and pg_catalog.jsonb_array_length(p_preflight_assets) = package.asset_count
      and not exists (
        select 1
        from pg_catalog.jsonb_array_elements(p_preflight_assets)
          with ordinality as supplied(value, ordinal)
        full join (
          select
            child.*,
            asset.mime_type,
            asset.byte_size,
            pg_catalog.row_number() over (
              order by child.slot_sequence, child.asset_sequence
            ) as ordinal,
            package.manifest_json->'slots'->(child.slot_sequence - 1)
              ->>'advertiser_name' as advertiser_name
          from public.campaign_production_package_assets as child
          join public.artwork_assets as asset
            on asset.organization_id = child.organization_id
            and asset.id = child.source_artwork_asset_id
          where child.organization_id = package.organization_id
            and child.campaign_production_package_id = package.id
        ) as stored on stored.ordinal = supplied.ordinal
        where supplied.value is null
          or stored.id is null
          or supplied.value is distinct from pg_catalog.jsonb_build_object(
            'source_artwork_asset_id', stored.source_artwork_asset_id::text,
            'storage_object_id', stored.storage_object_id::text,
            'storage_object_version', stored.storage_object_version,
            'slot_sequence', stored.slot_sequence,
            'asset_sequence', stored.asset_sequence,
            'package_path', stored.package_path,
            'mime_type', stored.mime_type,
            'byte_size', stored.byte_size::text,
            'sha256_checksum', stored.sha256_checksum,
            'advertiser_name', stored.advertiser_name
          )
      )
  )
$$;

alter function public.campaign_production_package_replay_matches(
  uuid, jsonb, text, text, jsonb
) owner to postgres;
revoke all on function public.campaign_production_package_replay_matches(
  uuid, jsonb, text, text, jsonb
) from public, anon, authenticated, service_role;

alter function public.finalize_campaign_production_package(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) rename to finalize_campaign_production_package_v1;

revoke all on function public.finalize_campaign_production_package_v1(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) from public, anon, authenticated, service_role;

create function public.finalize_campaign_production_package(
  p_trusted_organization_id uuid,
  p_campaign_id uuid,
  p_operation_id uuid,
  p_trusted_actor_user_id uuid,
  p_manifest_json jsonb,
  p_manifest_sha256_checksum text,
  p_package_fingerprint_sha256_checksum text,
  p_preflight_assets jsonb
)
returns table(
  campaign_id uuid,
  production_package_id uuid,
  created_at timestamptz,
  asset_count integer,
  total_asset_bytes bigint,
  manifest_sha256_checksum text,
  package_fingerprint_sha256_checksum text,
  replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.campaign_production_packages;
begin
  if p_trusted_organization_id is null or p_campaign_id is null
    or p_operation_id is null or p_trusted_actor_user_id is null
  then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'campaign_production_package_operation:'
        || p_trusted_organization_id::text || ':' || p_operation_id::text,
      0
    )
  );

  select package.* into v_existing
  from public.campaign_production_packages as package
  where package.organization_id = p_trusted_organization_id
    and package.operation_id = p_operation_id;

  if found and not public.campaign_production_package_replay_matches(
    v_existing.id,
    p_manifest_json,
    p_manifest_sha256_checksum,
    p_package_fingerprint_sha256_checksum,
    p_preflight_assets
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT';
  end if;

  return query
  select *
  from public.finalize_campaign_production_package_v1(
    p_trusted_organization_id,
    p_campaign_id,
    p_operation_id,
    p_trusted_actor_user_id,
    p_manifest_json,
    p_manifest_sha256_checksum,
    p_package_fingerprint_sha256_checksum,
    p_preflight_assets
  );
end
$$;

alter function public.finalize_campaign_production_package(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) owner to postgres;
revoke all on function public.finalize_campaign_production_package(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) from public, anon, authenticated;
grant execute on function public.finalize_campaign_production_package(
  uuid, uuid, uuid, uuid, jsonb, text, text, jsonb
) to service_role;

create function public.campaign_production_package_integrity_valid(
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

  select
    pg_catalog.count(*),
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
      or (case
        when (object.metadata->>'size') ~ '^[0-9]+$'
          and pg_catalog.char_length(object.metadata->>'size') <= 19
        then (object.metadata->>'size')::numeric <> asset.byte_size::numeric
        else true
      end)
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
          and placement.status = 'confirmed'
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

  if v_child_count <> v_package.asset_count
    or v_total_bytes <> v_package.total_asset_bytes::numeric
    or v_invalid_count <> 0
  then
    return false;
  end if;

  return true;
end
$$;

alter function public.campaign_production_package_integrity_valid(
  uuid, uuid, uuid, uuid
) owner to postgres;
revoke all on function public.campaign_production_package_integrity_valid(
  uuid, uuid, uuid, uuid
) from public, anon, authenticated, service_role;

-- A package whose immutable source evidence has drifted is a blocker, not an
-- actionable printer handoff. Preserve the accepted Command Center schema and
-- ordering while replacing only that unsafe derived row.
alter function public.get_command_center_operational_attention(
  uuid, integer
) rename to get_command_center_operational_attention_v1;

revoke all on function public.get_command_center_operational_attention_v1(
  uuid, integer
) from public, anon, authenticated, service_role;

create function public.get_command_center_operational_attention(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  attention_key text,
  correlation_key text,
  navigation_key text,
  urgency_window text,
  condition_code text,
  kind text,
  severity text,
  queue_scope text,
  subject_type text,
  subject_id uuid,
  campaign_id uuid,
  display_title text,
  display_detail text,
  context_label text,
  due_on date,
  due_at timestamptz,
  days_until_due integer,
  action_code text,
  can_act boolean,
  has_active_task_handoff boolean,
  active_task_handoff_status text,
  active_task_handoff_title text
)
language sql
stable
security definer
set search_path = ''
as $$
  with derived as materialized (
    select
      attention.*,
      attention.condition_code = 'printer_submission_required'
        and not exists (
          select 1
          from public.campaign_production_releases as release
          join public.campaign_production_packages as package
            on package.organization_id = release.organization_id
            and package.campaign_id = release.campaign_id
            and package.campaign_production_release_id = release.id
          where release.organization_id = p_org_id
            and release.campaign_id = attention.campaign_id
            and release.source_status = 'proofing'
            and release.target_status = 'ready_for_print'
            and public.campaign_production_package_integrity_valid(
              p_org_id, attention.campaign_id, release.id, package.id
            )
        ) as package_stale
    from public.get_command_center_operational_attention_v1(
      p_org_id, p_limit
    ) as attention
  ), projected as (
    select
      case when row.package_stale then
        'oa1_' || pg_catalog.encode(
          extensions.digest(
            pg_catalog.convert_to(
              pg_catalog.jsonb_build_array(
                'oa1', p_org_id::text, 'campaign_production_blocked',
                row.subject_type, row.subject_id::text
              )::text,
              'UTF8'
            ),
            'sha256'
          ),
          'hex'
        )
      else row.attention_key end as attention_key,
      case when row.package_stale then public.command_center_key(
        p_org_id,
        'condition',
        'campaign_production_blocked:' || row.subject_type || ':'
          || row.subject_id::text
      ) else row.correlation_key end as correlation_key,
      row.navigation_key,
      row.urgency_window,
      case when row.package_stale then 'campaign_production_blocked'
        else row.condition_code end as condition_code,
      row.kind,
      case when row.package_stale then 'critical'
        else row.severity end as severity,
      row.queue_scope,
      row.subject_type,
      row.subject_id,
      row.campaign_id,
      case when row.package_stale then 'Production package needs review'
        else row.display_title end as display_title,
      case when row.package_stale then
        'The production package no longer matches its verified source evidence.'
        else row.display_detail end as display_detail,
      row.context_label,
      case when row.package_stale then null::date else row.due_on end as due_on,
      case when row.package_stale then null::timestamptz else row.due_at end
        as due_at,
      case when row.package_stale then null::integer else row.days_until_due end
        as days_until_due,
      case when row.package_stale then 'campaign_production_review'
        else row.action_code end as action_code,
      case when row.package_stale then false else row.can_act end as can_act,
      case when row.package_stale then false
        else row.has_active_task_handoff end as has_active_task_handoff,
      case when row.package_stale then null::text
        else row.active_task_handoff_status end as active_task_handoff_status,
      case when row.package_stale then null::text
        else row.active_task_handoff_title end as active_task_handoff_title
    from derived as row
  )
  select * from projected as row
  order by
    case
      when row.severity = 'critical' then 1
      when row.condition_code like '%_overdue' then 2
      when row.condition_code like '%_due_today' then 3
      when row.urgency_window = 'immediate' then 4
      else 5
    end,
    row.due_on asc nulls last,
    row.due_at asc nulls last,
    row.attention_key collate pg_catalog."C"
  limit p_limit
$$;

alter function public.get_command_center_operational_attention(
  uuid, integer
) owner to postgres;
revoke all on function public.get_command_center_operational_attention(
  uuid, integer
) from public, anon, authenticated, service_role;
grant execute on function public.get_command_center_operational_attention(
  uuid, integer
) to authenticated;

comment on function public.get_command_center_operational_attention(
  uuid, integer
) is 'Accepted Command Center attention contract with stale production packages projected as non-actionable production-review blockers.';

create function public.require_campaign_printer_submission_package_integrity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform 1
  from storage.objects as object
  where exists (
    select 1
    from public.campaign_production_package_assets as child
    join public.artwork_assets as asset
      on asset.organization_id = child.organization_id
      and asset.id = child.source_artwork_asset_id
    where child.organization_id = new.organization_id
      and child.campaign_production_package_id
        = new.campaign_production_package_id
      and object.bucket_id = asset.storage_bucket
      and object.name = asset.storage_object_path
  )
  order by object.id
  for share of object;

  if not public.campaign_production_package_integrity_valid(
    new.organization_id,
    new.campaign_id,
    new.campaign_production_release_id,
    new.campaign_production_package_id
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE';
  end if;
  return new;
end
$$;

alter function public.require_campaign_printer_submission_package_integrity()
  owner to postgres;
revoke all on function public.require_campaign_printer_submission_package_integrity()
  from public, anon, authenticated, service_role;

create trigger campaign_printer_submissions_require_package_integrity
before insert on public.campaign_printer_submissions
for each row execute function
  public.require_campaign_printer_submission_package_integrity();

-- Replace the browser projection with a hash-free package and immutable
-- submission readback. Full manifest integrity remains service-only below.
drop function public.get_campaign_production_package(uuid, uuid);

create function public.get_campaign_production_package(
  p_org_id uuid,
  p_campaign_id uuid
)
returns table(
  campaign_id uuid,
  campaign_status public.campaign_status,
  package_present boolean,
  created_at timestamptz,
  manifest_version text,
  package_contents_json jsonb,
  asset_count integer,
  total_asset_bytes bigint,
  package_integrity_verified boolean,
  submission_present boolean,
  submitted_at timestamptz,
  submission_method text,
  printer_name text,
  external_reference text,
  submitted_by_display_name text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_membership_count integer;
  v_actor_role public.organization_role;
  v_campaign public.campaigns;
  v_release public.campaign_production_releases;
  v_package public.campaign_production_packages;
  v_submission public.campaign_printer_submissions;
  v_package_count integer;
  v_submission_count integer;
  v_contents jsonb;
  v_submitter_label text;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null or p_campaign_id is null then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;

  perform 1 from public.profiles as profile
  where profile.id = v_actor_user_id for share;

  select pg_catalog.count(*), pg_catalog.min(membership.role::text)::public.organization_role
  into v_actor_membership_count, v_actor_role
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
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;
  if v_actor_role not in ('owner', 'administrator', 'designer') then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED';
  end if;

  select campaign.* into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'CAMPAIGN_NOT_FOUND';
  end if;
  if v_campaign.status not in (
    'ready_for_print', 'sent_to_printer', 'mailed_or_published', 'completed'
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE';
  end if;

  select pg_catalog.count(*) into v_package_count
  from public.campaign_production_packages as package
  join public.campaign_production_releases as release
    on release.organization_id = package.organization_id
    and release.campaign_id = package.campaign_id
    and release.id = package.campaign_production_release_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print'
  where package.organization_id = p_org_id
    and package.campaign_id = p_campaign_id;

  if v_package_count = 0 then
    if v_campaign.status <> 'ready_for_print' then
      raise exception using errcode = '55000',
        message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
    end if;
    return query select v_campaign.id, v_campaign.status, false,
      null::timestamptz, null::text, null::jsonb, null::integer, null::bigint,
      null::boolean, false, null::timestamptz, null::text, null::text,
      null::text, null::text;
    return;
  elsif v_package_count <> 1 then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE';
  end if;

  select package.* into strict v_package
  from public.campaign_production_packages as package
  join public.campaign_production_releases as release
    on release.organization_id = package.organization_id
    and release.campaign_id = package.campaign_id
    and release.id = package.campaign_production_release_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print'
  where package.organization_id = p_org_id
    and package.campaign_id = p_campaign_id;

  select release.* into strict v_release
  from public.campaign_production_releases as release
  where release.organization_id = p_org_id
    and release.campaign_id = p_campaign_id
    and release.id = v_package.campaign_production_release_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print';

  select pg_catalog.jsonb_build_object(
    'campaign', v_package.manifest_json->'campaign',
    'production', v_package.manifest_json->'production',
    'release', v_package.manifest_json->'release',
    'slots', coalesce((
      select pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'sequence', slot.value->'sequence',
          'label', slot.value->'label',
          'section', slot.value->'section',
          'advertiser_name', slot.value->'advertiser_name',
          'artwork', coalesce((
            select pg_catalog.jsonb_agg(asset.value - 'sha256' order by asset.ordinal)
            from pg_catalog.jsonb_array_elements(slot.value->'artwork')
              with ordinality as asset(value, ordinal)
          ), '[]'::jsonb)
        ) order by slot.ordinal
      )
      from pg_catalog.jsonb_array_elements(v_package.manifest_json->'slots')
        with ordinality as slot(value, ordinal)
    ), '[]'::jsonb)
  ) into v_contents;

  select pg_catalog.count(*) into v_submission_count
  from public.campaign_printer_submissions as submission
  where submission.organization_id = p_org_id
    and submission.campaign_id = p_campaign_id
    and submission.campaign_production_release_id = v_release.id
    and submission.campaign_production_package_id = v_package.id;

  if v_campaign.status = 'ready_for_print' and v_submission_count <> 0
    or v_campaign.status in ('sent_to_printer', 'mailed_or_published', 'completed')
      and v_submission_count <> 1
  then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_INVARIANT_FAILURE';
  end if;

  if v_submission_count = 1 then
    select submission.* into strict v_submission
    from public.campaign_printer_submissions as submission
    where submission.organization_id = p_org_id
      and submission.campaign_id = p_campaign_id
      and submission.campaign_production_release_id = v_release.id
      and submission.campaign_production_package_id = v_package.id;
    select coalesce(
      public.command_center_safe_label(profile.display_name),
      'Team member'
    ) into v_submitter_label
    from public.organization_memberships as membership
    join public.profiles as profile on profile.id = membership.user_id
    where membership.organization_id = p_org_id
      and membership.id = v_submission.submitting_membership_id;
    v_submitter_label := coalesce(v_submitter_label, 'Team member');
  end if;

  return query select
    v_campaign.id,
    v_campaign.status,
    true,
    v_package.created_at,
    v_package.manifest_version,
    v_contents,
    v_package.asset_count,
    v_package.total_asset_bytes,
    public.campaign_production_package_integrity_valid(
      p_org_id, p_campaign_id, v_release.id, v_package.id
    ),
    v_submission_count = 1,
    case when v_submission_count = 1 then v_submission.submitted_at else null end,
    case when v_submission_count = 1 then v_submission.submission_method else null end,
    case when v_submission_count = 1 then v_submission.printer_name else null end,
    case when v_submission_count = 1 then v_submission.external_reference else null end,
    case when v_submission_count = 1 then v_submitter_label else null end;
end
$$;

alter function public.get_campaign_production_package(uuid, uuid)
  owner to postgres;
revoke all on function public.get_campaign_production_package(uuid, uuid)
  from public, anon, service_role;
grant execute on function public.get_campaign_production_package(uuid, uuid)
  to authenticated;

create function public.resolve_campaign_production_package_manifest_access(
  p_org_id uuid,
  p_campaign_id uuid,
  p_actor_user_id uuid
)
returns table(
  manifest_json jsonb,
  manifest_sha256_checksum text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_membership_count integer;
  v_role public.organization_role;
  v_campaign public.campaigns;
  v_release public.campaign_production_releases;
  v_package public.campaign_production_packages;
begin
  if p_org_id is null or p_campaign_id is null or p_actor_user_id is null then
    raise exception using errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;
  perform 1 from public.profiles as profile
  where profile.id = p_actor_user_id for share;
  select pg_catalog.count(*),
    pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id
    and membership.user_id = p_actor_user_id
    and membership.status = 'active';
  if v_membership_count <> 1 then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID';
  end if;
  if v_role not in ('owner', 'administrator', 'designer') then
    raise exception using errcode = '42501',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED';
  end if;

  select campaign.* into v_campaign
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id
    and campaign.status in (
      'ready_for_print', 'sent_to_printer', 'mailed_or_published', 'completed'
    );
  if not found then
    raise exception using errcode = 'P0002', message = 'CAMPAIGN_NOT_FOUND';
  end if;
  select release.* into v_release
  from public.campaign_production_releases as release
  where release.organization_id = p_org_id
    and release.campaign_id = p_campaign_id
    and release.source_status = 'proofing'
    and release.target_status = 'ready_for_print';
  if not found then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED';
  end if;
  select package.* into v_package
  from public.campaign_production_packages as package
  where package.organization_id = p_org_id
    and package.campaign_id = p_campaign_id
    and package.campaign_production_release_id = v_release.id;
  if not found then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED';
  end if;
  if not public.campaign_production_package_integrity_valid(
    p_org_id, p_campaign_id, v_release.id, v_package.id
  ) then
    raise exception using errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_STALE';
  end if;
  return query select v_package.manifest_json,
    v_package.manifest_sha256_checksum;
end
$$;

alter function public.resolve_campaign_production_package_manifest_access(
  uuid, uuid, uuid
) owner to postgres;
revoke all on function public.resolve_campaign_production_package_manifest_access(
  uuid, uuid, uuid
) from public, anon, authenticated;
grant execute on function public.resolve_campaign_production_package_manifest_access(
  uuid, uuid, uuid
) to service_role;

comment on function public.get_campaign_production_package(uuid, uuid) is
  'Selected-Organization, role-safe production handoff projection. Omits evidence IDs, hashes, operation IDs, and Storage locators while projecting immutable submission evidence.';
comment on function public.resolve_campaign_production_package_manifest_access(
  uuid, uuid, uuid
) is 'Service-only full-manifest resolver with current actor, selected-Organization, package, and Storage evidence verification.';

-- Extend the accepted Campaign detail projection with one non-financial
-- workflow status so operators can identify which Placement still needs
-- Artwork work before the aggregate authoritative release check can pass.
create or replace function public.get_campaign_sale_detail(
  p_org_id uuid,
  p_campaign_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_result jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_campaign_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;

  select pg_catalog.jsonb_build_object(
    'campaign', pg_catalog.jsonb_build_object(
      'id', campaign.id,
      'name', campaign.name,
      'territory', campaign.territory,
      'status', campaign.status,
      'product_type', campaign.product_type,
      'publication_date', campaign.publication_date,
      'mailing_quantity', campaign.mailing_quantity,
      'configured_slot_count', campaign.configured_slot_count,
      'standard_slot_price_cents', case
        when v_actor.actor_role = 'designer' then null
        else campaign.standard_slot_price_cents end,
      'estimated_printing_cost_cents', case
        when v_actor.actor_role = 'designer' then null
        else campaign.estimated_printing_cost_cents end,
      'estimated_postage_cost_cents', case
        when v_actor.actor_role = 'designer' then null
        else campaign.estimated_postage_cost_cents end,
      'category_exclusivity_enabled', campaign.category_exclusivity_enabled,
      'sales_deadline', campaign.sales_deadline,
      'artwork_deadline', campaign.artwork_deadline,
      'proof_deadline', campaign.proof_deadline,
      'print_deadline', campaign.print_deadline,
      'currency', campaign.currency
    ),
    'slots', coalesce((
      select pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', slot.id,
          'identifier', slot.identifier,
          'side_or_section', slot.side_or_section,
          'status', slot.status,
          'standard_price_cents', case
            when v_actor.actor_role = 'designer' then null
            else slot.standard_price_cents end
        ) order by slot.identifier, slot.id
      )
      from public.campaign_slots as slot
      where slot.organization_id = p_org_id
        and slot.campaign_id = campaign.id
    ), '[]'::jsonb),
    'placements', coalesce((
      select pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', placement.id,
          'campaign_slot_id', placement.campaign_slot_id,
          'sale_price_cents', case
            when v_actor.actor_role = 'designer' then null
            else placement.sale_price_cents end,
          'status', placement.status,
          'artwork_status', placement.artwork_status,
          'advertiser_name', advertiser.name,
          'opportunity_stage', opportunity.stage,
          'confirmation_state', case
            when v_actor.actor_role not in (
              'owner', 'administrator', 'sales_manager', 'salesperson'
            ) then null
            when v_actor.actor_role = 'salesperson'
              and v_actor.actor_membership_id not in (
                placement.assigned_membership_id,
                opportunity.assigned_membership_id
              ) then 'not_authorized'
            when placement.status = 'confirmed'
              and slot.status = 'sold'
              and opportunity.stage = 'won' then 'confirmed'
            when placement.status <> 'reserved'
              or slot.status <> 'reserved'
              or opportunity.stage <> 'reserved'
              or campaign.status not in (
                'selling', 'artwork_collection', 'proofing'
              ) then 'state_changed'
            when financial.payment_requirement_id is null then 'payment_required'
            when financial.evidence_conflict_detected then 'financial_review'
            when not financial.requirement_satisfied then 'payment_required'
            else 'eligible'
          end
        ) order by slot.identifier, placement.id
      )
      from public.placements as placement
      join public.campaign_slots as slot
        on slot.organization_id = placement.organization_id
        and slot.campaign_id = placement.campaign_id
        and slot.id = placement.campaign_slot_id
      join public.advertisers as advertiser
        on advertiser.organization_id = placement.organization_id
        and advertiser.id = placement.advertiser_id
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      left join lateral public.calculate_placement_financial_clearance(
        p_org_id,
        placement.id
      ) as financial on true
      where placement.organization_id = p_org_id
        and placement.campaign_id = campaign.id
        and placement.status in ('held', 'reserved', 'confirmed')
        and (
          v_actor.actor_role in (
            'owner', 'administrator', 'sales_manager', 'designer', 'finance'
          )
          or (
            v_actor.actor_role = 'salesperson'
            and v_actor.actor_membership_id in (
              placement.assigned_membership_id,
              opportunity.assigned_membership_id
            )
          )
        )
    ), '[]'::jsonb)
  ) into v_result
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id;

  return v_result;
end
$$;

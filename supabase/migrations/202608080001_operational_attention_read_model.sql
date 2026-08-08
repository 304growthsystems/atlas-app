-- Phase F1 derives operational attention from authoritative state on every
-- read. No alert, notification, task, or persisted derived-warning rows are
-- introduced by this migration.

-- These two partial indexes make the first two materialized bounds physical:
-- terminal Campaign/Placement history is not scanned to discover active work.
create index operational_attention_active_campaigns_idx
  on public.campaigns(organization_id, status, id)
  include (
    name,
    sales_deadline,
    artwork_deadline,
    publication_date
  )
  where status not in ('completed', 'canceled');

comment on index public.operational_attention_active_campaigns_idx is
  'Bounds operational-attention reads to nonterminal Campaigns in the selected Organization; included deadline columns support the three F1 Campaign date conditions.';

create index operational_attention_active_placements_idx
  on public.placements(organization_id, campaign_id, id)
  include (
    campaign_slot_id,
    advertiser_id,
    opportunity_id,
    assigned_membership_id,
    status,
    artwork_status,
    sale_price_cents,
    currency
  )
  where status not in ('completed', 'canceled');

comment on index public.operational_attention_active_placements_idx is
  'Supports the active-Campaign-to-nonterminal-Placement bound used by operational attention without scanning completed or canceled Placement history.';

create function public.get_operational_attention(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  attention_key text,
  condition_code text,
  kind text,
  severity text,
  queue_scope text,
  subject_type text,
  subject_id uuid,
  campaign_id uuid,
  display_title text,
  display_detail text,
  due_on date,
  due_at timestamptz,
  days_until_due integer,
  action_code text,
  can_act boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_membership_id uuid;
  v_actor_role public.organization_role;
  v_actor_membership_count integer;
  v_organization_timezone text;
  v_timezone_valid boolean := false;
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
  v_organization_today date;
  v_system_subject_hash text;
  v_system_subject_id uuid;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023',
      message = 'OPERATIONAL_ATTENTION_INVALID';
  end if;

  select
    pg_catalog.count(*),
    pg_catalog.min(membership.id::text)::uuid,
    pg_catalog.min(membership.role::text)::public.organization_role,
    pg_catalog.min(organization.timezone)
  into
    v_actor_membership_count,
    v_actor_membership_id,
    v_actor_role,
    v_organization_timezone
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

  if v_actor_membership_count <> 1
    or v_actor_role not in (
      'owner',
      'administrator',
      'finance',
      'sales_manager',
      'designer',
      'salesperson'
    )
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select exists (
    select 1
    from pg_catalog.pg_timezone_names as timezone_name
    where timezone_name.name = v_organization_timezone
  )
  into v_timezone_valid;

  if v_timezone_valid then
    -- This is the sole organization-business-date calculation in the read.
    v_organization_today :=
      (v_statement_at at time zone v_organization_timezone)::date;
  end if;

  v_system_subject_hash := pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'oa1-system-subject',
          p_org_id::text
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  );
  v_system_subject_id := (
    pg_catalog.substring(v_system_subject_hash, 1, 8) || '-'
    || pg_catalog.substring(v_system_subject_hash, 9, 4) || '-'
    || pg_catalog.substring(v_system_subject_hash, 13, 4) || '-'
    || pg_catalog.substring(v_system_subject_hash, 17, 4) || '-'
    || pg_catalog.substring(v_system_subject_hash, 21, 12)
  )::uuid;

  return query
  with
  active_campaigns as materialized (
    select
      campaign.id,
      campaign.name,
      campaign.status,
      campaign.sales_deadline,
      campaign.artwork_deadline,
      campaign.publication_date
    from public.campaigns as campaign
    where campaign.organization_id = p_org_id
      and campaign.status not in ('completed', 'canceled')
  ),
  active_placements as materialized (
    select
      placement.id,
      placement.campaign_id,
      placement.campaign_slot_id,
      placement.advertiser_id,
      placement.opportunity_id,
      placement.assigned_membership_id,
      placement.status,
      placement.artwork_status,
      placement.sale_price_cents,
      placement.currency,
      campaign.status as campaign_status,
      campaign.artwork_deadline,
      opportunity.assigned_membership_id
        as opportunity_assigned_membership_id,
      opportunity.stage as opportunity_stage
    from public.placements as placement
    join active_campaigns as campaign
      on campaign.id = placement.campaign_id
    join public.opportunities as opportunity
      on opportunity.organization_id = p_org_id
      and opportunity.id = placement.opportunity_id
    where placement.organization_id = p_org_id
      and placement.status not in ('completed', 'canceled')
  ),
  financial_facts as materialized (
    select
      placement.*,
      requirement.requirement_count,
      clearance.payment_requirement_id,
      clearance.required_amount_cents,
      clearance.requirement_satisfied,
      clearance.evidence_conflict_detected,
      exists (
        select 1
        from public.payment_receipts as receipt
        where receipt.organization_id = p_org_id
          and receipt.advertiser_id = placement.advertiser_id
          and receipt.currency = placement.currency
          and receipt.received_at <= v_statement_at
          and not exists (
            select 1
            from public.payment_receipt_clearances as receipt_clearance
            where receipt_clearance.organization_id = p_org_id
              and receipt_clearance.receipt_id = receipt.id
          )
          and (
            exists (
              select 1
              from public.payment_allocations as allocation
              where allocation.organization_id = p_org_id
                and allocation.receipt_id = receipt.id
                and allocation.placement_id = placement.id
            )
            or receipt.gross_amount_cents::numeric > (
              select coalesce(
                pg_catalog.sum(allocation.allocated_amount_cents::numeric),
                0
              )
              from public.payment_allocations as allocation
              where allocation.organization_id = p_org_id
                and allocation.receipt_id = receipt.id
            )
          )
      ) as has_uncleared_relevant_receipt,
      exists (
        select 1
        from public.payment_receipts as receipt
        join public.payment_receipt_clearances as receipt_clearance
          on receipt_clearance.organization_id = receipt.organization_id
          and receipt_clearance.receipt_id = receipt.id
        where receipt.organization_id = p_org_id
          and receipt.advertiser_id = placement.advertiser_id
          and receipt.currency = placement.currency
          and receipt_clearance.cleared_at <= v_statement_at
          and receipt.gross_amount_cents::numeric > (
            select coalesce(
              pg_catalog.sum(allocation.allocated_amount_cents::numeric),
              0
            )
            from public.payment_allocations as allocation
            where allocation.organization_id = p_org_id
              and allocation.receipt_id = receipt.id
          )
      ) as has_cleared_allocatable_receipt
    from active_placements as placement
    cross join lateral (
      select pg_catalog.count(*) as requirement_count
      from public.placement_payment_requirements as payment_requirement
      where payment_requirement.organization_id = p_org_id
        and payment_requirement.placement_id = placement.id
    ) as requirement
    cross join lateral public.calculate_placement_financial_clearance(
      p_org_id,
      placement.id
    ) as clearance
    where placement.status in ('reserved', 'confirmed')
  ),
  artwork_facts as materialized (
    select
      placement.*,
      package.id as artwork_package_id,
      package.due_at,
      package.required_asset_count,
      package.current_version_id,
      exists (
        select 1
        from public.artwork_asset_intakes as intake
        where intake.organization_id = p_org_id
          and intake.placement_id = placement.id
          and intake.artwork_package_id = package.id
          and intake.status = 'uploaded'
      ) as uploaded_intake_waiting,
      exists (
        select 1
        from public.artwork_review_decisions as decision
        where decision.organization_id = p_org_id
          and decision.placement_id = placement.id
          and decision.artwork_package_id = package.id
          and decision.artwork_version_id = package.current_version_id
      ) as current_version_reviewed,
      exists (
        select 1
        from public.artwork_review_decisions as decision
        where decision.organization_id = p_org_id
          and decision.placement_id = placement.id
          and decision.artwork_package_id = package.id
          and decision.artwork_version_id = package.current_version_id
          and decision.decision = 'approve'
      ) as current_version_approved,
      exists (
        select 1
        from public.artwork_print_ready_releases as print_release
        where print_release.organization_id = p_org_id
          and print_release.placement_id = placement.id
      ) as print_release_present,
      (
        (
          placement.artwork_status = 'not_requested'
          and package.id is not null
        )
        or (
          placement.artwork_status <> 'not_requested'
          and package.id is null
        )
        or (
          placement.artwork_status in ('received', 'approved', 'print_ready')
          and package.current_version_id is null
        )
        or (
          package.current_version_id is not null
          and not exists (
            select 1
            from public.artwork_versions as version
            where version.organization_id = p_org_id
              and version.artwork_package_id = package.id
              and version.id = package.current_version_id
          )
        )
        or (
          placement.artwork_status in ('received', 'approved', 'print_ready')
          and (
            select pg_catalog.count(*)
            from public.artwork_assets as asset
            where asset.organization_id = p_org_id
              and asset.artwork_version_id = package.current_version_id
          ) < package.required_asset_count
        )
        or (
          placement.artwork_status = 'approved'
          and not exists (
            select 1
            from public.artwork_review_decisions as decision
            where decision.organization_id = p_org_id
              and decision.placement_id = placement.id
              and decision.artwork_package_id = package.id
              and decision.artwork_version_id = package.current_version_id
              and decision.decision = 'approve'
          )
        )
        or (
          placement.artwork_status = 'print_ready'
          and not exists (
            select 1
            from public.artwork_print_ready_releases as print_release
            where print_release.organization_id = p_org_id
              and print_release.placement_id = placement.id
              and print_release.artwork_package_id = package.id
              and print_release.artwork_version_id = package.current_version_id
          )
        )
        or (
          placement.artwork_status <> 'print_ready'
          and exists (
            select 1
            from public.artwork_print_ready_releases as print_release
            where print_release.organization_id = p_org_id
              and print_release.placement_id = placement.id
          )
        )
        or (
          placement.artwork_status in ('received', 'approved', 'print_ready')
          and exists (
            select 1
            from public.artwork_assets as asset
            left join storage.objects as object
              on object.bucket_id = asset.storage_bucket
              and object.name = asset.storage_object_path
            where asset.organization_id = p_org_id
              and asset.artwork_version_id = package.current_version_id
              and (
                object.id is null
                or object.metadata is null
                or pg_catalog.jsonb_typeof(object.metadata) <> 'object'
                or not (object.metadata ?& array['size', 'mimetype'])
                or (object.metadata->>'size') !~ '^[0-9]+$'
                or pg_catalog.length(object.metadata->>'size') > 19
                or pg_catalog.lower(
                  pg_catalog.btrim(object.metadata->>'mimetype')
                ) <> asset.mime_type
                or case
                  when pg_catalog.length(object.metadata->>'size') <= 19
                    and (object.metadata->>'size') ~ '^[0-9]+$'
                  then (object.metadata->>'size')::numeric
                    <> asset.byte_size::numeric
                  else true
                end
              )
          )
        )
      ) as evidence_conflict
    from active_placements as placement
    left join public.artwork_packages as package
      on package.organization_id = p_org_id
      and package.placement_id = placement.id
    where placement.campaign_status in (
      'selling', 'artwork_collection', 'proofing'
    )
  ),
  proofing_readiness as materialized (
    select readiness.*
    from active_campaigns as campaign
    cross join lateral public.calculate_campaign_production_readiness(
      p_org_id,
      campaign.id
    ) as readiness
    where campaign.status = 'proofing'
  ),
  candidate_rows as (
    -- Invalid timezone is visible only to the two supervisory configuration
    -- roles. Other rows that depend on organization business dates are gated.
    select
      'organization_timezone_invalid'::text as condition_code,
      'system'::text as kind,
      'critical'::text as severity,
      'organization'::text as queue_scope,
      'organization_configuration'::text as subject_type,
      v_system_subject_id as subject_id,
      null::uuid as campaign_id,
      'Organization timezone needs review'::text as display_title,
      'Operational deadlines cannot be evaluated until the organization timezone is corrected.'::text
        as display_detail,
      null::date as due_on,
      null::timestamptz as due_at,
      null::integer as days_until_due,
      'system_investigate'::text as action_code,
      true as can_act,
      1::integer as sort_class,
      null::timestamptz as sort_due
    where not v_timezone_valid
      and v_actor_role in ('owner', 'administrator')

    union all

    select
      case
        when campaign.sales_deadline < v_organization_today
          then 'sales_inventory_overdue'
        else 'sales_inventory_due_today'
      end,
      'sales',
      'action_required',
      'organization',
      'campaign',
      campaign.id,
      campaign.id,
      case
        when campaign.sales_deadline < v_organization_today
          then 'Sales inventory is overdue'
        else 'Sales inventory is due today'
      end,
      'Actionable commercial inventory remains available for this campaign.',
      campaign.sales_deadline,
      null::timestamptz,
      campaign.sales_deadline - v_organization_today,
      'campaign_fill_inventory',
      true,
      case when campaign.sales_deadline < v_organization_today
        then 2 else 3 end,
      campaign.sales_deadline::timestamp
        at time zone v_organization_timezone
    from active_campaigns as campaign
    where v_timezone_valid
      and v_actor_role in ('owner', 'administrator', 'sales_manager')
      and campaign.status = 'selling'
      and campaign.sales_deadline <= v_organization_today
      and exists (
        select 1
        from public.campaign_slots as slot
        where slot.organization_id = p_org_id
          and slot.campaign_id = campaign.id
          and slot.status = 'available'
      )

    union all

    select
      'placement_confirmation_required',
      'sales',
      'action_required',
      case when v_actor_role = 'salesperson'
        then 'personal' else 'organization' end,
      'placement',
      financial.id,
      financial.campaign_id,
      'Placement confirmation required',
      'Payment requirements are satisfied and this reservation is ready for controlled confirmation.',
      null::date,
      null::timestamptz,
      null::integer,
      'placement_confirm',
      true,
      4,
      null::timestamptz
    from financial_facts as financial
    join public.campaign_slots as slot
      on slot.organization_id = p_org_id
      and slot.campaign_id = financial.campaign_id
      and slot.id = financial.campaign_slot_id
    where v_actor_role in (
        'owner', 'administrator', 'sales_manager', 'salesperson'
      )
      and (
        v_actor_role <> 'salesperson'
        or v_actor_membership_id in (
          financial.assigned_membership_id,
          financial.opportunity_assigned_membership_id
        )
      )
      and financial.status = 'reserved'
      and financial.campaign_status in (
        'selling', 'artwork_collection', 'proofing'
      )
      and financial.opportunity_stage = 'reserved'
      and slot.status = 'reserved'
      and financial.requirement_count = 1
      and financial.payment_requirement_id is not null
      and financial.required_amount_cents = financial.sale_price_cents
      and financial.requirement_satisfied
      and not financial.evidence_conflict_detected
      and not exists (
        select 1
        from public.placement_confirmations as confirmation
        where confirmation.organization_id = p_org_id
          and confirmation.placement_id = financial.id
      )

    union all

    select
      case
        when artwork.artwork_deadline < v_organization_today
          then 'artwork_request_overdue'
        else 'artwork_request_due_today'
      end,
      'artwork',
      'action_required',
      case when v_actor_role = 'salesperson'
        then 'personal' else 'organization' end,
      'placement',
      artwork.id,
      artwork.campaign_id,
      case
        when artwork.artwork_deadline < v_organization_today
          then 'Artwork request is overdue'
        else 'Artwork request is due today'
      end,
      'Artwork must be requested for this active Placement.',
      artwork.artwork_deadline,
      null::timestamptz,
      artwork.artwork_deadline - v_organization_today,
      'artwork_request',
      true,
      case when artwork.artwork_deadline < v_organization_today
        then 2 else 3 end,
      artwork.artwork_deadline::timestamp
        at time zone v_organization_timezone
    from artwork_facts as artwork
    where v_timezone_valid
      and (
        v_actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
        or (
          v_actor_role = 'salesperson'
          and v_actor_membership_id in (
            artwork.assigned_membership_id,
            artwork.opportunity_assigned_membership_id
          )
        )
      )
      and artwork.artwork_status = 'not_requested'
      and not artwork.evidence_conflict
      and artwork.artwork_deadline <= v_organization_today

    union all

    select
      case
        when artwork.due_at < v_statement_at
          then 'artwork_submission_overdue'
        else 'artwork_submission_due_today'
      end,
      'artwork',
      'action_required',
      case when v_actor_role = 'salesperson'
        then 'personal' else 'organization' end,
      'placement',
      artwork.id,
      artwork.campaign_id,
      case
        when artwork.due_at < v_statement_at
          then 'Artwork submission is overdue'
        else 'Artwork submission is due today'
      end,
      'The requested artwork version has not been recorded.',
      null::date,
      artwork.due_at,
      (artwork.due_at at time zone v_organization_timezone)::date
        - v_organization_today,
      'artwork_version_record',
      true,
      case when artwork.due_at < v_statement_at then 2 else 3 end,
      artwork.due_at
    from artwork_facts as artwork
    where v_timezone_valid
      and (
        v_actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
        or (
          v_actor_role = 'salesperson'
          and v_actor_membership_id in (
            artwork.assigned_membership_id,
            artwork.opportunity_assigned_membership_id
          )
        )
      )
      and artwork.artwork_status = 'requested'
      and artwork.current_version_id is null
      and not artwork.uploaded_intake_waiting
      and not artwork.evidence_conflict
      and (
        artwork.due_at < v_statement_at
        or (
          artwork.due_at >= v_statement_at
          and (artwork.due_at at time zone v_organization_timezone)::date
            = v_organization_today
        )
      )

    union all

    select
      case
        when artwork.due_at < v_statement_at
          then 'artwork_revision_overdue'
        else 'artwork_revision_due_today'
      end,
      'artwork',
      'action_required',
      case when v_actor_role = 'salesperson'
        then 'personal' else 'organization' end,
      'placement',
      artwork.id,
      artwork.campaign_id,
      case
        when artwork.due_at < v_statement_at
          then 'Artwork revision is overdue'
        else 'Artwork revision is due today'
      end,
      'A revised artwork version is required for this Placement.',
      null::date,
      artwork.due_at,
      (artwork.due_at at time zone v_organization_timezone)::date
        - v_organization_today,
      'artwork_version_record',
      true,
      case when artwork.due_at < v_statement_at then 2 else 3 end,
      artwork.due_at
    from artwork_facts as artwork
    where v_timezone_valid
      and (
        v_actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
        or (
          v_actor_role = 'salesperson'
          and v_actor_membership_id in (
            artwork.assigned_membership_id,
            artwork.opportunity_assigned_membership_id
          )
        )
      )
      and artwork.artwork_status = 'revision_required'
      and not artwork.uploaded_intake_waiting
      and not artwork.evidence_conflict
      and (
        artwork.due_at < v_statement_at
        or (
          artwork.due_at >= v_statement_at
          and (artwork.due_at at time zone v_organization_timezone)::date
            = v_organization_today
        )
      )

    union all

    select
      'artwork_uploaded_intake_waiting',
      'artwork',
      'action_required',
      case when v_actor_role = 'salesperson'
        then 'personal' else 'organization' end,
      'placement',
      artwork.id,
      artwork.campaign_id,
      'Uploaded artwork is waiting',
      'A finalized upload is ready to be recorded as an immutable artwork version.',
      null::date,
      null::timestamptz,
      null::integer,
      'artwork_version_record',
      true,
      4,
      null::timestamptz
    from artwork_facts as artwork
    where (
        v_actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
        or (
          v_actor_role = 'salesperson'
          and v_actor_membership_id in (
            artwork.assigned_membership_id,
            artwork.opportunity_assigned_membership_id
          )
        )
      )
      and artwork.artwork_status in ('requested', 'revision_required')
      and artwork.uploaded_intake_waiting
      and not artwork.evidence_conflict

    union all

    select
      'artwork_review_required',
      'artwork',
      'action_required',
      case when v_actor_role = 'salesperson'
        then 'personal' else 'organization' end,
      'placement',
      artwork.id,
      artwork.campaign_id,
      'Artwork review required',
      'The current immutable artwork version is ready for review.',
      null::date,
      null::timestamptz,
      null::integer,
      'artwork_review',
      true,
      4,
      null::timestamptz
    from artwork_facts as artwork
    where (
        v_actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
        or (
          v_actor_role = 'salesperson'
          and v_actor_membership_id in (
            artwork.assigned_membership_id,
            artwork.opportunity_assigned_membership_id
          )
        )
      )
      and artwork.artwork_status = 'received'
      and artwork.current_version_id is not null
      and not artwork.current_version_reviewed
      and not artwork.evidence_conflict

    union all

    select
      'artwork_print_release_required',
      'artwork',
      'action_required',
      'organization',
      'placement',
      artwork.id,
      artwork.campaign_id,
      'Artwork print release required',
      'The approved artwork version is ready for controlled print release.',
      null::date,
      null::timestamptz,
      null::integer,
      'artwork_release_for_print',
      true,
      4,
      null::timestamptz
    from artwork_facts as artwork
    where v_actor_role in ('owner', 'administrator', 'designer')
      and artwork.artwork_status = 'approved'
      and artwork.current_version_id is not null
      and artwork.current_version_approved
      and not artwork.print_release_present
      and not artwork.evidence_conflict

    union all

    select
      'artwork_evidence_conflict',
      'artwork',
      'critical',
      case when v_actor_role = 'salesperson'
        then 'personal' else 'organization' end,
      'placement',
      artwork.id,
      artwork.campaign_id,
      'Artwork evidence needs investigation',
      'Artwork evidence could not be verified safely.',
      null::date,
      null::timestamptz,
      null::integer,
      'system_investigate',
      false,
      1,
      null::timestamptz
    from artwork_facts as artwork
    where (
        v_actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
        or (
          v_actor_role = 'salesperson'
          and v_actor_membership_id in (
            artwork.assigned_membership_id,
            artwork.opportunity_assigned_membership_id
          )
        )
      )
      and artwork.evidence_conflict

    union all

    select
      case
        when financial.requirement_count = 0
          then 'financial_requirement_missing'
        when financial.evidence_conflict_detected
          then 'financial_evidence_conflict'
        when financial.has_uncleared_relevant_receipt
          then 'financial_receipt_clearance_required'
        when financial.has_cleared_allocatable_receipt
          then 'financial_receipt_allocation_required'
        else 'financial_payment_unsatisfied'
      end,
      'financial',
      case when financial.requirement_count <> 0
        and financial.evidence_conflict_detected
        then 'critical' else 'action_required' end,
      'organization',
      'placement',
      financial.id,
      financial.campaign_id,
      case
        when financial.requirement_count = 0
          then 'Payment requirement missing'
        when financial.evidence_conflict_detected
          then 'Financial evidence needs investigation'
        when financial.has_uncleared_relevant_receipt
          then 'Receipt clearance required'
        when financial.has_cleared_allocatable_receipt
          then 'Receipt allocation required'
        else 'Payment requirement not satisfied'
      end,
      case
        when financial.requirement_count = 0
          then 'Create the authoritative payment requirement for this Placement.'
        when financial.evidence_conflict_detected
          then 'Financial evidence could not be verified safely.'
        when financial.has_uncleared_relevant_receipt
          then 'A relevant payment receipt requires controlled clearance.'
        when financial.has_cleared_allocatable_receipt
          then 'Cleared payment funds are available for controlled allocation.'
        else 'The authoritative payment requirement remains unsatisfied.'
      end,
      null::date,
      null::timestamptz,
      null::integer,
      case
        when financial.requirement_count = 0
          then 'financial_requirement_create'
        when financial.evidence_conflict_detected
          then 'financial_resolve'
        when financial.has_uncleared_relevant_receipt
          then 'financial_receipt_clear'
        when financial.has_cleared_allocatable_receipt
          then 'financial_receipt_allocate'
        else 'financial_resolve'
      end,
      case when financial.requirement_count <> 0
        and financial.evidence_conflict_detected
        then false else true end,
      case when financial.requirement_count <> 0
        and financial.evidence_conflict_detected
        then 1 else 4 end,
      null::timestamptz
    from financial_facts as financial
    where v_actor_role in ('owner', 'administrator', 'finance')
      and not financial.requirement_satisfied

    union all

    select
      'financial_resolve',
      'financial',
      'action_required',
      'personal',
      'placement',
      financial.id,
      financial.campaign_id,
      'Payment coordination required',
      'Payment action is required before this reservation can progress.',
      null::date,
      null::timestamptz,
      null::integer,
      'financial_resolve',
      false,
      4,
      null::timestamptz
    from financial_facts as financial
    where v_actor_role = 'salesperson'
      and v_actor_membership_id in (
        financial.assigned_membership_id,
        financial.opportunity_assigned_membership_id
      )
      and financial.status = 'reserved'
      and not financial.requirement_satisfied

    union all

    select
      'campaign_production_blocked',
      'production',
      case when readiness.primary_blocker in (
        'CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID',
        'CAMPAIGN_RELEASE_PLACEMENT_CONFLICT',
        'CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT',
        'CAMPAIGN_RELEASE_CATEGORY_CONFLICT'
      ) then 'critical' else 'action_required' end,
      'organization',
      'campaign',
      readiness.campaign_id,
      readiness.campaign_id,
      'Campaign production is blocked',
      case when readiness.primary_blocker in (
        'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING',
        'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED',
        'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'
      ) then 'Financial requirements are blocking production.'
      else 'Campaign production readiness requires review.' end,
      null::date,
      null::timestamptz,
      null::integer,
      'campaign_production_review',
      case
        when readiness.primary_blocker in (
          'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING',
          'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED',
          'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'
        ) then false
        when v_actor_role = 'designer' then false
        else true
      end,
      case when readiness.primary_blocker in (
        'CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID',
        'CAMPAIGN_RELEASE_PLACEMENT_CONFLICT',
        'CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT',
        'CAMPAIGN_RELEASE_CATEGORY_CONFLICT'
      ) then 1 else 4 end,
      null::timestamptz
    from proofing_readiness as readiness
    where v_actor_role in (
        'owner', 'administrator', 'sales_manager', 'designer'
      )
      and not readiness.overall_ready
      and readiness.primary_blocker is not null
      and readiness.primary_blocker not in (
        'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT',
        'CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE'
      )
      and (
        readiness.primary_blocker not in (
          'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING',
          'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED',
          'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT'
        )
        or v_actor_role in ('sales_manager', 'designer')
      )

    union all

    select
      'campaign_release_required',
      'production',
      'action_required',
      'organization',
      'campaign',
      readiness.campaign_id,
      readiness.campaign_id,
      'Campaign release required',
      'Production readiness is complete and the immutable release is absent.',
      null::date,
      null::timestamptz,
      null::integer,
      'campaign_release',
      true,
      4,
      null::timestamptz
    from proofing_readiness as readiness
    where v_actor_role in ('owner', 'administrator', 'designer')
      and readiness.overall_ready
      and not exists (
        select 1
        from public.campaign_production_releases as release
        where release.organization_id = p_org_id
          and release.campaign_id = readiness.campaign_id
      )

    union all

    select
      'production_package_required',
      'production',
      'action_required',
      'organization',
      'campaign',
      campaign.id,
      campaign.id,
      'Production package required',
      'The immutable production release is ready to be packaged.',
      null::date,
      null::timestamptz,
      null::integer,
      'production_package_create',
      true,
      4,
      null::timestamptz
    from active_campaigns as campaign
    where v_actor_role in ('owner', 'administrator', 'designer')
      and campaign.status = 'ready_for_print'
      and exists (
        select 1
        from public.campaign_production_releases as release
        where release.organization_id = p_org_id
          and release.campaign_id = campaign.id
          and release.source_status = 'proofing'
          and release.target_status = 'ready_for_print'
          and not exists (
            select 1
            from public.campaign_production_packages as package
            where package.organization_id = p_org_id
              and package.campaign_id = campaign.id
              and package.campaign_production_release_id = release.id
          )
      )

    union all

    select
      'printer_submission_required',
      'production',
      'action_required',
      'organization',
      'campaign',
      campaign.id,
      campaign.id,
      'Printer submission required',
      'The immutable production package is ready for controlled printer submission.',
      null::date,
      null::timestamptz,
      null::integer,
      'printer_submit',
      true,
      4,
      null::timestamptz
    from active_campaigns as campaign
    where v_actor_role in ('owner', 'administrator', 'designer')
      and campaign.status = 'ready_for_print'
      and exists (
        select 1
        from public.campaign_production_releases as release
        join public.campaign_production_packages as package
          on package.organization_id = release.organization_id
          and package.campaign_id = release.campaign_id
          and package.campaign_production_release_id = release.id
        where release.organization_id = p_org_id
          and release.campaign_id = campaign.id
          and release.source_status = 'proofing'
          and release.target_status = 'ready_for_print'
          and not exists (
            select 1
            from public.campaign_printer_submissions as submission
            where submission.organization_id = p_org_id
              and submission.campaign_id = campaign.id
              and submission.campaign_production_release_id = release.id
              and submission.campaign_production_package_id = package.id
          )
      )

    union all

    select
      case
        when campaign.publication_date < v_organization_today
          then 'campaign_mailing_record_overdue'
        else 'campaign_mailing_record_due_today'
      end,
      'production',
      'action_required',
      'organization',
      'campaign',
      campaign.id,
      campaign.id,
      case
        when campaign.publication_date < v_organization_today
          then 'Campaign mailing record is overdue'
        else 'Campaign mailing record is due today'
      end,
      'Record the mailing or publication lifecycle transition.',
      campaign.publication_date,
      null::timestamptz,
      campaign.publication_date - v_organization_today,
      'campaign_record_mailing',
      true,
      case when campaign.publication_date < v_organization_today
        then 2 else 3 end,
      campaign.publication_date::timestamp
        at time zone v_organization_timezone
    from active_campaigns as campaign
    where v_timezone_valid
      and v_actor_role in ('owner', 'administrator')
      and campaign.status = 'sent_to_printer'
      and campaign.publication_date <= v_organization_today
  ),
  keyed_rows as (
    select
      'oa1_' || pg_catalog.encode(
        extensions.digest(
          pg_catalog.convert_to(
            pg_catalog.jsonb_build_array(
              'oa1',
              p_org_id::text,
              candidate.condition_code,
              candidate.subject_type,
              candidate.subject_id::text
            )::text,
            'UTF8'
          ),
          'sha256'
        ),
        'hex'
      ) as attention_key,
      candidate.*
    from candidate_rows as candidate
  )
  select
    keyed.attention_key,
    keyed.condition_code,
    keyed.kind,
    keyed.severity,
    keyed.queue_scope,
    keyed.subject_type,
    keyed.subject_id,
    keyed.campaign_id,
    keyed.display_title,
    keyed.display_detail,
    keyed.due_on,
    keyed.due_at,
    keyed.days_until_due,
    keyed.action_code,
    keyed.can_act
  from keyed_rows as keyed
  order by
    keyed.sort_class,
    keyed.sort_due nulls last,
    keyed.condition_code collate pg_catalog."C",
    keyed.subject_type collate pg_catalog."C",
    keyed.subject_id
  limit p_limit;
end
$$;

alter function public.get_operational_attention(uuid, integer)
  owner to postgres;

comment on function public.get_operational_attention(uuid, integer) is
  'Selected-workspace operational attention derived from authoritative active Campaign, Placement, artwork, finance, release, package, and printer-submission evidence on every read. It persists no derived warning state.';

revoke all on function public.get_operational_attention(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_operational_attention(uuid, integer)
  to authenticated;

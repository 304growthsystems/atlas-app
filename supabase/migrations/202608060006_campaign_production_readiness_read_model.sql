-- Secure, read-only browser advisory for campaign production readiness. The
-- accepted calculator remains the sole source of readiness facts and formulas.

create function public.get_campaign_production_readiness(
  p_org_id uuid,
  p_campaign_id uuid
)
returns table(
  campaign_id uuid,
  campaign_status public.campaign_status,
  configured_slot_count integer,
  actual_slot_count bigint,
  eligible_placement_count bigint,
  artwork_ready_placement_count bigint,
  financially_satisfied_placement_count bigint,
  composition_ready boolean,
  artwork_ready boolean,
  financial_ready boolean,
  overall_ready boolean,
  evidence_conflict_detected boolean,
  blocker_code text,
  released boolean,
  released_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor_user_id uuid := auth.uid();
  v_actor_role public.organization_role;
  v_membership_count integer;
  v_readiness record;
  v_readiness_row_count integer := 0;
  v_released boolean := false;
  v_released_at timestamptz;
  v_projected_blocker text;
  v_projected_conflict boolean;
  v_precise_financial_projection boolean;
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null or p_campaign_id is null then
    raise exception using
      errcode = '22023',
      message = 'CAMPAIGN_PRODUCTION_READINESS_READ_INVALID';
  end if;

  -- Resolve the selected, active workspace and its role entirely from trusted
  -- database context. An ambiguous context is denied even if corruption has
  -- produced more than one otherwise matching membership.
  select
    pg_catalog.count(*),
    pg_catalog.min(membership.role::text)::public.organization_role
  into v_membership_count, v_actor_role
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

  if v_membership_count <> 1
    or v_actor_role not in (
      'owner', 'administrator', 'finance', 'sales_manager', 'designer'
    )
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  -- The calculator has an exact one-row contract. Fail closed if that accepted
  -- dependency ever stops honoring it rather than returning a partial model.
  for v_readiness in
    select readiness.*
    from public.calculate_campaign_production_readiness(
      p_org_id,
      p_campaign_id
    ) as readiness
  loop
    v_readiness_row_count := v_readiness_row_count + 1;
  end loop;

  if v_readiness_row_count <> 1 then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_READINESS_DEPENDENCY_INVALID';
  end if;

  select
    pg_catalog.count(*) > 0,
    pg_catalog.min(release.released_at)
  into v_released, v_released_at
  from public.campaign_production_releases as release
  where release.organization_id = p_org_id
    and release.campaign_id = p_campaign_id;

  v_precise_financial_projection := v_actor_role in (
    'owner', 'administrator', 'finance'
  );

  v_projected_blocker := case
    when v_readiness.primary_blocker is null then null::text
    else case v_readiness.primary_blocker
    when 'CAMPAIGN_NOT_FOUND' then 'campaign_not_available'
    when 'CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID' then 'wrong_campaign_status'
    when 'CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID' then 'campaign_data_invalid'
    when 'CAMPAIGN_RELEASE_NO_SLOTS' then 'no_slots'
    when 'CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH' then 'slot_count_mismatch'
    when 'CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED' then 'house_ad_unsupported'
    when 'CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE' then 'slot_not_ready'
    when 'CAMPAIGN_RELEASE_SLOT_INCOMPLETE' then 'slot_not_ready'
    when 'CAMPAIGN_RELEASE_PLACEMENT_CONFLICT' then 'placement_conflict'
    when 'CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT' then 'relationship_conflict'
    when 'CAMPAIGN_RELEASE_CATEGORY_CONFLICT' then 'category_conflict'
    when 'CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE' then 'artwork_not_ready'
    when 'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT' then 'artwork_conflict'
    when 'CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING' then
      case when v_precise_financial_projection
        then 'financial_requirement_missing'
        else 'financial_not_ready'
      end
    when 'CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED' then
      case when v_precise_financial_projection
        then 'financial_unsatisfied'
        else 'financial_not_ready'
      end
    when 'CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT' then
      case when v_precise_financial_projection
        then 'financial_conflict'
        else 'financial_not_ready'
      end
      when 'CAMPAIGN_RELEASE_RESOURCE_LIMIT' then 'resource_limit'
      else 'campaign_data_invalid'
    end
  end;

  -- Owner, Administrator, and Finance receive the calculator's aggregate
  -- conflict bit. For Sales Manager and Designer the bit is true only when the
  -- selected, visible composition/artwork blocker is itself a conflict. This
  -- intentionally suppresses hidden financial conflicts and lower-priority
  -- conflict evidence, preventing the coarse financial code from becoming an
  -- oracle for financial evidence type.
  v_projected_conflict := case
    when v_precise_financial_projection
      then v_readiness.evidence_conflict_detected
    else v_readiness.primary_blocker in (
      'CAMPAIGN_RELEASE_PLACEMENT_CONFLICT',
      'CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT',
      'CAMPAIGN_RELEASE_CATEGORY_CONFLICT',
      'CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT'
    )
  end;

  return query select
    v_readiness.campaign_id,
    v_readiness.campaign_status,
    case when v_readiness.primary_blocker = 'CAMPAIGN_RELEASE_RESOURCE_LIMIT'
      then null::integer else v_readiness.configured_slot_count end,
    case when v_readiness.primary_blocker = 'CAMPAIGN_RELEASE_RESOURCE_LIMIT'
      then null::bigint else v_readiness.actual_slot_count end,
    case when v_readiness.primary_blocker = 'CAMPAIGN_RELEASE_RESOURCE_LIMIT'
      then null::bigint else v_readiness.eligible_placement_count end,
    case when v_readiness.primary_blocker = 'CAMPAIGN_RELEASE_RESOURCE_LIMIT'
      then null::bigint else v_readiness.artwork_ready_placement_count end,
    case
      when not v_precise_financial_projection
        or v_readiness.primary_blocker = 'CAMPAIGN_RELEASE_RESOURCE_LIMIT'
      then null::bigint
      else v_readiness.financially_satisfied_placement_count
    end,
    v_readiness.composition_ready,
    v_readiness.artwork_ready,
    v_readiness.financial_ready,
    v_readiness.overall_ready,
    v_projected_conflict,
    v_projected_blocker,
    v_released,
    v_released_at;
end
$$;

alter function public.get_campaign_production_readiness(uuid, uuid)
  owner to postgres;

comment on function public.get_campaign_production_readiness(uuid, uuid)
is 'Read-only selected-workspace advisory over calculate_campaign_production_readiness. Owner, Administrator, and Finance receive precise safe financial blockers and the aggregate conflict bit. Sales Manager and Designer receive only financial_not_ready, no financially satisfied count, and a conflict bit limited to their selected visible composition/artwork conflict blocker. Release presence and its immutable timestamp are historical and independent of current campaign status.';

revoke all on function public.get_campaign_production_readiness(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.get_campaign_production_readiness(uuid, uuid)
  to authenticated;

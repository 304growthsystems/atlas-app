-- Phase F2 operational summary read model. This is a role-projected,
-- positive-evidence aggregate and does not persist attention state.

create function public.get_operational_summary(
  p_org_id uuid
)
returns table(
  summary_code text,
  kind text,
  display_label text,
  count bigint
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
begin
  if v_actor_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if p_org_id is null then
    raise exception using
      errcode = '22023',
      message = 'OPERATIONAL_SUMMARY_INVALID';
  end if;

  select
    pg_catalog.count(*),
    pg_catalog.min(membership.id::text)::uuid,
    pg_catalog.min(membership.role::text)::public.organization_role
  into
    v_actor_membership_count,
    v_actor_membership_id,
    v_actor_role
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

  return query
  with
  active_campaigns as materialized (
    select
      campaign.id,
      campaign.status,
      campaign.configured_slot_count
    from public.campaigns as campaign
    where campaign.organization_id = p_org_id
      and campaign.status not in ('completed', 'canceled')
  ),
  active_placements as materialized (
    select
      placement.id,
      placement.campaign_id,
      placement.artwork_status,
      placement.status
    from public.placements as placement
    join active_campaigns as campaign
      on campaign.id = placement.campaign_id
    where placement.organization_id = p_org_id
      and placement.status not in ('completed', 'canceled')
  ),
  campaign_slot_facts as materialized (
    select
      campaign.id as campaign_id,
      campaign.configured_slot_count,
      pg_catalog.count(slot.id) as slot_count,
      pg_catalog.count(*) filter (
        where slot.status in ('available', 'held', 'reserved')
      ) as unresolved_slot_count
    from active_campaigns as campaign
    left join public.campaign_slots as slot
      on slot.organization_id = p_org_id
      and slot.campaign_id = campaign.id
    group by campaign.id, campaign.configured_slot_count
  ),
  financial_clearance as materialized (
    select
      placement.id,
      clearance.requirement_satisfied,
      clearance.evidence_conflict_detected
    from active_placements as placement
    cross join lateral public.calculate_placement_financial_clearance(
      p_org_id,
      placement.id
    ) as clearance
  ),
  metric_rows as (
    select
      'active_campaigns'::text as summary_code,
      'general'::text as kind,
      'Active campaigns'::text as display_label,
      pg_catalog.count(*)::bigint as count,
      1::integer as sort_order
    from active_campaigns

    union all

    select
      'inventory_finalized'::text,
      'sales'::text,
      'Inventory finalized'::text,
      pg_catalog.count(*)::bigint,
      2::integer
    from campaign_slot_facts
    where slot_count = configured_slot_count
      and unresolved_slot_count = 0
      and slot_count > 0

    union all

    select
      'artwork_print_ready'::text,
      'artwork'::text,
      'Artwork print-ready placements'::text,
      pg_catalog.count(*)::bigint,
      3::integer
    from active_placements
    where artwork_status = 'print_ready'

    union all

    select
      'financially_satisfied_placements'::text,
      'financial'::text,
      'Financially satisfied placements'::text,
      pg_catalog.count(*)::bigint,
      4::integer
    from financial_clearance
    where requirement_satisfied
      and not evidence_conflict_detected

    union all

    select
      'production_packages_prepared'::text,
      'production'::text,
      'Production packages prepared'::text,
      pg_catalog.count(distinct package.campaign_id)::bigint,
      5::integer
    from public.campaign_production_packages as package
    join public.campaigns as campaign
      on campaign.organization_id = package.organization_id
      and campaign.id = package.campaign_id
    where package.organization_id = p_org_id
      and campaign.status in (
        'ready_for_print',
        'sent_to_printer',
        'mailed_or_published',
        'completed'
      )

    union all

    select
      'printer_handoffs_recorded'::text,
      'production'::text,
      'Printer handoffs recorded'::text,
      pg_catalog.count(distinct submission.campaign_id)::bigint,
      6::integer
    from public.campaign_printer_submissions as submission
    join public.campaigns as campaign
      on campaign.organization_id = submission.organization_id
      and campaign.id = submission.campaign_id
    where submission.organization_id = p_org_id
      and campaign.status in (
        'sent_to_printer',
        'mailed_or_published',
        'completed'
      )

    union all

    select
      'mailed_or_published_campaigns'::text,
      'production'::text,
      'Mailed or published campaigns'::text,
      pg_catalog.count(*)::bigint,
      7::integer
    from public.campaigns as campaign
    where campaign.organization_id = p_org_id
      and campaign.status in ('mailed_or_published', 'completed')
  ),
  projected_codes as (
    select *
    from (values
      ('owner'::public.organization_role, 'active_campaigns'::text),
      ('owner', 'inventory_finalized'),
      ('owner', 'artwork_print_ready'),
      ('owner', 'financially_satisfied_placements'),
      ('owner', 'production_packages_prepared'),
      ('owner', 'printer_handoffs_recorded'),
      ('owner', 'mailed_or_published_campaigns'),

      ('administrator', 'active_campaigns'),
      ('administrator', 'inventory_finalized'),
      ('administrator', 'artwork_print_ready'),
      ('administrator', 'financially_satisfied_placements'),
      ('administrator', 'production_packages_prepared'),
      ('administrator', 'printer_handoffs_recorded'),
      ('administrator', 'mailed_or_published_campaigns'),

      ('finance', 'active_campaigns'),
      ('finance', 'financially_satisfied_placements'),

      ('sales_manager', 'active_campaigns'),
      ('sales_manager', 'inventory_finalized'),
      ('sales_manager', 'artwork_print_ready'),
      ('sales_manager', 'production_packages_prepared'),
      ('sales_manager', 'printer_handoffs_recorded'),

      ('designer', 'active_campaigns'),
      ('designer', 'artwork_print_ready'),
      ('designer', 'production_packages_prepared'),
      ('designer', 'printer_handoffs_recorded'),
      ('designer', 'mailed_or_published_campaigns')
    ) as codes(role, summary_code)
    where codes.role = v_actor_role
  )
  select
    metric.summary_code,
    metric.kind,
    metric.display_label,
    metric.count
  from metric_rows as metric
  join projected_codes as projection
    on projection.summary_code = metric.summary_code
  order by metric.sort_order;
end
$$;

alter function public.get_operational_summary(uuid)
  owner to postgres;

revoke all on function public.get_operational_summary(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.get_operational_summary(uuid)
  to authenticated;

-- Milestone A1: selected-workspace campaign reads and role-minimal campaign data.

create function public.is_selected_internal_org_member(p_org_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    where membership.organization_id = p_org_id
      and membership.user_id = auth.uid()
      and membership.status = 'active'
      and membership.role in (
        'owner', 'administrator', 'sales_manager', 'salesperson',
        'designer', 'finance'
      )
  )
$$;

alter function public.is_selected_internal_org_member(uuid) owner to postgres;
revoke all on function public.is_selected_internal_org_member(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.is_selected_internal_org_member(uuid)
  to authenticated;

-- Campaign lifecycle commands use this narrower helper. Keep the older shared
-- has_org_role behavior intact for unrelated legacy capabilities.
create function public.has_selected_org_role(
  org_id uuid,
  roles public.organization_role[]
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    where membership.organization_id = org_id
      and membership.user_id = auth.uid()
      and membership.status = 'active'
      and membership.role = any(roles)
  )
$$;

alter function public.has_selected_org_role(uuid, public.organization_role[]) owner to postgres;
revoke all on function public.has_selected_org_role(uuid, public.organization_role[])
  from public, anon, authenticated, service_role;
grant execute on function public.has_selected_org_role(uuid, public.organization_role[])
  to authenticated;

-- Wrap the two legacy campaign mutation RPCs with a selected-workspace check.
-- The implementation functions remain private so existing validation and
-- transaction behavior stays unchanged without exposing a bypass.
alter function public.create_campaign_with_slots(uuid, json)
  rename to create_campaign_with_slots_unselected_legacy;
revoke all on function public.create_campaign_with_slots_unselected_legacy(uuid, json)
  from public, anon, authenticated, service_role;

create function public.create_campaign_with_slots(org_id uuid, payload json)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if not public.has_selected_org_role(
    org_id,
    array['owner', 'administrator', 'sales_manager']::public.organization_role[]
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  return public.create_campaign_with_slots_unselected_legacy(org_id, payload);
end
$$;

alter function public.create_campaign_with_slots(uuid, json) owner to postgres;
revoke all on function public.create_campaign_with_slots(uuid, json)
  from public, anon, authenticated, service_role;
grant execute on function public.create_campaign_with_slots(uuid, json)
  to authenticated;

alter function public.reserve_campaign_slot(uuid, uuid, uuid, bigint)
  rename to reserve_campaign_slot_unselected_legacy;
do $$
declare
  v_definition text;
begin
  select pg_catalog.pg_get_functiondef(
    'public.reserve_campaign_slot_unselected_legacy(uuid,uuid,uuid,bigint)'::regprocedure
  ) into v_definition;
  execute pg_catalog.replace(
    v_definition,
    'reserve_campaign_slot.',
    'reserve_campaign_slot_unselected_legacy.'
  );
end
$$;
revoke all on function public.reserve_campaign_slot_unselected_legacy(uuid, uuid, uuid, bigint)
  from public, anon, authenticated, service_role;

create function public.reserve_campaign_slot(
  org_id uuid,
  slot_id uuid,
  advertiser_id uuid,
  sale_price_cents bigint
)
returns table(placement_id uuid, campaign_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if not public.has_selected_org_role(
    org_id,
    array['owner', 'administrator', 'sales_manager']::public.organization_role[]
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  return query
    select result.placement_id, result.campaign_id
    from public.reserve_campaign_slot_unselected_legacy(
      org_id,
      slot_id,
      advertiser_id,
      sale_price_cents
    ) as result;
end
$$;

alter function public.reserve_campaign_slot(uuid, uuid, uuid, bigint) owner to postgres;
revoke all on function public.reserve_campaign_slot(uuid, uuid, uuid, bigint)
  from public, anon, authenticated, service_role;
grant execute on function public.reserve_campaign_slot(uuid, uuid, uuid, bigint)
  to authenticated;

drop policy if exists campaigns_select_internal on public.campaigns;
create policy campaigns_select_selected_internal
on public.campaigns for select to authenticated
using (public.is_selected_internal_org_member(organization_id));

drop policy if exists slots_select_internal on public.campaign_slots;
create policy slots_select_selected_internal
on public.campaign_slots for select to authenticated
using (public.is_selected_internal_org_member(organization_id));

-- The browser may read non-financial campaign identity directly. Financial
-- fields are available only through the role-aware exact projections below.
revoke select on table public.campaigns, public.campaign_slots from authenticated;
grant select (
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, configured_slot_count,
  category_exclusivity_enabled, status, created_at, updated_at
) on public.campaigns to authenticated;
grant select (
  id, organization_id, campaign_id, identifier, side_or_section, status,
  currency, created_at, updated_at
) on public.campaign_slots to authenticated;

create function public.get_campaign_sale_detail(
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

create function public.get_campaign_edit_context(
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
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    return null;
  end if;
  if p_campaign_id is null then return null; end if;

  select pg_catalog.to_jsonb(campaign) - 'organization_id' - 'created_at' - 'updated_at'
  into v_result
  from public.campaigns as campaign
  where campaign.organization_id = p_org_id
    and campaign.id = p_campaign_id;
  return v_result;
end
$$;

create function public.get_campaign_report_metrics(p_org_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return pg_catalog.jsonb_build_object(
    'active_campaigns', (
      select pg_catalog.count(*) from public.campaigns as campaign
      where campaign.organization_id = p_org_id
        and campaign.status not in ('completed', 'canceled')
    ),
    'selling_campaigns', (
      select pg_catalog.count(*) from public.campaigns as campaign
      where campaign.organization_id = p_org_id
        and campaign.status = 'selling'
    ),
    'total_slots', (
      select pg_catalog.count(*) from public.campaign_slots as slot
      where slot.organization_id = p_org_id
    ),
    'available_slots', (
      select pg_catalog.count(*) from public.campaign_slots as slot
      where slot.organization_id = p_org_id and slot.status = 'available'
    ),
    'reserved_slots', (
      select pg_catalog.count(*) from public.campaign_slots as slot
      where slot.organization_id = p_org_id
        and slot.status in ('held', 'reserved', 'sold')
    ),
    'estimated_revenue_cents', case
      when v_actor.actor_role in ('owner', 'administrator', 'finance') then (
        select coalesce(pg_catalog.sum(
          campaign.configured_slot_count::numeric
            * campaign.standard_slot_price_cents::numeric
        ), 0)
        from public.campaigns as campaign
        where campaign.organization_id = p_org_id
      ) else null end,
    'estimated_cost_cents', case
      when v_actor.actor_role in ('owner', 'administrator', 'finance') then (
        select coalesce(pg_catalog.sum(
          campaign.estimated_printing_cost_cents::numeric
            + campaign.estimated_postage_cost_cents::numeric
        ), 0)
        from public.campaigns as campaign
        where campaign.organization_id = p_org_id
      ) else null end
  );
end
$$;

alter function public.get_campaign_sale_detail(uuid, uuid) owner to postgres;
alter function public.get_campaign_edit_context(uuid, uuid) owner to postgres;
alter function public.get_campaign_report_metrics(uuid) owner to postgres;

revoke all on function
  public.get_campaign_sale_detail(uuid, uuid),
  public.get_campaign_edit_context(uuid, uuid),
  public.get_campaign_report_metrics(uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_campaign_sale_detail(uuid, uuid),
  public.get_campaign_edit_context(uuid, uuid),
  public.get_campaign_report_metrics(uuid)
to authenticated;

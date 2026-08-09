-- Phase G1B replaces broad browser SELECT on advertising identity and work
-- tables with workflow-specific SECURITY DEFINER projections.

create function public.get_advertisers(
  p_org_id uuid,
  p_status text default 'all',
  p_limit integer default 200
)
returns table(
  advertiser_id uuid,
  name text,
  category text,
  status text,
  can_manage boolean
)
language plpgsql
stable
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
  if p_status is null or p_status not in ('active', 'archived', 'all')
    or p_limit is null or p_limit not between 1 and 200
  then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;

  return query
  select advertiser.id, advertiser.name, advertiser.category,
    advertiser.status::text,
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and (p_status = 'all' or advertiser.status::text = p_status)
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'salesperson'
        and (
          exists (
            select 1 from public.opportunities as opportunity
            where opportunity.organization_id = p_org_id
              and opportunity.advertiser_id = advertiser.id
              and opportunity.assigned_membership_id = v_actor.actor_membership_id
          )
          or exists (
            select 1 from public.placements as placement
            join public.opportunities as opportunity
              on opportunity.organization_id = placement.organization_id
              and opportunity.id = placement.opportunity_id
            where placement.organization_id = p_org_id
              and placement.advertiser_id = advertiser.id
              and v_actor.actor_membership_id in (
                placement.assigned_membership_id,
                opportunity.assigned_membership_id
              )
          )
        )
      )
    )
  order by advertiser.normalized_name, advertiser.id
  limit p_limit;
end
$$;

create function public.get_advertiser_detail(
  p_org_id uuid,
  p_advertiser_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_visible boolean;
  v_result jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if p_advertiser_id is null
    or v_actor.actor_role not in (
      'owner', 'administrator', 'sales_manager', 'salesperson'
    )
  then
    return null;
  end if;

  v_visible := v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
    or exists (
      select 1 from public.opportunities as opportunity
      where opportunity.organization_id = p_org_id
        and opportunity.advertiser_id = p_advertiser_id
        and opportunity.assigned_membership_id = v_actor.actor_membership_id
    )
    or exists (
      select 1
      from public.placements as placement
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      where placement.organization_id = p_org_id
        and placement.advertiser_id = p_advertiser_id
        and v_actor.actor_membership_id in (
          placement.assigned_membership_id,
          opportunity.assigned_membership_id
        )
    );
  if not v_visible then return null; end if;

  select pg_catalog.jsonb_build_object(
    'advertiser', pg_catalog.jsonb_build_object(
      'id', advertiser.id,
      'name', advertiser.name,
      'category', advertiser.category,
      'status', advertiser.status,
      'created_at', advertiser.created_at,
      'updated_at', advertiser.updated_at
    ),
    'contact', (
      select pg_catalog.jsonb_build_object(
        'name', contact.name, 'email', contact.email, 'phone', contact.phone
      )
      from public.advertiser_contacts as contact
      where contact.organization_id = p_org_id
        and contact.advertiser_id = advertiser.id
        and contact.is_primary and contact.status = 'active'
      order by contact.id limit 1
    ),
    'location', (
      select pg_catalog.jsonb_build_object(
        'address_line_1', location.address_line_1,
        'address_line_2', location.address_line_2,
        'city', location.city, 'state', location.state,
        'postal_code', location.postal_code
      )
      from public.advertiser_locations as location
      where location.organization_id = p_org_id
        and location.advertiser_id = advertiser.id
        and location.is_primary and location.status = 'active'
      order by location.id limit 1
    ),
    'opportunities', coalesce((
      select pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', opportunity.id,
          'stage', opportunity.stage,
          'campaign_id', opportunity.campaign_id
        ) order by opportunity.created_at, opportunity.id
      )
      from public.opportunities as opportunity
      where opportunity.organization_id = p_org_id
        and opportunity.advertiser_id = advertiser.id
        and (
          v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
          or opportunity.assigned_membership_id = v_actor.actor_membership_id
        )
    ), '[]'::jsonb),
    'placements', coalesce((
      select pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', placement.id,
          'status', placement.status,
          'campaign_id', placement.campaign_id,
          'campaign_slot_id', placement.campaign_slot_id,
          'sale_price_cents', placement.sale_price_cents
        ) order by placement.created_at, placement.id
      )
      from public.placements as placement
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      where placement.organization_id = p_org_id
        and placement.advertiser_id = advertiser.id
        and (
          v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
          or v_actor.actor_membership_id in (
            placement.assigned_membership_id,
            opportunity.assigned_membership_id
          )
        )
    ), '[]'::jsonb)
  ) into v_result
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and advertiser.id = p_advertiser_id;

  return v_result;
end
$$;

create function public.get_advertiser_edit_context(
  p_org_id uuid,
  p_advertiser_id uuid
)
returns jsonb
language plpgsql
stable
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
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    return null;
  end if;
  if p_advertiser_id is null then return null; end if;

  select pg_catalog.jsonb_build_object(
    'advertiser', pg_catalog.jsonb_build_object(
      'id', advertiser.id, 'name', advertiser.name,
      'category', advertiser.category, 'status', advertiser.status
    ),
    'contact', (
      select pg_catalog.jsonb_build_object(
        'name', contact.name, 'email', contact.email, 'phone', contact.phone
      )
      from public.advertiser_contacts as contact
      where contact.organization_id = p_org_id
        and contact.advertiser_id = advertiser.id
        and contact.is_primary and contact.status = 'active'
      order by contact.id limit 1
    ),
    'location', (
      select pg_catalog.jsonb_build_object(
        'address_line_1', location.address_line_1,
        'address_line_2', location.address_line_2,
        'city', location.city, 'state', location.state,
        'postal_code', location.postal_code
      )
      from public.advertiser_locations as location
      where location.organization_id = p_org_id
        and location.advertiser_id = advertiser.id
        and location.is_primary and location.status = 'active'
      order by location.id limit 1
    )
  ) into v_result
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and advertiser.id = p_advertiser_id;
  return v_result;
end
$$;

create function public.get_campaign_advertiser_options(p_org_id uuid)
returns table(advertiser_id uuid, name text)
language plpgsql
stable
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
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    return;
  end if;
  return query
  select advertiser.id, advertiser.name
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and advertiser.status = 'active'
  order by advertiser.normalized_name, advertiser.id;
end
$$;

create function public.get_campaign_placement_context(
  p_org_id uuid,
  p_campaign_id uuid
)
returns table(
  placement_id uuid,
  campaign_slot_id uuid,
  sale_price_cents bigint,
  status text,
  advertiser_name text,
  opportunity_stage text
)
language plpgsql
stable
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
  if p_campaign_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  return query
  select
    placement.id,
    placement.campaign_slot_id,
    case when v_actor.actor_role in (
      'owner', 'administrator', 'sales_manager', 'finance', 'salesperson'
    ) then placement.sale_price_cents else null end,
    placement.status::text,
    advertiser.name,
    opportunity.stage::text
  from public.placements as placement
  join public.opportunities as opportunity
    on opportunity.organization_id = placement.organization_id
    and opportunity.id = placement.opportunity_id
  join public.advertisers as advertiser
    on advertiser.organization_id = placement.organization_id
    and advertiser.id = placement.advertiser_id
  where placement.organization_id = p_org_id
    and placement.campaign_id = p_campaign_id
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
  order by placement.campaign_slot_id, placement.id;
end
$$;

create function public.get_artwork_workspace_advertising_context(p_org_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson', 'designer'
  ) then
    return pg_catalog.jsonb_build_object(
      'placements', '[]'::jsonb,
      'advertisers', '[]'::jsonb,
      'opportunities', '[]'::jsonb
    );
  end if;

  return (
    with visible_placements as (
      select placement.*
      from public.placements as placement
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      where placement.organization_id = p_org_id
        and (
          v_actor.actor_role in (
            'owner', 'administrator', 'sales_manager', 'designer'
          )
          or (
            v_actor.actor_role = 'salesperson'
            and v_actor.actor_membership_id in (
              placement.assigned_membership_id,
              opportunity.assigned_membership_id
            )
          )
        )
    )
    select pg_catalog.jsonb_build_object(
      'placements', coalesce((
        select pg_catalog.jsonb_agg(
          pg_catalog.jsonb_build_object(
            'id', placement.id,
            'status', placement.status,
            'canceled_at', placement.canceled_at,
            'artwork_status', placement.artwork_status,
            'campaign_id', placement.campaign_id,
            'campaign_slot_id', placement.campaign_slot_id,
            'advertiser_id', placement.advertiser_id,
            'opportunity_id', placement.opportunity_id,
            'assigned_membership_id', placement.assigned_membership_id
          ) order by placement.updated_at desc, placement.id
        ) from visible_placements as placement
      ), '[]'::jsonb),
      'advertisers', coalesce((
        select pg_catalog.jsonb_agg(
          pg_catalog.jsonb_build_object(
            'id', advertiser.id, 'name', advertiser.name,
            'category', advertiser.category
          ) order by advertiser.normalized_name, advertiser.id
        )
        from public.advertisers as advertiser
        where advertiser.organization_id = p_org_id
          and exists (
            select 1 from visible_placements as placement
            where placement.advertiser_id = advertiser.id
          )
      ), '[]'::jsonb),
      'opportunities', coalesce((
        select pg_catalog.jsonb_agg(
          pg_catalog.jsonb_build_object(
            'id', opportunity.id,
            'assigned_membership_id', opportunity.assigned_membership_id
          ) order by opportunity.id
        )
        from public.opportunities as opportunity
        where opportunity.organization_id = p_org_id
          and exists (
            select 1 from visible_placements as placement
            where placement.opportunity_id = opportunity.id
          )
      ), '[]'::jsonb)
    )
  );
end
$$;

create function public.get_artwork_placement_context(
  p_org_id uuid,
  p_placement_id uuid
)
returns table(
  placement_id uuid,
  campaign_id uuid,
  artwork_status text,
  placement_assigned_membership_id uuid,
  opportunity_assigned_membership_id uuid
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if p_placement_id is null then
    raise exception using errcode = '22023', message = 'CLIENT_INVALID_INPUT';
  end if;
  return query
  select placement.id, placement.campaign_id, placement.artwork_status::text,
    placement.assigned_membership_id, opportunity.assigned_membership_id
  from public.placements as placement
  join public.opportunities as opportunity
    on opportunity.organization_id = placement.organization_id
    and opportunity.id = placement.opportunity_id
  where placement.organization_id = p_org_id
    and placement.id = p_placement_id
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
      or (
        v_actor.actor_role = 'salesperson'
        and v_actor.actor_membership_id in (
          placement.assigned_membership_id,
          opportunity.assigned_membership_id
        )
      )
    );
end
$$;

create function public.get_advertising_report_metrics(p_org_id uuid)
returns jsonb
language plpgsql
stable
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

  with visible_opportunities as (
    select opportunity.*
    from public.opportunities as opportunity
    where opportunity.organization_id = p_org_id
      and (
        v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
        or (
          v_actor.actor_role = 'salesperson'
          and opportunity.assigned_membership_id = v_actor.actor_membership_id
        )
      )
  ),
  visible_placements as (
    select placement.*
    from public.placements as placement
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where placement.organization_id = p_org_id
      and placement.status in ('held', 'reserved', 'confirmed', 'completed')
      and (
        v_actor.actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
        or (
          v_actor.actor_role = 'salesperson'
          and v_actor.actor_membership_id in (
            placement.assigned_membership_id,
            opportunity.assigned_membership_id
          )
        )
      )
  ),
  visible_advertisers as (
    select advertiser.*
    from public.advertisers as advertiser
    where advertiser.organization_id = p_org_id
      and (
        v_actor.actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
        or exists (
          select 1 from visible_opportunities as opportunity
          where opportunity.advertiser_id = advertiser.id
        )
        or exists (
          select 1 from visible_placements as placement
          where placement.advertiser_id = advertiser.id
        )
      )
  )
  select pg_catalog.jsonb_build_object(
    'total_advertisers', case when v_actor.actor_role = 'designer' then 0
      else (select pg_catalog.count(*) from visible_advertisers) end,
    'active_advertisers', case when v_actor.actor_role = 'designer' then 0
      else (select pg_catalog.count(*) from visible_advertisers
        where status = 'active') end,
    'reserved_revenue_cents', case
      when v_actor.actor_role = 'designer' then null
      else (select coalesce(pg_catalog.sum(sale_price_cents), 0)
        from visible_placements) end,
    'opportunity_stages', case
      when v_actor.actor_role in ('finance', 'designer') then '{}'::jsonb
      else coalesce((
        select pg_catalog.jsonb_object_agg(stage::text, stage_count)
        from (
          select stage, pg_catalog.count(*) as stage_count
          from visible_opportunities group by stage
        ) as stage_totals
      ), '{}'::jsonb) end
  ) into v_result;
  return v_result;
end
$$;

revoke all on function
  public.get_advertisers(uuid, text, integer),
  public.get_advertiser_detail(uuid, uuid),
  public.get_advertiser_edit_context(uuid, uuid),
  public.get_campaign_advertiser_options(uuid),
  public.get_campaign_placement_context(uuid, uuid),
  public.get_artwork_workspace_advertising_context(uuid),
  public.get_artwork_placement_context(uuid, uuid),
  public.get_advertising_report_metrics(uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_advertisers(uuid, text, integer),
  public.get_advertiser_detail(uuid, uuid),
  public.get_advertiser_edit_context(uuid, uuid),
  public.get_campaign_advertiser_options(uuid),
  public.get_campaign_placement_context(uuid, uuid),
  public.get_artwork_workspace_advertising_context(uuid),
  public.get_artwork_placement_context(uuid, uuid),
  public.get_advertising_report_metrics(uuid)
to authenticated;

drop policy if exists advertisers_select_internal on public.advertisers;
drop policy if exists contacts_select_internal on public.advertiser_contacts;
drop policy if exists locations_select_internal on public.advertiser_locations;
drop policy if exists opportunities_select_internal on public.opportunities;
drop policy if exists placements_select_internal on public.placements;

revoke select on table
  public.advertisers,
  public.advertiser_contacts,
  public.advertiser_locations,
  public.opportunities,
  public.placements
from authenticated;

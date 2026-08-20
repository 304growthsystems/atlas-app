-- Link an existing eligible Opportunity to the established reservation
-- transaction while preserving the legacy signature for advertisers without
-- an eligible active Opportunity.

create function public.enforce_one_active_renewal_placement()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.opportunity_id is null
    or new.status not in ('held', 'reserved', 'confirmed')
    or not exists (
      select 1 from public.opportunities as opportunity
      where opportunity.organization_id = new.organization_id
        and opportunity.id = new.opportunity_id
        and opportunity.renewal_source_campaign_id is not null
    )
  then
    return new;
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'active_renewal_placement:' || new.organization_id::text || ':' ||
    new.opportunity_id::text, 0
  ));
  if exists (
    select 1 from public.placements as placement
    where placement.organization_id = new.organization_id
      and placement.opportunity_id = new.opportunity_id
      and placement.status in ('held', 'reserved', 'confirmed')
      and placement.id <> new.id
  ) then
    raise exception using errcode = '23505',
      message = 'RENEWAL_PLACEMENT_ALREADY_ACTIVE';
  end if;
  return new;
end
$$;

alter function public.enforce_one_active_renewal_placement() owner to postgres;
revoke all on function public.enforce_one_active_renewal_placement()
  from public, anon, authenticated, service_role;
create trigger placements_enforce_one_active_renewal
before insert or update of organization_id, opportunity_id, status
on public.placements
for each row execute function public.enforce_one_active_renewal_placement();

alter function public.get_campaign_sale_detail(uuid, uuid)
  rename to get_campaign_sale_detail_unredacted_legacy;
revoke all on function public.get_campaign_sale_detail_unredacted_legacy(uuid, uuid)
  from public, anon, authenticated, service_role;

create function public.get_campaign_sale_detail(
  p_org_id uuid,
  p_campaign_id uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_result jsonb;
begin
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  v_result := public.get_campaign_sale_detail_unredacted_legacy(
    p_org_id, p_campaign_id
  );
  if v_result is not null and v_actor.actor_role not in (
    'owner', 'administrator', 'finance'
  ) then
    v_result := pg_catalog.jsonb_set(
      v_result,
      '{campaign,estimated_printing_cost_cents}',
      'null'::jsonb
    );
    v_result := pg_catalog.jsonb_set(
      v_result,
      '{campaign,estimated_postage_cost_cents}',
      'null'::jsonb
    );
  end if;
  return v_result;
end
$$;

alter function public.get_campaign_sale_detail(uuid, uuid) owner to postgres;
revoke all on function public.get_campaign_sale_detail(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.get_campaign_sale_detail(uuid, uuid)
  to authenticated;

create table public.reservation_opportunity_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  placement_id uuid not null,
  opportunity_id uuid not null,
  actor_membership_id uuid not null,
  campaign_slot_id uuid not null,
  advertiser_id uuid not null,
  sale_price_cents bigint not null,
  opportunity_key text not null,
  request_fingerprint_sha256_checksum text not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  primary key (organization_id, operation_id),
  foreign key (organization_id, placement_id)
    references public.placements(organization_id, id),
  foreign key (organization_id, opportunity_id)
    references public.opportunities(organization_id, id),
  foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  foreign key (organization_id, campaign_slot_id)
    references public.campaign_slots(organization_id, id),
  foreign key (organization_id, advertiser_id)
    references public.advertisers(organization_id, id),
  unique (organization_id, placement_id),
  unique (organization_id, opportunity_id),
  check (sale_price_cents between 0 and 100000000000),
  check (opportunity_key ~ '^cc1_[0-9a-f]{64}$'),
  check (request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$')
);

alter table public.reservation_opportunity_operations owner to postgres;
alter table public.reservation_opportunity_operations enable row level security;
revoke all on table public.reservation_opportunity_operations
  from public, anon, authenticated, service_role;

create function public.reject_reservation_opportunity_operation_mutation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  raise exception using errcode = '55000', message = 'RESERVATION_OPERATION_IMMUTABLE';
end
$$;

alter function public.reject_reservation_opportunity_operation_mutation()
  owner to postgres;
revoke all on function public.reject_reservation_opportunity_operation_mutation()
  from public, anon, authenticated, service_role;
create trigger reservation_opportunity_operations_reject_mutation
before update or delete on public.reservation_opportunity_operations
for each row execute function public.reject_reservation_opportunity_operation_mutation();

create function public.get_campaign_reservation_opportunities(
  p_org_id uuid,
  p_campaign_id uuid
)
returns table(
  opportunity_key text,
  advertiser_key text,
  advertiser_name text,
  stage public.opportunity_stage,
  assigned_owner_name text,
  source_campaign_name text,
  is_renewal boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_actor record;
begin
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  if v_actor.actor_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson'
  ) then
    return;
  end if;
  if p_campaign_id is null or not exists (
    select 1 from public.campaigns as campaign
    where campaign.organization_id = p_org_id
      and campaign.id = p_campaign_id
      and campaign.status = 'selling'
  ) then
    return;
  end if;

  return query
  select
    public.command_center_key(p_org_id, 'renewal_opportunity', opportunity.id::text),
    public.command_center_key(
      p_org_id, 'reservation_advertiser', advertiser.id::text
    ),
    public.command_center_safe_label(advertiser.name),
    opportunity.stage,
    public.command_center_safe_label(coalesce(
      profile.display_name,
      pg_catalog.split_part(profile.normalized_email, '@', 1)
    )),
    case when opportunity.renewal_source_campaign_id is null then null
      else public.command_center_safe_label(source_campaign.name) end,
    opportunity.renewal_source_campaign_id is not null
  from public.opportunities as opportunity
  join public.advertisers as advertiser
    on advertiser.organization_id = opportunity.organization_id
    and advertiser.id = opportunity.advertiser_id
    and advertiser.status = 'active'
  join public.organization_memberships as membership
    on membership.organization_id = opportunity.organization_id
    and membership.id = opportunity.assigned_membership_id
    and membership.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  left join public.campaigns as source_campaign
    on source_campaign.organization_id = opportunity.organization_id
    and source_campaign.id = opportunity.renewal_source_campaign_id
  where opportunity.organization_id = p_org_id
    and opportunity.stage in (
      'new_lead', 'contacted', 'follow_up', 'interested',
      'proposal_sent', 'renewal_due'
    )
    and (opportunity.campaign_id is null or opportunity.campaign_id = p_campaign_id)
    and (
      v_actor.actor_role <> 'salesperson'
      or opportunity.assigned_membership_id = v_actor.actor_membership_id
    )
    and public.command_center_safe_label(advertiser.name) is not null
    and public.command_center_safe_label(coalesce(
      profile.display_name,
      pg_catalog.split_part(profile.normalized_email, '@', 1)
    )) is not null
    and (
      opportunity.renewal_source_campaign_id is null
      or public.command_center_safe_label(source_campaign.name) is not null
    )
  order by advertiser.name, opportunity.created_at, opportunity.id;
end
$$;

alter function public.get_campaign_reservation_opportunities(uuid, uuid)
  owner to postgres;
revoke all on function public.get_campaign_reservation_opportunities(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.get_campaign_reservation_opportunities(uuid, uuid)
  to authenticated;

-- Serialize renewal creation with reservation decisions for the same advertiser.
-- The existing lineage trigger is the narrowest shared write boundary.
create or replace function public.enforce_opportunity_renewal_lineage()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (
    new.renewal_source_campaign_id is distinct from old.renewal_source_campaign_id
    or new.renewal_source_placement_id is distinct from old.renewal_source_placement_id
  ) then
    raise exception using errcode = '55000', message = 'RENEWAL_LINEAGE_IMMUTABLE';
  end if;
  if new.renewal_source_placement_id is not null then
    if tg_op = 'INSERT' then
      perform 1
      from public.advertisers as advertiser
      where advertiser.organization_id = new.organization_id
        and advertiser.id = new.advertiser_id
      for update;
      if not found then
        raise exception using errcode = '55000', message = 'RENEWAL_LINEAGE_INVALID';
      end if;
    end if;
    if not exists (
      select 1
      from public.placements as placement
      where placement.organization_id = new.organization_id
        and placement.id = new.renewal_source_placement_id
        and placement.campaign_id = new.renewal_source_campaign_id
        and placement.advertiser_id = new.advertiser_id
        and placement.status = 'completed'
    ) then
      raise exception using errcode = '55000', message = 'RENEWAL_LINEAGE_INVALID';
    end if;
  end if;
  return new;
end
$$;

alter function public.enforce_opportunity_renewal_lineage() owner to postgres;
revoke all on function public.enforce_opportunity_renewal_lineage()
  from public, anon, authenticated, service_role;

drop function public.get_active_renewal_opportunities(uuid, integer);
create function public.get_active_renewal_opportunities(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  opportunity_key text,
  advertiser_name text,
  source_campaign_name text,
  stage public.opportunity_stage,
  next_follow_up_on date,
  assigned_owner_name text,
  campaign_key text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_actor record;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'RENEWAL_PIPELINE_INVALID';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  if v_actor.actor_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson'
  ) then
    return;
  end if;
  return query
  select
    public.command_center_key(
      p_org_id, 'renewal_opportunity', opportunity.id::text
    ),
    public.command_center_safe_label(advertiser.name),
    public.command_center_safe_label(source_campaign.name),
    opportunity.stage,
    opportunity.next_follow_up_on,
    public.command_center_safe_label(coalesce(
      profile.display_name,
      pg_catalog.split_part(profile.normalized_email, '@', 1)
    )),
    case when opportunity.stage = 'reserved' then
      public.command_center_navigation_key(
        p_org_id, 'campaign', opportunity.campaign_id
      )
      else null end
  from public.opportunities as opportunity
  join public.advertisers as advertiser
    on advertiser.organization_id = opportunity.organization_id
    and advertiser.id = opportunity.advertiser_id
  join public.campaigns as source_campaign
    on source_campaign.organization_id = opportunity.organization_id
    and source_campaign.id = opportunity.renewal_source_campaign_id
  join public.organization_memberships as membership
    on membership.organization_id = opportunity.organization_id
    and membership.id = opportunity.assigned_membership_id
  join public.profiles as profile on profile.id = membership.user_id
  where opportunity.organization_id = p_org_id
    and opportunity.renewal_source_campaign_id is not null
    and opportunity.stage not in ('won', 'lost')
    and (
      v_actor.actor_role <> 'salesperson'
      or opportunity.assigned_membership_id = v_actor.actor_membership_id
    )
    and public.command_center_safe_label(advertiser.name) is not null
    and public.command_center_safe_label(source_campaign.name) is not null
    and (opportunity.stage <> 'reserved' or exists (
      select 1 from public.campaigns as target_campaign
      where target_campaign.organization_id = opportunity.organization_id
        and target_campaign.id = opportunity.campaign_id
    ))
  order by opportunity.next_follow_up_on, opportunity.created_at, opportunity.id
  limit p_limit;
end
$$;

alter function public.get_active_renewal_opportunities(uuid, integer)
  owner to postgres;
revoke all on function public.get_active_renewal_opportunities(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_active_renewal_opportunities(uuid, integer)
  to authenticated;

create function public.resolve_renewal_campaign_navigation(
  p_org_id uuid,
  p_campaign_key text
)
returns table(campaign_id uuid)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_actor record;
begin
  if p_campaign_key is null or p_campaign_key !~ '^ccn1_[0-9a-f]{64}$' then
    raise exception using errcode = '22023', message = 'RENEWAL_PIPELINE_INVALID';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  if v_actor.actor_role not in (
    'owner', 'administrator', 'sales_manager', 'salesperson'
  ) then
    return;
  end if;
  return query
  select opportunity.campaign_id
  from public.opportunities as opportunity
  join public.campaigns as campaign
    on campaign.organization_id = opportunity.organization_id
    and campaign.id = opportunity.campaign_id
  where opportunity.organization_id = p_org_id
    and opportunity.renewal_source_campaign_id is not null
    and opportunity.stage = 'reserved'
    and public.command_center_navigation_key(
      p_org_id, 'campaign', opportunity.campaign_id
    ) = p_campaign_key
    and (
      v_actor.actor_role <> 'salesperson'
      or opportunity.assigned_membership_id = v_actor.actor_membership_id
    )
  limit 1;
end
$$;

alter function public.resolve_renewal_campaign_navigation(uuid, text)
  owner to postgres;
revoke all on function public.resolve_renewal_campaign_navigation(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.resolve_renewal_campaign_navigation(uuid, text)
  to authenticated;

create function public.reserve_campaign_slot_authoritative(
  p_org_id uuid,
  p_slot_id uuid,
  p_advertiser_id uuid,
  p_sale_price_cents bigint,
  p_opportunity_key text,
  p_operation_id uuid
)
returns table(placement_id uuid, campaign_id uuid, replayed boolean)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_actor_membership public.organization_memberships%rowtype;
  v_campaign_slot public.campaign_slots%rowtype;
  v_campaign public.campaigns%rowtype;
  v_advertiser public.advertisers%rowtype;
  v_opportunity public.opportunities%rowtype;
  v_assigned_membership public.organization_memberships%rowtype;
  v_assigned_user_id uuid;
  v_expected_assigned_membership_id uuid;
  v_opportunity_id uuid;
  v_placement_id uuid;
  v_previous_stage public.opportunity_stage;
  v_fingerprint text;
  v_existing record;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_slot_id is null or p_advertiser_id is null
    or p_sale_price_cents not between 0 and 100000000000
    or (p_opportunity_key is not null
      and p_opportunity_key !~ '^cc1_[0-9a-f]{64}$')
    or ((p_opportunity_key is null) <> (p_operation_id is null))
  then
    raise exception using errcode = '22023', message = 'INVALID_RESERVATION';
  end if;

  select membership.* into v_actor_membership
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = p_org_id
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager', 'salesperson'
    )
  order by membership.id
  limit 1;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_actor_membership.role = 'salesperson' and p_opportunity_key is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if p_operation_id is not null then
    v_fingerprint := pg_catalog.encode(extensions.digest(
      pg_catalog.convert_to(pg_catalog.jsonb_build_array(
        'reservation-opportunity-v1', p_slot_id, p_advertiser_id,
        p_sale_price_cents, p_opportunity_key
      )::text, 'UTF8'), 'sha256'), 'hex');
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      'reservation_opportunity_operation:' || p_org_id::text || ':' ||
      p_operation_id::text, 0
    ));
    select operation.*, placement.campaign_id into v_existing
    from public.reservation_opportunity_operations as operation
    join public.placements as placement
      on placement.organization_id = operation.organization_id
      and placement.id = operation.placement_id
    where operation.organization_id = p_org_id
      and operation.operation_id = p_operation_id
    for update of operation;
    if found then
      perform 1 from public.organizations as organization
      where organization.id = p_org_id and organization.status = 'active'
      for update;
      if not found then
        raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
      end if;
      perform 1 from public.profiles as profile
      where profile.id = v_user_id
        and profile.status = 'active'
        and profile.active_organization_id = p_org_id
      for update;
      if not found then
        raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
      end if;
      select membership.* into v_actor_membership
      from public.organization_memberships as membership
      where membership.organization_id = p_org_id
        and membership.id = v_actor_membership.id
        and membership.user_id = v_user_id
        and membership.status = 'active'
        and membership.role in (
          'owner', 'administrator', 'sales_manager', 'salesperson'
        )
      for update;
      if not found
        or (v_actor_membership.role = 'salesperson'
          and v_existing.actor_membership_id <> v_actor_membership.id)
      then
        raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
      end if;
      if v_existing.campaign_slot_id is distinct from p_slot_id
        or v_existing.advertiser_id is distinct from p_advertiser_id
        or v_existing.sale_price_cents is distinct from p_sale_price_cents
        or v_existing.opportunity_key is distinct from p_opportunity_key
        or v_existing.request_fingerprint_sha256_checksum is distinct from v_fingerprint
      then
        raise exception using errcode = '55000', message = 'RESERVATION_OPERATION_CONFLICT';
      end if;
      return query select v_existing.placement_id, v_existing.campaign_id, true;
      return;
    end if;
  end if;

  if p_opportunity_key is not null then
    select opportunity.* into v_opportunity
    from public.opportunities as opportunity
    where opportunity.organization_id = p_org_id
      and public.command_center_key(
        p_org_id, 'renewal_opportunity', opportunity.id::text
      ) = p_opportunity_key
    limit 1;
    if not found then
      raise exception using errcode = '55000', message = 'RESERVATION_OPPORTUNITY_STALE';
    end if;
    v_expected_assigned_membership_id := v_opportunity.assigned_membership_id;
    select membership.user_id into v_assigned_user_id
    from public.organization_memberships as membership
    where membership.organization_id = p_org_id
      and membership.id = v_expected_assigned_membership_id;
    if not found then
      raise exception using errcode = '55000', message = 'RESERVATION_OPPORTUNITY_STALE';
    end if;
  else
    v_assigned_user_id := v_user_id;
    v_expected_assigned_membership_id := v_actor_membership.id;
  end if;

  perform 1 from public.organizations as organization
  where organization.id = p_org_id and organization.status = 'active'
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  perform 1
  from public.profiles as profile
  where profile.id in (v_user_id, v_assigned_user_id)
  order by profile.id
  for update;
  perform 1
  from public.organization_memberships as membership
  where membership.organization_id = p_org_id
    and membership.id in (
      v_actor_membership.id, v_expected_assigned_membership_id
    )
  order by membership.id
  for update;

  perform 1 from public.profiles as profile
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_organization_id = p_org_id;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select membership.* into v_actor_membership
  from public.organization_memberships as membership
  where membership.organization_id = p_org_id
    and membership.id = v_actor_membership.id
    and membership.user_id = v_user_id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager', 'salesperson'
    );
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select membership.* into v_assigned_membership
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  where membership.organization_id = p_org_id
    and membership.id = v_expected_assigned_membership_id
    and membership.user_id = v_assigned_user_id
    and membership.status = 'active';
  if not found then
    raise exception using errcode = '55000', message = 'RESERVATION_OPPORTUNITY_STALE';
  end if;
  if v_actor_membership.role = 'salesperson'
    and v_assigned_membership.id <> v_actor_membership.id
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select slot.* into v_campaign_slot
  from public.campaign_slots as slot
  where slot.organization_id = p_org_id and slot.id = p_slot_id;
  if not found then
    raise exception using errcode = '22023', message = 'INVALID_RESERVATION';
  end if;
  select campaign.* into v_campaign
  from public.campaigns as campaign
  join public.organizations as organization
    on organization.id = campaign.organization_id and organization.status = 'active'
  where campaign.organization_id = p_org_id
    and campaign.id = v_campaign_slot.campaign_id
  for update of campaign;
  if not found then
    raise exception using errcode = '22023', message = 'INVALID_RESERVATION';
  end if;
  select slot.* into v_campaign_slot
  from public.campaign_slots as slot
  where slot.organization_id = p_org_id
    and slot.id = p_slot_id
    and slot.campaign_id = v_campaign.id
  for update;
  if not found then
    raise exception using errcode = '22023', message = 'INVALID_RESERVATION';
  end if;
  select advertiser.* into v_advertiser
  from public.advertisers as advertiser
  where advertiser.organization_id = p_org_id
    and advertiser.id = p_advertiser_id
    and advertiser.status = 'active'
  for update;
  if not found then
    raise exception using errcode = '22023', message = 'INVALID_RESERVATION';
  end if;

  if v_campaign.status <> 'selling'
    or v_campaign_slot.status <> 'available'
    or v_campaign_slot.standard_price_cents < 0
    or exists (
      select 1 from public.placements as placement
      where placement.organization_id = p_org_id
        and placement.campaign_slot_id = v_campaign_slot.id
        and placement.status in ('held', 'reserved', 'confirmed')
    )
  then
    raise exception using errcode = '55000', message = 'RESERVATION_UNAVAILABLE';
  end if;
  if v_campaign.category_exclusivity_enabled
    and v_advertiser.category is not null
    and exists (
      select 1 from public.placements as placement
      where placement.organization_id = p_org_id
        and placement.campaign_id = v_campaign.id
        and placement.status in ('held', 'reserved', 'confirmed')
        and pg_catalog.lower(pg_catalog.btrim(placement.category)) =
          pg_catalog.lower(pg_catalog.btrim(v_advertiser.category))
        and placement.advertiser_id <> v_advertiser.id
    )
  then
    raise exception using errcode = '55000', message = 'CATEGORY_CONFLICT';
  end if;

  if p_opportunity_key is null then
    if exists (
      select 1
      from public.opportunities as opportunity
      join public.organization_memberships as membership
        on membership.organization_id = opportunity.organization_id
        and membership.id = opportunity.assigned_membership_id
        and membership.status = 'active'
      join public.profiles as profile
        on profile.id = membership.user_id and profile.status = 'active'
      where opportunity.organization_id = p_org_id
        and opportunity.advertiser_id = p_advertiser_id
        and opportunity.stage in (
          'new_lead', 'contacted', 'follow_up', 'interested',
          'proposal_sent', 'renewal_due'
        )
        and (opportunity.campaign_id is null
          or opportunity.campaign_id = v_campaign.id)
    ) then
      raise exception using errcode = '55000', message = 'RESERVATION_OPPORTUNITY_REQUIRED';
    end if;
    insert into public.opportunities as opportunity(
      organization_id, advertiser_id, campaign_id, assigned_membership_id,
      stage, estimated_value_cents
    ) values (
      p_org_id, v_advertiser.id, v_campaign.id, v_actor_membership.id,
      'reserved', p_sale_price_cents
    ) returning opportunity.id into v_opportunity_id;
    insert into public.audit_events(
      organization_id, actor_user_id, event_type, entity_type, entity_id, details
    ) values (
      p_org_id, v_user_id, 'opportunity.created', 'opportunity', v_opportunity_id,
      pg_catalog.jsonb_build_object('stage', 'reserved', 'campaign_id', v_campaign.id)
    );
    v_assigned_membership := v_actor_membership;
  else
    select opportunity.* into v_opportunity
    from public.opportunities as opportunity
    where opportunity.organization_id = p_org_id
      and public.command_center_key(
        p_org_id, 'renewal_opportunity', opportunity.id::text
      ) = p_opportunity_key
    limit 1
    for update;
    if not found
      or v_opportunity.advertiser_id <> p_advertiser_id
      or v_opportunity.assigned_membership_id <>
        v_expected_assigned_membership_id
      or v_opportunity.stage not in (
        'new_lead', 'contacted', 'follow_up', 'interested',
        'proposal_sent', 'renewal_due'
      )
      or (v_opportunity.campaign_id is not null
        and v_opportunity.campaign_id <> v_campaign.id)
    then
      raise exception using errcode = '55000', message = 'RESERVATION_OPPORTUNITY_STALE';
    end if;
    v_opportunity_id := v_opportunity.id;
    v_previous_stage := v_opportunity.stage;
  end if;

  insert into public.placements as placement(
    organization_id, campaign_id, campaign_slot_id, advertiser_id,
    opportunity_id, assigned_membership_id, status, sale_price_cents,
    currency, category
  ) values (
    p_org_id, v_campaign.id, v_campaign_slot.id, v_advertiser.id,
    v_opportunity_id, v_assigned_membership.id, 'reserved', p_sale_price_cents,
    v_campaign.currency, v_advertiser.category
  ) returning placement.id into v_placement_id;

  if p_opportunity_key is not null then
    update public.opportunities as opportunity
    set campaign_id = v_campaign.id,
      stage = 'reserved',
      estimated_value_cents = p_sale_price_cents
    where opportunity.organization_id = p_org_id
      and opportunity.id = v_opportunity_id;
    insert into public.audit_events(
      organization_id, actor_user_id, event_type, entity_type, entity_id, details
    ) values (
      p_org_id, v_user_id, 'opportunity.status_changed', 'opportunity',
      v_opportunity_id, pg_catalog.jsonb_build_object(
        'campaign_id', v_campaign.id,
        'placement_id', v_placement_id,
        'old_status', v_previous_stage,
        'new_status', 'reserved'
      )
    );
  end if;

  update public.campaign_slots as slot
  set status = 'reserved', updated_at = pg_catalog.now()
  where slot.organization_id = p_org_id and slot.id = v_campaign_slot.id;
  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (
    p_org_id, v_user_id, 'placement.created', 'placement', v_placement_id,
    pg_catalog.jsonb_build_object('status', 'reserved', 'slot_id', v_campaign_slot.id)
  );
  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (
    p_org_id, v_user_id, 'slot.reserved', 'campaign_slot', v_campaign_slot.id,
    pg_catalog.jsonb_build_object(
      'placement_id', v_placement_id,
      'advertiser_id', v_advertiser.id,
      'sale_price_cents', p_sale_price_cents
    )
  );
  if p_operation_id is not null then
    insert into public.reservation_opportunity_operations(
      organization_id, operation_id, placement_id, opportunity_id,
      actor_membership_id, campaign_slot_id, advertiser_id, sale_price_cents,
      opportunity_key, request_fingerprint_sha256_checksum
    ) values (
      p_org_id, p_operation_id, v_placement_id, v_opportunity_id,
      v_actor_membership.id, v_campaign_slot.id, v_advertiser.id,
      p_sale_price_cents, p_opportunity_key, v_fingerprint
    );
  end if;
  return query select v_placement_id, v_campaign.id, false;
exception
  when unique_violation then
    raise exception using errcode = '40001', message = 'RESERVATION_CONCURRENT_STATE_CHANGE';
  when serialization_failure or deadlock_detected then
    raise exception using errcode = '40001', message = 'RESERVATION_CONCURRENT_STATE_CHANGE';
end
$$;

alter function public.reserve_campaign_slot_authoritative(uuid,uuid,uuid,bigint,text,uuid)
  owner to postgres;
revoke all on function public.reserve_campaign_slot_authoritative(uuid,uuid,uuid,bigint,text,uuid)
  from public, anon, authenticated, service_role;

create or replace function public.reserve_campaign_slot(
  org_id uuid,
  slot_id uuid,
  advertiser_id uuid,
  sale_price_cents bigint
)
returns table(placement_id uuid, campaign_id uuid)
language sql
volatile
security definer
set search_path = ''
as $$
  select result.placement_id, result.campaign_id
  from public.reserve_campaign_slot_authoritative(
    org_id, slot_id, advertiser_id, sale_price_cents, null, null
  ) as result;
$$;

alter function public.reserve_campaign_slot(uuid,uuid,uuid,bigint) owner to postgres;
revoke all on function public.reserve_campaign_slot(uuid,uuid,uuid,bigint)
  from public, anon, authenticated, service_role;
grant execute on function public.reserve_campaign_slot(uuid,uuid,uuid,bigint)
  to authenticated;

create function public.reserve_campaign_slot(
  org_id uuid,
  slot_id uuid,
  advertiser_key text,
  sale_price_cents bigint,
  opportunity_key text,
  operation_id uuid
)
returns table(placement_id uuid, campaign_id uuid, replayed boolean)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare v_advertiser_id uuid;
begin
  if advertiser_key is null
    or advertiser_key !~ '^cc1_[0-9a-f]{64}$'
  then
    raise exception using errcode = '22023', message = 'INVALID_RESERVATION';
  end if;
  select advertiser.id into v_advertiser_id
  from public.advertisers as advertiser
  where advertiser.organization_id = org_id
    and advertiser.status = 'active'
    and public.command_center_key(
      org_id, 'reservation_advertiser', advertiser.id::text
    ) = advertiser_key
  limit 1;
  if not found then
    raise exception using errcode = '22023', message = 'INVALID_RESERVATION';
  end if;
  return query
  select result.placement_id, result.campaign_id, result.replayed
  from public.reserve_campaign_slot_authoritative(
    org_id, slot_id, v_advertiser_id, sale_price_cents, opportunity_key,
    operation_id
  ) as result;
end
$$;

alter function public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid)
  owner to postgres;
revoke all on function public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid)
  to authenticated;

comment on function public.get_campaign_reservation_opportunities(uuid,uuid) is
  'Returns role-scoped, opaque eligible Opportunity choices for one selected-Organization Campaign.';
comment on function public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid) is
  'Reserves one slot against one authoritatively revalidated active Opportunity.';

-- Won-Sale onboarding visibility and explicit existing-Service reconciliation.

create table public.won_sale_existing_service_links (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  opportunity_id uuid not null,
  decision_id uuid not null,
  service_definition_id uuid not null,
  client_id uuid not null,
  client_service_id uuid not null,
  won_opportunity_version bigint not null check (won_opportunity_version > 0),
  linked_by_user_id uuid not null references auth.users(id),
  linked_by_membership_id uuid not null,
  linked_by_assignment_id uuid,
  linked_by_relationship_id uuid,
  linked_by_provider_organization_id uuid,
  linked_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint won_sale_existing_service_links_org_id_key unique (organization_id,id),
  constraint won_sale_existing_service_links_event_lineage_key unique (
    organization_id,id,opportunity_id,decision_id,service_definition_id
  ),
  constraint won_sale_existing_service_links_opportunity_service_key unique (
    organization_id,opportunity_id,service_definition_id
  ),
  constraint won_sale_existing_service_links_decision_service_fk foreign key (
    organization_id,decision_id,service_definition_id,opportunity_id,client_id
  ) references public.won_sale_onboarding_decision_services(
    organization_id,decision_id,service_definition_id,opportunity_id,client_id
  ),
  constraint won_sale_existing_service_links_client_service_fk foreign key (
    organization_id,client_service_id,client_id,service_definition_id
  ) references public.client_services(
    organization_id,id,client_id,service_definition_id
  ),
  constraint won_sale_existing_service_links_actor_fk foreign key (
    organization_id,linked_by_membership_id
  ) references public.organization_memberships(organization_id,id),
  constraint won_sale_existing_service_links_assignment_fk foreign key (
    linked_by_assignment_id,linked_by_relationship_id,
    linked_by_provider_organization_id,organization_id
  ) references public.managed_service_operator_assignments(
    id,relationship_id,provider_organization_id,client_organization_id
  ),
  constraint won_sale_existing_service_links_actor_lineage_check check (
    (linked_by_assignment_id is null and linked_by_relationship_id is null
      and linked_by_provider_organization_id is null)
    or (linked_by_assignment_id is not null and linked_by_relationship_id is not null
      and linked_by_provider_organization_id is not null)
  )
);

alter table public.won_sale_existing_service_links owner to postgres;
alter table public.won_sale_existing_service_links enable row level security;
revoke all on table public.won_sale_existing_service_links
from public,anon,authenticated,service_role;

create trigger won_sale_existing_service_links_reject_mutation
before update or delete on public.won_sale_existing_service_links
for each row execute function public.reject_won_sale_onboarding_evidence_mutation();

alter table public.won_sale_onboarding_events
  add column existing_service_link_id uuid,
  drop constraint won_sale_onboarding_events_shape_check,
  drop constraint won_sale_onboarding_events_event_type_check,
  add constraint won_sale_onboarding_events_event_type_check check (
    event_type in ('decision_recorded','service_handoff_completed','existing_service_linked')
  ),
  add constraint won_sale_onboarding_events_existing_service_link_fk foreign key (
    organization_id,existing_service_link_id,opportunity_id,decision_id,service_definition_id
  ) references public.won_sale_existing_service_links(
    organization_id,id,opportunity_id,decision_id,service_definition_id
  ),
  add constraint won_sale_onboarding_events_shape_check check (
    (event_type='decision_recorded' and handoff_id is null
      and existing_service_link_id is null and service_definition_id is null)
    or (event_type='service_handoff_completed' and handoff_id is not null
      and existing_service_link_id is null and service_definition_id is not null)
    or (event_type='existing_service_linked' and handoff_id is null
      and existing_service_link_id is not null and service_definition_id is not null)
  );

alter table public.won_sale_onboarding_operations
  drop constraint won_sale_onboarding_operations_operation_type_check,
  add constraint won_sale_onboarding_operations_operation_type_check check (
    operation_type in ('record_decision','complete_handoff','link_existing_service')
  );

create function public.won_sale_existing_service_link_key(uuid,uuid,uuid)
returns text language sql immutable security definer set search_path='' as $$
  select public.managed_service_opaque_key('won-sale-existing-service-link',$1,$2,$3)
$$;

create function public.won_sale_existing_client_service_key(uuid,uuid,uuid)
returns text language sql immutable security definer set search_path='' as $$
  select public.managed_service_opaque_key('won-sale-existing-client-service',$1,$2,$3)
$$;

create function public.won_sale_existing_service_link_result(jsonb,boolean)
returns table(
  opportunity_key text,service_code text,resolution_key text,
  client_service_status text,replayed boolean
)
language sql immutable security definer set search_path='' as $$
  select $1->>'opportunity_key',$1->>'service_code',$1->>'resolution_key',
    $1->>'client_service_status',$2
$$;

create function public.reject_won_sale_handoff_after_existing_link()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if exists (select 1 from public.won_sale_existing_service_links link
    where link.organization_id=new.organization_id
      and link.opportunity_id=new.opportunity_id
      and link.service_definition_id=new.service_definition_id) then
    raise exception using errcode='55000',message='WON_SALE_SERVICE_ALREADY_RESOLVED';
  end if;
  return new;
end
$$;

create trigger won_sale_handoffs_reject_existing_link
before insert on public.won_sale_service_handoffs
for each row execute function public.reject_won_sale_handoff_after_existing_link();

create function public.get_won_sale_existing_service_link_option(
  p_org_id uuid,p_opportunity_key text,p_service_key text
)
returns table(
  service_code text,service_name text,client_service_key text,
  client_service_status text,primary_owner_name text,started_on date,
  blocker_code text
)
language plpgsql volatile security definer set search_path='' as $$
declare v_sales record;v_delivery record;v_opportunity public.general_sales_opportunities;
begin
  if p_opportunity_key is null or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_service_key is null or p_service_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode='22023',message='WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_sales from public.resolve_general_sales_actor_context(p_org_id);
  select * into v_delivery from public.resolve_client_service_actor_context(p_org_id);
  if v_delivery.actor_user_id<>v_sales.actor_user_id
    or v_delivery.actor_membership_id<>v_sales.actor_membership_id
    or v_delivery.actor_role not in ('owner','administrator') then
    raise exception using errcode='42501',message='NOT_AUTHORIZED';
  end if;
  select opportunity.* into v_opportunity from public.general_sales_opportunities opportunity
  where opportunity.organization_id=p_org_id and opportunity.stage='won'
    and public.general_sales_opportunity_key(v_sales.actor_user_id,opportunity.id,p_org_id)=p_opportunity_key
    and public.won_sale_opportunity_is_visible(v_sales.effective_role,v_sales.is_managed,
      v_sales.actor_membership_id,v_sales.assignment_id,
      opportunity.owner_membership_id,opportunity.owner_assignment_id);
  if not found then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
  return query select selected.service_code_snapshot,selected.service_name_snapshot,
    public.won_sale_existing_client_service_key(v_sales.actor_user_id,client_service.id,p_org_id),
    client_service.status,public.command_center_safe_label(profile.display_name),
    client_service.started_on,
    case when handoff.id is not null or link.id is not null then 'service_already_resolved' else null end
  from public.won_sale_onboarding_decision_services selected
  join public.won_sale_onboarding_decisions decision
    on decision.organization_id=selected.organization_id and decision.id=selected.decision_id
    and decision.outcome='services_confirmed'
  join public.service_definitions service on service.organization_id=selected.organization_id
    and service.id=selected.service_definition_id and service.status='active'
  join public.client_services client_service on client_service.organization_id=selected.organization_id
    and client_service.client_id=selected.client_id
    and client_service.service_definition_id=selected.service_definition_id
    and client_service.status='active'
  join public.organization_memberships owner on owner.organization_id=client_service.organization_id
    and owner.id=client_service.primary_owner_membership_id
  join public.profiles profile on profile.id=owner.user_id
  left join public.won_sale_service_handoffs handoff on handoff.organization_id=selected.organization_id
    and handoff.opportunity_id=selected.opportunity_id and handoff.service_definition_id=selected.service_definition_id
  left join public.won_sale_existing_service_links link on link.organization_id=selected.organization_id
    and link.opportunity_id=selected.opportunity_id and link.service_definition_id=selected.service_definition_id
  where selected.organization_id=p_org_id and selected.opportunity_id=v_opportunity.id
    and selected.client_id=v_opportunity.client_id
    and public.general_sales_service_key(v_sales.actor_user_id,service.id,p_org_id)=p_service_key;
  if not found then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
end
$$;

create function public.link_won_sale_to_existing_client_service(
  p_org_id uuid,p_opportunity_key text,p_service_key text,
  p_client_service_key text,p_operation_id uuid,p_expected_won_version bigint
)
returns table(
  opportunity_key text,service_code text,resolution_key text,
  client_service_status text,replayed boolean
)
language plpgsql volatile security definer set search_path='' as $$
declare
  v_sales record;v_delivery record;v_opportunity public.general_sales_opportunities;
  v_decision public.won_sale_onboarding_decisions;
  v_selected public.won_sale_onboarding_decision_services;
  v_client_service public.client_services;v_link public.won_sale_existing_service_links;
  v_fingerprint text;v_snapshot jsonb;v_event_id uuid;
begin
  if p_opportunity_key is null or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_service_key is null or p_service_key !~ '^msp1_[0-9a-f]{64}$'
    or p_client_service_key is null or p_client_service_key !~ '^msp1_[0-9a-f]{64}$'
    or p_expected_won_version is null then
    raise exception using errcode='22023',message='WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_sales from public.resolve_general_sales_actor_context(p_org_id);
  select * into v_delivery from public.resolve_client_service_actor_context(p_org_id);
  if v_delivery.actor_user_id<>v_sales.actor_user_id
    or v_delivery.actor_membership_id<>v_sales.actor_membership_id
    or v_delivery.actor_role not in ('owner','administrator') then
    raise exception using errcode='42501',message='NOT_AUTHORIZED';
  end if;
  v_fingerprint:=public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.won-sale-existing-service-link.v1',p_opportunity_key,p_service_key,
    p_client_service_key,p_expected_won_version));
  v_snapshot:=public.claim_won_sale_onboarding_operation(p_org_id,p_operation_id,
    v_sales.actor_user_id,'link_existing_service',v_fingerprint);
  if v_snapshot is not null then
    return query select * from public.won_sale_existing_service_link_result(v_snapshot,true);
    return;
  end if;
  select opportunity.* into v_opportunity from public.general_sales_opportunities opportunity
  where opportunity.organization_id=p_org_id
    and public.general_sales_opportunity_key(v_sales.actor_user_id,opportunity.id,p_org_id)=p_opportunity_key
    and public.won_sale_opportunity_is_visible(v_sales.effective_role,v_sales.is_managed,
      v_sales.actor_membership_id,v_sales.assignment_id,
      opportunity.owner_membership_id,opportunity.owner_assignment_id)
  for update;
  if not found then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
  if v_opportunity.version<>p_expected_won_version then
    raise exception using errcode='40001',message='WON_SALE_ONBOARDING_STALE_VERSION';
  end if;
  if v_opportunity.stage<>'won' then
    raise exception using errcode='55000',message='WON_SALE_ONBOARDING_REQUIRES_WON';
  end if;
  select decision.* into v_decision from public.won_sale_onboarding_decisions decision
  where decision.organization_id=p_org_id and decision.opportunity_id=v_opportunity.id
    and decision.client_id=v_opportunity.client_id and decision.outcome='services_confirmed'
  for share;
  if not found then raise exception using errcode='55000',message='WON_SALE_ONBOARDING_DECISION_REQUIRED'; end if;
  select selected.* into v_selected
  from public.won_sale_onboarding_decision_services selected
  join public.service_definitions service on service.organization_id=selected.organization_id
    and service.id=selected.service_definition_id and service.status='active'
  where selected.organization_id=p_org_id and selected.decision_id=v_decision.id
    and selected.opportunity_id=v_opportunity.id and selected.client_id=v_opportunity.client_id
    and public.general_sales_service_key(v_sales.actor_user_id,service.id,p_org_id)=p_service_key
  for share of selected,service;
  if not found then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
  if exists(select 1 from public.won_sale_service_handoffs handoff
    where handoff.organization_id=p_org_id and handoff.opportunity_id=v_opportunity.id
      and handoff.service_definition_id=v_selected.service_definition_id)
    or exists(select 1 from public.won_sale_existing_service_links link
    where link.organization_id=p_org_id and link.opportunity_id=v_opportunity.id
      and link.service_definition_id=v_selected.service_definition_id) then
    raise exception using errcode='55000',message='WON_SALE_SERVICE_ALREADY_RESOLVED';
  end if;
  select client_service.* into v_client_service from public.client_services client_service
  where client_service.organization_id=p_org_id and client_service.client_id=v_opportunity.client_id
    and client_service.service_definition_id=v_selected.service_definition_id
    and client_service.status='active'
    and public.won_sale_existing_client_service_key(v_sales.actor_user_id,client_service.id,p_org_id)=p_client_service_key
  for share;
  if not found then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
  insert into public.won_sale_existing_service_links(
    organization_id,opportunity_id,decision_id,service_definition_id,client_id,
    client_service_id,won_opportunity_version,linked_by_user_id,linked_by_membership_id,
    linked_by_assignment_id,linked_by_relationship_id,linked_by_provider_organization_id
  ) values (p_org_id,v_opportunity.id,v_decision.id,v_selected.service_definition_id,
    v_opportunity.client_id,v_client_service.id,v_opportunity.version,v_sales.actor_user_id,
    v_sales.actor_membership_id,v_sales.assignment_id,v_sales.relationship_id,
    v_sales.provider_organization_id) returning * into v_link;
  insert into public.won_sale_onboarding_events(
    organization_id,opportunity_id,decision_id,existing_service_link_id,
    service_definition_id,actor_user_id,actor_membership_id,actor_assignment_id,event_type
  ) values (p_org_id,v_opportunity.id,v_decision.id,v_link.id,
    v_selected.service_definition_id,v_sales.actor_user_id,v_sales.actor_membership_id,
    v_sales.assignment_id,'existing_service_linked') returning id into v_event_id;
  v_snapshot:=pg_catalog.jsonb_build_object('opportunity_key',p_opportunity_key,
    'service_code',v_selected.service_code_snapshot,
    'resolution_key',public.won_sale_existing_service_link_key(v_sales.actor_user_id,v_link.id,p_org_id),
    'client_service_status',v_client_service.status);
  insert into public.won_sale_onboarding_operations(
    organization_id,operation_id,actor_user_id,opportunity_id,operation_type,
    request_fingerprint_sha256_checksum,event_id,result_snapshot
  ) values (p_org_id,p_operation_id,v_sales.actor_user_id,v_opportunity.id,
    'link_existing_service',v_fingerprint,v_event_id,v_snapshot);
  if v_sales.is_managed then
    insert into public.managed_service_events(event_kind,actor_user_id,
      provider_organization_id,client_organization_id,relationship_id,assignment_id,scope,action)
    values('delegated_mutation',v_sales.actor_user_id,v_sales.provider_organization_id,
      p_org_id,v_sales.relationship_id,v_sales.assignment_id,'service_delivery',
      'link_won_sale_to_existing_client_service');
  end if;
  return query select * from public.won_sale_existing_service_link_result(v_snapshot,false);
end
$$;

create function public.won_sale_onboarding_resolution_count(p_org_id uuid,p_decision_id uuid)
returns integer language sql stable security definer set search_path='' as $$
  select (select pg_catalog.count(*) from public.won_sale_service_handoffs h
    where h.organization_id=$1 and h.decision_id=$2)::integer
    +(select pg_catalog.count(*) from public.won_sale_existing_service_links l
    where l.organization_id=$1 and l.decision_id=$2)::integer
$$;

create or replace function public.get_won_sale_onboarding_status(
  p_org_id uuid,p_opportunity_key text
)
returns table(
  opportunity_key text,opportunity_title text,client_name text,won_version bigint,
  decision_key text,decision_outcome public.won_sale_onboarding_outcome,
  decision_recorded_at timestamptz,service_options jsonb,
  handoff_count integer,evaluation_complete boolean
)
language plpgsql volatile security definer set search_path='' as $$
declare v_actor record;v_opportunity public.general_sales_opportunities;
  v_decision public.won_sale_onboarding_decisions;
begin
  if p_opportunity_key is null or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode='22023',message='WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  select opportunity.* into v_opportunity from public.general_sales_opportunities opportunity
  where opportunity.organization_id=p_org_id and opportunity.stage='won'
    and public.general_sales_opportunity_key(v_actor.actor_user_id,opportunity.id,p_org_id)=p_opportunity_key
    and public.won_sale_opportunity_is_visible(v_actor.effective_role,v_actor.is_managed,
      v_actor.actor_membership_id,v_actor.assignment_id,
      opportunity.owner_membership_id,opportunity.owner_assignment_id);
  if not found or not exists(select 1 from public.general_sales_won_client_linkages linkage
    where linkage.organization_id=p_org_id and linkage.opportunity_id=v_opportunity.id
      and linkage.client_id=v_opportunity.client_id) then
    raise exception using errcode='42501',message='NOT_AUTHORIZED';
  end if;
  select decision.* into v_decision from public.won_sale_onboarding_decisions decision
  where decision.organization_id=p_org_id and decision.opportunity_id=v_opportunity.id;
  return query select p_opportunity_key,public.command_center_safe_label(v_opportunity.title),
    public.command_center_safe_label(client.name),v_opportunity.version,
    case when v_decision.id is null then null else public.won_sale_onboarding_decision_key(v_actor.actor_user_id,v_decision.id,p_org_id) end,
    v_decision.outcome,v_decision.recorded_at,
    coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'service_key',public.general_sales_service_key(v_actor.actor_user_id,service.id,p_org_id),
      'service_code',service.code,'service_name',public.command_center_safe_label(service.name),
      'was_suggested',exists(select 1 from public.general_sales_opportunity_service_interests interest
        where interest.organization_id=p_org_id and interest.opportunity_id=v_opportunity.id and interest.service_definition_id=service.id),
      'is_confirmed_sold',exists(select 1 from public.won_sale_onboarding_decision_services selected
        where selected.organization_id=p_org_id and selected.decision_id=v_decision.id and selected.service_definition_id=service.id),
      'handoff_completed',exists(select 1 from public.won_sale_service_handoffs handoff
        where handoff.organization_id=p_org_id and handoff.opportunity_id=v_opportunity.id and handoff.service_definition_id=service.id)
        or exists(select 1 from public.won_sale_existing_service_links link
        where link.organization_id=p_org_id and link.opportunity_id=v_opportunity.id and link.service_definition_id=service.id)
    ) order by pg_catalog.lower(service.name) collate "C",service.code)
    from public.service_definitions service where service.organization_id=p_org_id and service.status='active'),'[]'::jsonb),
    case when v_decision.id is null then 0 else public.won_sale_onboarding_resolution_count(p_org_id,v_decision.id) end,true
  from public.clients client where client.organization_id=p_org_id
    and client.id=v_opportunity.client_id and client.status='active';
  if not found then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
end
$$;

drop function public.get_managed_won_sale_onboarding_portfolio(uuid,integer);
create function public.get_managed_won_sale_onboarding_portfolio(
  p_org_id uuid,p_limit integer default 100
)
returns table(
  opportunity_key text,opportunity_title text,client_name text,won_version bigint,
  decision_outcome public.won_sale_onboarding_outcome,sold_service_count integer,
  handoff_count integer,attention_code text,operational_details_available boolean,
  evaluated_count integer,
  is_truncated boolean,evaluation_complete boolean
)
language plpgsql volatile security definer set search_path='' as $$
declare v_actor record;v_count integer;v_operational_details boolean;
  v_detail_required boolean;
begin
  if p_limit not between 1 and 200 then raise exception using errcode='22023',message='WON_SALE_ONBOARDING_INVALID_INPUT'; end if;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  v_operational_details:=v_actor.effective_role in ('owner','administrator')
    and public.has_selected_service_delivery_access(p_org_id);
  select pg_catalog.count(*)::integer into v_count
  from public.general_sales_opportunities opportunity
  join public.general_sales_won_client_linkages linkage on linkage.organization_id=opportunity.organization_id and linkage.opportunity_id=opportunity.id and linkage.client_id=opportunity.client_id
  left join public.won_sale_onboarding_decisions decision on decision.organization_id=opportunity.organization_id and decision.opportunity_id=opportunity.id
  where opportunity.organization_id=p_org_id and opportunity.stage='won'
    and public.won_sale_opportunity_is_visible(v_actor.effective_role,v_actor.is_managed,v_actor.actor_membership_id,v_actor.assignment_id,opportunity.owner_membership_id,opportunity.owner_assignment_id)
    and (decision.id is null or (decision.outcome='services_confirmed' and decision.sold_service_count>public.won_sale_onboarding_resolution_count(p_org_id,decision.id)));
  select exists(
    select 1 from public.general_sales_opportunities opportunity
    join public.general_sales_won_client_linkages linkage
      on linkage.organization_id=opportunity.organization_id
      and linkage.opportunity_id=opportunity.id and linkage.client_id=opportunity.client_id
    join public.won_sale_onboarding_decisions decision
      on decision.organization_id=opportunity.organization_id
      and decision.opportunity_id=opportunity.id and decision.outcome='services_confirmed'
    where opportunity.organization_id=p_org_id and opportunity.stage='won'
      and public.won_sale_opportunity_is_visible(v_actor.effective_role,v_actor.is_managed,
        v_actor.actor_membership_id,v_actor.assignment_id,
        opportunity.owner_membership_id,opportunity.owner_assignment_id)
      and decision.sold_service_count>public.won_sale_onboarding_resolution_count(p_org_id,decision.id)
  ) into v_detail_required;
  return query select public.general_sales_opportunity_key(v_actor.actor_user_id,opportunity.id,p_org_id),
    public.command_center_safe_label(opportunity.title),public.command_center_safe_label(client.name),
    opportunity.version,decision.outcome,coalesce(decision.sold_service_count,0),
    case when v_operational_details then case when decision.id is null then 0
      else public.won_sale_onboarding_resolution_count(p_org_id,decision.id) end end,
    case when decision.id is null then 'decision_required' else 'service_handoff_required' end,
    v_operational_details,v_count,v_count>p_limit,
    v_count<=p_limit and (v_operational_details or not v_detail_required)
  from public.general_sales_opportunities opportunity
  join public.general_sales_won_client_linkages linkage on linkage.organization_id=opportunity.organization_id and linkage.opportunity_id=opportunity.id and linkage.client_id=opportunity.client_id
  join public.clients client on client.organization_id=opportunity.organization_id and client.id=opportunity.client_id and client.status='active'
  left join public.won_sale_onboarding_decisions decision on decision.organization_id=opportunity.organization_id and decision.opportunity_id=opportunity.id
  where opportunity.organization_id=p_org_id and opportunity.stage='won'
    and public.won_sale_opportunity_is_visible(v_actor.effective_role,v_actor.is_managed,v_actor.actor_membership_id,v_actor.assignment_id,opportunity.owner_membership_id,opportunity.owner_assignment_id)
    and (decision.id is null or (decision.outcome='services_confirmed' and decision.sold_service_count>public.won_sale_onboarding_resolution_count(p_org_id,decision.id)))
  order by linkage.created_at,opportunity.id limit p_limit;
  if not found then return query select null::text,null::text,null::text,null::bigint,
    null::public.won_sale_onboarding_outcome,0,null::integer,null::text,
    v_operational_details,v_count,false,
    v_operational_details or not v_detail_required; end if;
end
$$;

create function public.get_provider_won_sale_onboarding_portfolio(
  p_limit integer default 100
)
returns table(
  item_key text,
  opportunity_title text,
  managed_client_name text,
  won_version bigint,
  decision_outcome public.won_sale_onboarding_outcome,
  attention_code text,
  operational_details_available boolean,
  sold_service_count integer,
  resolved_service_count integer,
  evaluated_relationship_count integer,
  evaluated_opportunity_count integer,
  is_applicable boolean,
  is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path='' as $$
declare
  v_user_id uuid:=auth.uid();
  v_provider_organization_id uuid;
  v_provider_membership_id uuid;
  v_provider_role public.organization_role;
begin
  if v_user_id is null then
    raise exception using errcode='28000',message='AUTH_REQUIRED';
  end if;
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode='22023',message='WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select provider.id,provider_membership.id,provider_membership.role
  into v_provider_organization_id,v_provider_membership_id,v_provider_role
  from public.profiles profile
  join public.organizations provider on provider.id=profile.active_organization_id
    and provider.status='active'
  join public.organization_memberships provider_membership
    on provider_membership.organization_id=provider.id
    and provider_membership.user_id=profile.id
    and provider_membership.status='active'
    and provider_membership.role<>'advertiser'
  where profile.id=v_user_id and profile.status='active'
    and profile.active_managed_service_assignment_id is null
  for share of profile,provider,provider_membership;
  if v_provider_organization_id is null or not exists(
    select 1
    from public.managed_service_operator_assignments assignment
    join public.managed_service_relationships relationship
      on relationship.id=assignment.relationship_id
      and relationship.provider_organization_id=assignment.provider_organization_id
      and relationship.client_organization_id=assignment.client_organization_id
      and relationship.status='active'
    join public.organizations client_organization
      on client_organization.id=relationship.client_organization_id
      and client_organization.status='active'
    join public.organization_memberships execution_membership
      on execution_membership.id=assignment.execution_membership_id
      and execution_membership.organization_id=relationship.client_organization_id
      and execution_membership.user_id=v_user_id
      and execution_membership.status='archived'
      and execution_membership.role=assignment.effective_role
    where assignment.operator_user_id=v_user_id
      and assignment.provider_organization_id=v_provider_organization_id
      and assignment.provider_membership_id=v_provider_membership_id
      and assignment.status='active'
      and assignment.scopes<@relationship.scopes
      and public.managed_service_role_permitted(v_provider_role,assignment.effective_role)
  ) then
    raise exception using errcode='42501',message='NOT_AUTHORIZED';
  end if;
  return query
  with scoped_relationships as materialized(
    select assignment.id actor_assignment_id,assignment.relationship_id,
      assignment.client_organization_id,assignment.effective_role,
      assignment.scopes assignment_scopes
    from public.managed_service_operator_assignments assignment
    where assignment.operator_user_id=v_user_id
      and assignment.provider_organization_id=v_provider_organization_id
      and assignment.provider_membership_id=v_provider_membership_id
      and assignment.status='active'
      and 'sales'=any(assignment.scopes)
      and assignment.effective_role in ('administrator','sales_manager','salesperson')
  ),authorized_relationships as materialized(
    select scoped.actor_assignment_id,scoped.client_organization_id,
      scoped.effective_role,
      'service_delivery'=any(scoped.assignment_scopes)
        and 'service_delivery'=any(relationship.scopes)
        as delivery_scope_present,
      'service_delivery'=any(scoped.assignment_scopes)
        and 'service_delivery'=any(relationship.scopes)
        and exists(select 1
          from public.organization_client_operations_entitlements entitlement
          where entitlement.organization_id=scoped.client_organization_id
            and entitlement.enabled)
        as operational_details_available,
      public.command_center_safe_label(client_organization.name) managed_client_name
    from scoped_relationships scoped
    join public.managed_service_relationships relationship
      on relationship.id=scoped.relationship_id
      and relationship.provider_organization_id=v_provider_organization_id
      and relationship.client_organization_id=scoped.client_organization_id
      and relationship.status='active' and 'sales'=any(relationship.scopes)
    join public.organizations client_organization
      on client_organization.id=relationship.client_organization_id
      and client_organization.status='active'
    join public.organization_memberships provider_membership
      on provider_membership.id=v_provider_membership_id
      and provider_membership.organization_id=v_provider_organization_id
      and provider_membership.user_id=v_user_id
      and provider_membership.status='active'
    join public.managed_service_operator_assignments assignment
      on assignment.id=scoped.actor_assignment_id
      and assignment.relationship_id=relationship.id
      and assignment.scopes<@relationship.scopes
    join public.organization_memberships execution_membership
      on execution_membership.id=assignment.execution_membership_id
      and execution_membership.organization_id=relationship.client_organization_id
      and execution_membership.user_id=v_user_id
      and execution_membership.status='archived'
      and execution_membership.role=assignment.effective_role
    where public.managed_service_role_permitted(v_provider_role,scoped.effective_role)
  ),relationship_evaluation as materialized(
    select (select pg_catalog.count(*) from scoped_relationships)::integer scoped_count,
      pg_catalog.count(*)::integer authorized_count,
      pg_catalog.count(*) filter(where not relationship.delivery_scope_present
        or relationship.operational_details_available)::integer operational_evidence_count
    from authorized_relationships relationship
  ),scoped_opportunities as materialized(
    select opportunity.id,opportunity.organization_id
    from authorized_relationships relationship
    join public.general_sales_opportunities opportunity
      on opportunity.organization_id=relationship.client_organization_id
      and opportunity.stage='won'
    join public.general_sales_won_client_linkages linkage
      on linkage.organization_id=opportunity.organization_id
      and linkage.opportunity_id=opportunity.id
      and linkage.client_id=opportunity.client_id
    where relationship.effective_role in ('administrator','sales_manager')
      or opportunity.owner_assignment_id=relationship.actor_assignment_id
  ),eligible_opportunities as materialized(
    select opportunity.id opportunity_id,opportunity.organization_id,
      opportunity.title,opportunity.version,relationship.actor_assignment_id,
      relationship.managed_client_name,relationship.operational_details_available,
      decision.id decision_id,decision.outcome,decision.sold_service_count,
      case when decision.id is null then 0
        else public.won_sale_onboarding_resolution_count(
          opportunity.organization_id,decision.id
        ) end resolved_service_count
    from authorized_relationships relationship
    join public.general_sales_opportunities opportunity
      on opportunity.organization_id=relationship.client_organization_id
      and opportunity.stage='won'
    join public.general_sales_won_client_linkages linkage
      on linkage.organization_id=opportunity.organization_id
      and linkage.opportunity_id=opportunity.id
      and linkage.client_id=opportunity.client_id
    join public.clients client on client.organization_id=opportunity.organization_id
      and client.id=opportunity.client_id and client.status='active'
    left join public.won_sale_onboarding_decisions decision
      on decision.organization_id=opportunity.organization_id
      and decision.opportunity_id=opportunity.id
      and decision.client_id=opportunity.client_id
    where (relationship.effective_role in ('administrator','sales_manager')
        or opportunity.owner_assignment_id=relationship.actor_assignment_id)
      and ((opportunity.owner_membership_id is not null and exists(
          select 1 from public.organization_memberships owner_membership
          join public.profiles owner_profile on owner_profile.id=owner_membership.user_id
            and owner_profile.status='active'
          where owner_membership.organization_id=opportunity.organization_id
            and owner_membership.id=opportunity.owner_membership_id
            and owner_membership.status='active'
            and owner_membership.role in ('owner','administrator','sales_manager','salesperson')
        )) or (opportunity.owner_assignment_id is not null and exists(
          select 1 from public.managed_service_operator_assignments owner_assignment
          join public.managed_service_relationships owner_relationship
            on owner_relationship.id=owner_assignment.relationship_id
            and owner_relationship.provider_organization_id=owner_assignment.provider_organization_id
            and owner_relationship.client_organization_id=owner_assignment.client_organization_id
            and owner_relationship.status='active' and 'sales'=any(owner_relationship.scopes)
          join public.organization_memberships owner_provider_membership
            on owner_provider_membership.id=owner_assignment.provider_membership_id
            and owner_provider_membership.organization_id=owner_assignment.provider_organization_id
            and owner_provider_membership.status='active'
          join public.organization_memberships owner_execution_membership
            on owner_execution_membership.id=owner_assignment.execution_membership_id
            and owner_execution_membership.organization_id=owner_assignment.client_organization_id
            and owner_execution_membership.user_id=owner_assignment.operator_user_id
            and owner_execution_membership.status='archived'
            and owner_execution_membership.role=owner_assignment.effective_role
          join public.profiles owner_profile on owner_profile.id=owner_assignment.operator_user_id
            and owner_profile.status='active'
          where owner_assignment.id=opportunity.owner_assignment_id
            and owner_assignment.client_organization_id=opportunity.organization_id
            and owner_assignment.status='active' and 'sales'=any(owner_assignment.scopes)
            and owner_assignment.scopes<@owner_relationship.scopes
            and public.managed_service_role_permitted(
              owner_provider_membership.role,owner_assignment.effective_role
            )
        )))
      and (decision.id is null or decision.outcome='no_onboarding' or (
        decision.outcome='services_confirmed'
        and decision.sold_service_count=(select pg_catalog.count(*)::integer
          from public.won_sale_onboarding_decision_services selected
          join public.service_definitions service
            on service.organization_id=selected.organization_id
            and service.id=selected.service_definition_id and service.status='active'
          where selected.organization_id=decision.organization_id
            and selected.decision_id=decision.id)
      ))
  ),opportunity_evaluation as materialized(
    select (select pg_catalog.count(*) from scoped_opportunities)::integer scoped_count,
      pg_catalog.count(*)::integer eligible_count from eligible_opportunities
  ),candidate_rows as materialized(
    select public.general_sales_opportunity_key(
        v_user_id,opportunity.opportunity_id,opportunity.organization_id
      ) item_key,
      public.command_center_safe_label(opportunity.title) opportunity_title,
      opportunity.managed_client_name,opportunity.version won_version,
      opportunity.outcome decision_outcome,
      case when opportunity.decision_id is null then 'decision_required'
        when not opportunity.operational_details_available then 'service_delivery_scope_required'
        when opportunity.resolved_service_count>0 then 'service_handoff_partial'
        else 'service_handoff_required' end attention_code,
      opportunity.operational_details_available,
      case when opportunity.operational_details_available
        then opportunity.sold_service_count end sold_service_count,
      case when opportunity.operational_details_available
        then opportunity.resolved_service_count end resolved_service_count
    from eligible_opportunities opportunity
    where opportunity.decision_id is null or (
      opportunity.outcome='services_confirmed'
      and opportunity.resolved_service_count<opportunity.sold_service_count
    )
  ),candidate_evaluation as materialized(
    select pg_catalog.count(*)::integer candidate_count from candidate_rows
  ),ranked_candidates as materialized(
    select candidate.*,pg_catalog.row_number() over(
      order by pg_catalog.lower(candidate.managed_client_name) collate pg_catalog."C",
        pg_catalog.lower(candidate.opportunity_title) collate pg_catalog."C",
        candidate.item_key collate pg_catalog."C"
    ) ordinal from candidate_rows candidate
  ),output_rows(
    item_key,opportunity_title,managed_client_name,won_version,
    decision_outcome,attention_code,operational_details_available,
    sold_service_count,resolved_service_count,evaluated_relationship_count,
    evaluated_opportunity_count,is_applicable,is_truncated,
    evaluation_complete,ordinal
  ) as(
    select candidate.item_key,candidate.opportunity_title,candidate.managed_client_name,
      candidate.won_version,candidate.decision_outcome,candidate.attention_code,
      candidate.operational_details_available,candidate.sold_service_count,
      candidate.resolved_service_count,relationship.scoped_count,
      opportunity.scoped_count,relationship.authorized_count>0,
      candidates.candidate_count>p_limit,
      relationship.authorized_count=relationship.scoped_count
        and relationship.operational_evidence_count=relationship.authorized_count
        and opportunity.eligible_count=opportunity.scoped_count
        and candidates.candidate_count<=p_limit,candidate.ordinal
    from ranked_candidates candidate
    cross join relationship_evaluation relationship
    cross join opportunity_evaluation opportunity
    cross join candidate_evaluation candidates
    where candidate.ordinal<=p_limit
    union all
    select null::text,null::text,null::text,null::bigint,
      null::public.won_sale_onboarding_outcome,null::text,false,
      null::integer,null::integer,relationship.scoped_count,
      opportunity.scoped_count,relationship.authorized_count>0,false,
      relationship.authorized_count=relationship.scoped_count
        and relationship.operational_evidence_count=relationship.authorized_count
        and opportunity.eligible_count=opportunity.scoped_count,1::bigint
    from relationship_evaluation relationship
    cross join opportunity_evaluation opportunity
    cross join candidate_evaluation candidates
    where candidates.candidate_count=0
  )
  select output.item_key,output.opportunity_title,output.managed_client_name,
    output.won_version,output.decision_outcome,output.attention_code,
    output.operational_details_available,output.sold_service_count,
    output.resolved_service_count,output.evaluated_relationship_count,
    output.evaluated_opportunity_count,output.is_applicable,
    output.is_truncated,output.evaluation_complete
  from output_rows output order by output.ordinal;
end
$$;

create function public.enter_provider_won_sale_onboarding_portfolio_item(
  p_item_key text
)
returns table(item_key text,destination_kind text)
language plpgsql volatile security definer set search_path='' as $$
declare
  v_user_id uuid:=auth.uid();
  v_provider_organization_id uuid;
  v_provider_membership_id uuid;
  v_provider_role public.organization_role;
  v_assignment_id uuid;
  v_client_organization_id uuid;
  v_opportunity_id uuid;
  v_opportunity_organization_id uuid;
  v_opportunity_client_id uuid;
  v_owner_membership_id uuid;
  v_owner_assignment_id uuid;
  v_decision public.won_sale_onboarding_decisions;
  v_selected_count integer;
begin
  if v_user_id is null then
    raise exception using errcode='28000',message='AUTH_REQUIRED';
  end if;
  if p_item_key is null or p_item_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode='42501',message='WON_SALE_ONBOARDING_ITEM_UNAVAILABLE';
  end if;
  select provider.id,provider_membership.id,provider_membership.role
  into v_provider_organization_id,v_provider_membership_id,v_provider_role
  from public.profiles profile
  join public.organizations provider on provider.id=profile.active_organization_id
    and provider.status='active'
  join public.organization_memberships provider_membership
    on provider_membership.organization_id=provider.id
    and provider_membership.user_id=profile.id
    and provider_membership.status='active'
    and provider_membership.role<>'advertiser'
  where profile.id=v_user_id and profile.status='active'
    and profile.active_managed_service_assignment_id is null
  for update of profile,provider,provider_membership;
  if v_provider_organization_id is null then
    raise exception using errcode='42501',message='WON_SALE_ONBOARDING_ITEM_UNAVAILABLE';
  end if;
  select assignment.id,assignment.client_organization_id,opportunity.id,
    opportunity.organization_id,opportunity.client_id,
    opportunity.owner_membership_id,opportunity.owner_assignment_id
  into v_assignment_id,v_client_organization_id,v_opportunity_id,
    v_opportunity_organization_id,v_opportunity_client_id,
    v_owner_membership_id,v_owner_assignment_id
  from public.managed_service_operator_assignments assignment
  join public.managed_service_relationships relationship
    on relationship.id=assignment.relationship_id
    and relationship.provider_organization_id=assignment.provider_organization_id
    and relationship.client_organization_id=assignment.client_organization_id
    and relationship.status='active' and 'sales'=any(relationship.scopes)
  join public.organizations client_organization
    on client_organization.id=relationship.client_organization_id
    and client_organization.status='active'
  join public.organization_memberships provider_membership
    on provider_membership.id=assignment.provider_membership_id
    and provider_membership.id=v_provider_membership_id
    and provider_membership.organization_id=v_provider_organization_id
    and provider_membership.user_id=v_user_id
    and provider_membership.status='active'
  join public.organization_memberships execution_membership
    on execution_membership.id=assignment.execution_membership_id
    and execution_membership.organization_id=relationship.client_organization_id
    and execution_membership.user_id=v_user_id
    and execution_membership.status='archived'
    and execution_membership.role=assignment.effective_role
  join public.general_sales_opportunities opportunity
    on opportunity.organization_id=relationship.client_organization_id
    and opportunity.stage='won'
    and public.general_sales_opportunity_key(
      v_user_id,opportunity.id,relationship.client_organization_id
    )=p_item_key
    and (assignment.effective_role in ('administrator','sales_manager')
      or opportunity.owner_assignment_id=assignment.id)
  join public.general_sales_won_client_linkages linkage
    on linkage.organization_id=opportunity.organization_id
    and linkage.opportunity_id=opportunity.id
    and linkage.client_id=opportunity.client_id
  join public.clients client on client.organization_id=opportunity.organization_id
    and client.id=opportunity.client_id and client.status='active'
  where assignment.operator_user_id=v_user_id
    and assignment.provider_organization_id=v_provider_organization_id
    and assignment.status='active' and 'sales'=any(assignment.scopes)
    and assignment.scopes<@relationship.scopes
    and assignment.effective_role in ('administrator','sales_manager','salesperson')
    and public.managed_service_role_permitted(v_provider_role,assignment.effective_role)
  for update of assignment,relationship,client_organization,
    provider_membership,execution_membership,opportunity,client;
  if v_assignment_id is null then
    raise exception using errcode='42501',message='WON_SALE_ONBOARDING_ITEM_UNAVAILABLE';
  end if;
  if v_owner_membership_id is not null then
    perform 1 from public.organization_memberships owner_membership
    join public.profiles owner_profile on owner_profile.id=owner_membership.user_id
      and owner_profile.status='active'
    where owner_membership.organization_id=v_opportunity_organization_id
      and owner_membership.id=v_owner_membership_id
      and owner_membership.status='active'
      and owner_membership.role in ('owner','administrator','sales_manager','salesperson')
    for share of owner_membership,owner_profile;
  else
    perform 1 from public.managed_service_operator_assignments owner_assignment
    join public.managed_service_relationships owner_relationship
      on owner_relationship.id=owner_assignment.relationship_id
      and owner_relationship.provider_organization_id=owner_assignment.provider_organization_id
      and owner_relationship.client_organization_id=owner_assignment.client_organization_id
      and owner_relationship.status='active' and 'sales'=any(owner_relationship.scopes)
    join public.organization_memberships owner_provider_membership
      on owner_provider_membership.id=owner_assignment.provider_membership_id
      and owner_provider_membership.organization_id=owner_assignment.provider_organization_id
      and owner_provider_membership.status='active'
    join public.organization_memberships owner_execution_membership
      on owner_execution_membership.id=owner_assignment.execution_membership_id
      and owner_execution_membership.organization_id=owner_assignment.client_organization_id
      and owner_execution_membership.user_id=owner_assignment.operator_user_id
      and owner_execution_membership.status='archived'
      and owner_execution_membership.role=owner_assignment.effective_role
    join public.profiles owner_profile on owner_profile.id=owner_assignment.operator_user_id
      and owner_profile.status='active'
    where owner_assignment.id=v_owner_assignment_id
      and owner_assignment.client_organization_id=v_opportunity_organization_id
      and owner_assignment.status='active' and 'sales'=any(owner_assignment.scopes)
      and owner_assignment.scopes<@owner_relationship.scopes
      and public.managed_service_role_permitted(
        owner_provider_membership.role,owner_assignment.effective_role
      )
    for share of owner_assignment,owner_relationship,owner_provider_membership,
      owner_execution_membership,owner_profile;
  end if;
  if not found then
    raise exception using errcode='42501',message='WON_SALE_ONBOARDING_ITEM_UNAVAILABLE';
  end if;
  select decision.* into v_decision
  from public.won_sale_onboarding_decisions decision
  where decision.organization_id=v_opportunity_organization_id
    and decision.opportunity_id=v_opportunity_id
    and decision.client_id=v_opportunity_client_id;
  if found then
    if v_decision.outcome<>'services_confirmed'
      or public.won_sale_onboarding_resolution_count(
        v_opportunity_organization_id,v_decision.id
      )>=v_decision.sold_service_count then
      raise exception using errcode='42501',message='WON_SALE_ONBOARDING_ITEM_UNAVAILABLE';
    end if;
    perform 1 from public.won_sale_onboarding_decision_services selected
    join public.service_definitions service
      on service.organization_id=selected.organization_id
      and service.id=selected.service_definition_id and service.status='active'
    where selected.organization_id=v_decision.organization_id
      and selected.decision_id=v_decision.id
    for share of selected,service;
    select pg_catalog.count(*)::integer into v_selected_count
    from public.won_sale_onboarding_decision_services selected
    join public.service_definitions service
      on service.organization_id=selected.organization_id
      and service.id=selected.service_definition_id and service.status='active'
    where selected.organization_id=v_decision.organization_id
      and selected.decision_id=v_decision.id;
    if v_selected_count<>v_decision.sold_service_count then
      raise exception using errcode='42501',message='WON_SALE_ONBOARDING_ITEM_UNAVAILABLE';
    end if;
  end if;
  update public.profiles set active_organization_id=v_client_organization_id,
    active_managed_service_assignment_id=v_assignment_id,updated_at=pg_catalog.now()
  where id=v_user_id and status='active'
    and active_organization_id=v_provider_organization_id
    and active_managed_service_assignment_id is null;
  if not found then
    raise exception using errcode='42501',message='WON_SALE_ONBOARDING_ITEM_UNAVAILABLE';
  end if;
  return query select p_item_key,'general_sales_opportunity'::text;
end
$$;

create function public.get_client_sales_service_lineage_v2(
  p_org_id uuid,p_client_key text,p_limit integer default 100
)
returns table(
  opportunity_key text,opportunity_title text,sales_owner_name text,won_at timestamptz,
  decision_outcome public.won_sale_onboarding_outcome,decision_recorded_at timestamptz,
  service_code text,service_name text,onboarding_status text,resolution_key text,
  client_service_status text,playbook_name text,playbook_version integer,
  first_due_on date,current_obligation_state text,evaluated_count integer,
  is_truncated boolean,evaluation_complete boolean
)
language plpgsql volatile security definer set search_path='' as $$
declare v_sales record;v_delivery record;v_client public.clients;v_count integer;
begin
  if p_client_key is null
    or (p_client_key !~ '^msp1_[0-9a-f]{64}$'
      and p_client_key !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
    or p_limit not between 1 and 200 then
    raise exception using errcode='22023',message='WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_sales from public.resolve_general_sales_actor_context(p_org_id);
  select * into v_delivery from public.resolve_client_service_actor_context(p_org_id);
  if v_delivery.actor_user_id<>v_sales.actor_user_id or v_delivery.actor_membership_id<>v_sales.actor_membership_id
    or v_delivery.actor_role not in ('owner','administrator') then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
  select client.* into v_client from public.clients client
  where client.organization_id=p_org_id and client.status='active'
    and ((p_client_key ~ '^msp1_[0-9a-f]{64}$'
        and public.service_delivery_playbook_client_key(
          v_sales.actor_user_id,client.id,p_org_id
        )=p_client_key)
      or (p_client_key ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
        and client.id=p_client_key::uuid));
  if not found then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
  select pg_catalog.count(*)::integer into v_count
  from public.general_sales_won_client_linkages linkage
  join public.general_sales_opportunities opportunity on opportunity.organization_id=linkage.organization_id and opportunity.id=linkage.opportunity_id
  left join public.won_sale_onboarding_decisions decision on decision.organization_id=linkage.organization_id and decision.opportunity_id=linkage.opportunity_id
  left join public.won_sale_onboarding_decision_services selected on selected.organization_id=decision.organization_id and selected.decision_id=decision.id
  where linkage.organization_id=p_org_id and linkage.client_id=v_client.id
    and public.won_sale_opportunity_is_visible(v_sales.effective_role,v_sales.is_managed,v_sales.actor_membership_id,v_sales.assignment_id,opportunity.owner_membership_id,opportunity.owner_assignment_id);
  return query select public.general_sales_opportunity_key(v_sales.actor_user_id,opportunity.id,p_org_id),
    public.command_center_safe_label(opportunity.title),public.command_center_safe_label(owner_profile.display_name),
    linkage.created_at,decision.outcome,decision.recorded_at,selected.service_code_snapshot,
    selected.service_name_snapshot,case when decision.id is null then 'decision_required'
      when decision.outcome='no_onboarding' then 'no_onboarding'
      when handoff.id is not null then 'playbook_handoff_completed'
      when existing_link.id is not null then 'existing_service_linked' else 'service_handoff_required' end,
    case when handoff.id is not null then public.won_sale_service_handoff_key(v_sales.actor_user_id,handoff.id,p_org_id)
      when existing_link.id is not null then public.won_sale_existing_service_link_key(v_sales.actor_user_id,existing_link.id,p_org_id) end,
    client_service.status,public.command_center_safe_label(playbook_version.name),playbook_version.version_number,
    coalesce(handoff.first_due_on,(select pg_catalog.min(obligation.anchor_on) from public.service_obligations obligation where obligation.organization_id=p_org_id and obligation.client_service_id=client_service.id)),
    case when client_service.id is null then null when not exists(select 1 from public.service_obligations obligation where obligation.organization_id=p_org_id and obligation.client_service_id=client_service.id) then 'no_obligations'
      when exists(select 1 from public.service_obligations obligation where obligation.organization_id=p_org_id and obligation.client_service_id=client_service.id and obligation.status='active') then 'active' else 'inactive' end,
    v_count,v_count>p_limit,v_count<=p_limit
  from public.general_sales_won_client_linkages linkage
  join public.general_sales_opportunities opportunity on opportunity.organization_id=linkage.organization_id and opportunity.id=linkage.opportunity_id
  left join public.organization_memberships owner_membership on owner_membership.organization_id=opportunity.organization_id and owner_membership.id=coalesce(opportunity.owner_membership_id,opportunity.created_by_membership_id)
  left join public.profiles owner_profile on owner_profile.id=owner_membership.user_id
  left join public.won_sale_onboarding_decisions decision on decision.organization_id=linkage.organization_id and decision.opportunity_id=linkage.opportunity_id
  left join public.won_sale_onboarding_decision_services selected on selected.organization_id=decision.organization_id and selected.decision_id=decision.id
  left join public.won_sale_service_handoffs handoff on handoff.organization_id=selected.organization_id and handoff.decision_id=selected.decision_id and handoff.service_definition_id=selected.service_definition_id
  left join public.won_sale_existing_service_links existing_link on existing_link.organization_id=selected.organization_id and existing_link.decision_id=selected.decision_id and existing_link.service_definition_id=selected.service_definition_id
  left join public.client_services client_service on client_service.organization_id=p_org_id and client_service.id=coalesce(handoff.client_service_id,existing_link.client_service_id)
  left join public.service_delivery_playbook_versions playbook_version on playbook_version.organization_id=handoff.organization_id and playbook_version.id=handoff.playbook_version_id
  where linkage.organization_id=p_org_id and linkage.client_id=v_client.id
    and public.won_sale_opportunity_is_visible(v_sales.effective_role,v_sales.is_managed,v_sales.actor_membership_id,v_sales.assignment_id,opportunity.owner_membership_id,opportunity.owner_assignment_id)
  order by linkage.created_at desc,opportunity.id,selected.service_code_snapshot limit p_limit;
end
$$;

alter function public.won_sale_existing_service_link_key(uuid,uuid,uuid) owner to postgres;
alter function public.won_sale_existing_client_service_key(uuid,uuid,uuid) owner to postgres;
alter function public.won_sale_existing_service_link_result(jsonb,boolean) owner to postgres;
alter function public.reject_won_sale_handoff_after_existing_link() owner to postgres;
alter function public.get_won_sale_existing_service_link_option(uuid,text,text) owner to postgres;
alter function public.link_won_sale_to_existing_client_service(uuid,text,text,text,uuid,bigint) owner to postgres;
alter function public.won_sale_onboarding_resolution_count(uuid,uuid) owner to postgres;
alter function public.get_managed_won_sale_onboarding_portfolio(uuid,integer) owner to postgres;
alter function public.get_provider_won_sale_onboarding_portfolio(integer) owner to postgres;
alter function public.enter_provider_won_sale_onboarding_portfolio_item(text) owner to postgres;
alter function public.get_client_sales_service_lineage_v2(uuid,text,integer) owner to postgres;

revoke all on function public.won_sale_existing_service_link_key(uuid,uuid,uuid),
  public.won_sale_existing_client_service_key(uuid,uuid,uuid),
  public.won_sale_existing_service_link_result(jsonb,boolean),
  public.reject_won_sale_handoff_after_existing_link(),
  public.won_sale_onboarding_resolution_count(uuid,uuid)
from public,anon,authenticated,service_role;
revoke all on function public.get_won_sale_existing_service_link_option(uuid,text,text),
  public.link_won_sale_to_existing_client_service(uuid,text,text,text,uuid,bigint),
  public.get_managed_won_sale_onboarding_portfolio(uuid,integer),
  public.get_provider_won_sale_onboarding_portfolio(integer),
  public.enter_provider_won_sale_onboarding_portfolio_item(text),
  public.get_client_sales_service_lineage_v2(uuid,text,integer)
from public,anon,service_role;
grant execute on function public.get_won_sale_existing_service_link_option(uuid,text,text),
  public.link_won_sale_to_existing_client_service(uuid,text,text,text,uuid,bigint),
  public.get_managed_won_sale_onboarding_portfolio(uuid,integer),
  public.get_provider_won_sale_onboarding_portfolio(integer),
  public.enter_provider_won_sale_onboarding_portfolio_item(text),
  public.get_client_sales_service_lineage_v2(uuid,text,integer)
to authenticated;

comment on table public.won_sale_existing_service_links is
  'Immutable explicit lineage from one confirmed sold Service to its already-active exact Client Service; changes no delivery state.';

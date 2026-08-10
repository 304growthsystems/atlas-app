-- Phase G3C connects Human Tasks to the service-delivery hierarchy without
-- making a Task an authorization grant or coupling either lifecycle.

alter table public.tasks
  drop constraint tasks_origin_check,
  drop constraint tasks_related_entity_pair_check;

alter table public.tasks
  add constraint tasks_origin_check check (
    origin in (
      'manual', 'from_attention', 'automation_handoff', 'service_occurrence'
    )
  ),
  add constraint tasks_related_entity_pair_check check (
    (related_entity_type is null and related_entity_id is null)
    or (
      related_entity_type is not null
      and related_entity_type in (
        'campaign', 'advertiser', 'opportunity', 'placement',
        'artwork_package', 'payment_receipt', 'production_package',
        'printer_submission', 'client', 'client_service',
        'service_obligation', 'service_obligation_occurrence'
      )
      and related_entity_id is not null
    )
  ),
  add constraint tasks_service_occurrence_lineage_check check (
    (
      origin = 'service_occurrence'
      and related_entity_type = 'service_obligation_occurrence'
      and related_entity_id is not null
      and source_attention_key is null
    )
    or (
      origin <> 'service_occurrence'
      and related_entity_type is distinct from 'service_obligation_occurrence'
    )
  );

alter table public.task_operations
  drop constraint task_operations_operation_type_check;
alter table public.task_operations
  add constraint task_operations_operation_type_check check (
    operation_type in (
      'create_task', 'create_task_from_attention',
      'create_from_service_occurrence',
      'start_task', 'return_task_to_open', 'complete_task', 'cancel_task',
      'assign_task', 'update_task_due_at', 'update_task_priority',
      'update_task_details', 'update_task_relation'
    )
  );

create unique index tasks_one_active_service_occurrence_per_org_idx
  on public.tasks(organization_id, related_entity_id)
  where origin = 'service_occurrence'
    and related_entity_type = 'service_obligation_occurrence'
    and status in ('open', 'in_progress');

comment on index public.tasks_one_active_service_occurrence_per_org_idx is
  'At most one active deliberate Human Task handoff per authoritative Service Obligation Occurrence; terminal Tasks permit a later deliberate handoff.';

create function public.guard_service_occurrence_task_lineage()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if old.origin = 'service_occurrence' and (
    new.origin is distinct from old.origin
    or new.related_entity_type is distinct from old.related_entity_type
    or new.related_entity_id is distinct from old.related_entity_id
    or new.source_attention_key is distinct from old.source_attention_key
  ) then
    raise exception using
      errcode = '55000',
      message = 'TASK_SERVICE_OCCURRENCE_RELATION_IMMUTABLE';
  end if;
  return new;
end
$$;

alter function public.guard_service_occurrence_task_lineage() owner to postgres;
revoke all on function public.guard_service_occurrence_task_lineage()
  from public, anon, authenticated, service_role;

create trigger tasks_guard_service_occurrence_lineage
before update on public.tasks
for each row execute function public.guard_service_occurrence_task_lineage();

create or replace function public.task_relation_permitted(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_related_entity_type text,
  p_related_entity_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_allowed boolean := false;
begin
  if p_related_entity_type is null or p_related_entity_id is null then
    return p_related_entity_type is null and p_related_entity_id is null;
  end if;

  if p_related_entity_type = 'campaign' then
    select true into v_allowed
    from public.campaigns as campaign
    where campaign.organization_id = p_org_id
      and campaign.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'finance', 'designer')
        or (p_actor_role = 'salesperson' and exists (
          select 1 from public.opportunities as opportunity
          where opportunity.organization_id = p_org_id
            and opportunity.campaign_id = campaign.id
            and opportunity.assigned_membership_id = p_actor_membership_id
        ))
      )
    for key share of campaign;
  elsif p_related_entity_type = 'advertiser' then
    select true into v_allowed
    from public.advertisers as advertiser
    where advertiser.organization_id = p_org_id
      and advertiser.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
        or (p_actor_role = 'salesperson' and exists (
          select 1 from public.opportunities as opportunity
          where opportunity.organization_id = p_org_id
            and opportunity.advertiser_id = advertiser.id
            and opportunity.assigned_membership_id = p_actor_membership_id
        ))
      )
    for key share of advertiser;
  elsif p_related_entity_type = 'opportunity' then
    select true into v_allowed
    from public.opportunities as opportunity
    where opportunity.organization_id = p_org_id
      and opportunity.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
        or (p_actor_role = 'salesperson'
          and opportunity.assigned_membership_id = p_actor_membership_id)
      )
    for key share of opportunity;
  elsif p_related_entity_type = 'placement' then
    select true into v_allowed
    from public.placements as placement
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where placement.organization_id = p_org_id
      and placement.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'finance', 'designer')
        or (p_actor_role = 'salesperson' and p_actor_membership_id in (
          placement.assigned_membership_id, opportunity.assigned_membership_id
        ))
      )
    for key share of placement, opportunity;
  elsif p_related_entity_type = 'artwork_package' then
    select true into v_allowed
    from public.artwork_packages as package
    join public.placements as placement
      on placement.organization_id = package.organization_id
      and placement.id = package.placement_id
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where package.organization_id = p_org_id
      and package.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
        or (p_actor_role = 'salesperson' and p_actor_membership_id in (
          placement.assigned_membership_id, opportunity.assigned_membership_id
        ))
      )
    for key share of package, placement, opportunity;
  elsif p_related_entity_type = 'payment_receipt' then
    select true into v_allowed from public.payment_receipts as receipt
    where receipt.organization_id = p_org_id and receipt.id = p_related_entity_id
      and p_actor_role in ('owner', 'administrator', 'finance')
    for key share of receipt;
  elsif p_related_entity_type = 'production_package' then
    select true into v_allowed
    from public.campaign_production_packages as package
    where package.organization_id = p_org_id and package.id = p_related_entity_id
      and p_actor_role in ('owner', 'administrator', 'designer')
    for key share of package;
  elsif p_related_entity_type = 'printer_submission' then
    select true into v_allowed
    from public.campaign_printer_submissions as submission
    where submission.organization_id = p_org_id
      and submission.id = p_related_entity_id
      and p_actor_role in ('owner', 'administrator', 'designer')
    for key share of submission;
  elsif p_related_entity_type = 'client' then
    select true into v_allowed
    from public.clients as client
    where client.organization_id = p_org_id and client.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
        or (p_actor_role = 'salesperson'
          and client.primary_account_owner_membership_id = p_actor_membership_id)
      )
    for key share of client;
  elsif p_related_entity_type = 'client_service' then
    select true into v_allowed
    from public.client_services as client_service
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    where client_service.organization_id = p_org_id
      and client_service.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager')
        or (p_actor_role = 'finance' and client_service.status <> 'draft')
        or (p_actor_role = 'salesperson'
          and client.primary_account_owner_membership_id = p_actor_membership_id
          and client_service.status <> 'draft')
      )
    for key share of client_service, client;
  elsif p_related_entity_type = 'service_obligation' then
    select true into v_allowed
    from public.service_obligations as obligation
    join public.client_services as client_service
      on client_service.organization_id = obligation.organization_id
      and client_service.id = obligation.client_service_id
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    where obligation.organization_id = p_org_id
      and obligation.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager')
        or (p_actor_role = 'salesperson'
          and client.primary_account_owner_membership_id = p_actor_membership_id
          and obligation.status = 'active')
      )
    for key share of obligation, client_service, client;
  elsif p_related_entity_type = 'service_obligation_occurrence' then
    select true into v_allowed
    from public.service_obligation_occurrences as occurrence
    join public.service_obligations as obligation
      on obligation.organization_id = occurrence.organization_id
      and obligation.id = occurrence.service_obligation_id
      and obligation.client_service_id = occurrence.client_service_id
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    where occurrence.organization_id = p_org_id
      and occurrence.id = p_related_entity_id
      and (
        p_actor_role in ('owner', 'administrator', 'sales_manager')
        or (p_actor_role = 'salesperson'
          and client.primary_account_owner_membership_id = p_actor_membership_id
          and obligation.status = 'active')
      )
    for key share of occurrence, obligation, client_service, client;
  else
    return false;
  end if;

  return coalesce(v_allowed, false);
end
$$;

create function public.task_phase_g_assignee_permitted(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_assignee_membership_id uuid,
  p_related_entity_type text,
  p_related_entity_id uuid,
  p_service_occurrence_origin boolean default false
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_target_role public.organization_role;
begin
  if not public.task_assignee_permitted(
    p_org_id, p_actor_membership_id, p_actor_role, p_assignee_membership_id
  ) then
    return false;
  end if;
  if p_assignee_membership_id is null then
    return true;
  end if;

  select membership.role into v_target_role
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  where membership.organization_id = p_org_id
    and membership.id = p_assignee_membership_id
    and membership.status = 'active'
  for key share of membership, profile;
  if not found then return false; end if;

  if p_service_occurrence_origin
    or p_related_entity_type = 'service_obligation_occurrence'
  then
    return p_actor_role in ('owner', 'administrator')
      and v_target_role in ('owner', 'administrator');
  end if;

  if p_related_entity_type in (
    'client', 'client_service', 'service_obligation'
  ) then
    return public.task_relation_permitted(
      p_org_id, p_assignee_membership_id, v_target_role,
      p_related_entity_type, p_related_entity_id
    );
  end if;
  return true;
end
$$;

alter function public.task_relation_permitted(
  uuid, uuid, public.organization_role, text, uuid
) owner to postgres;
alter function public.task_phase_g_assignee_permitted(
  uuid, uuid, public.organization_role, uuid, text, uuid, boolean
) owner to postgres;
revoke all on function public.task_relation_permitted(
  uuid, uuid, public.organization_role, text, uuid
), public.task_phase_g_assignee_permitted(
  uuid, uuid, public.organization_role, uuid, text, uuid, boolean
) from public, anon, authenticated, service_role;

create or replace function public.task_read_relation_permitted(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_related_entity_type text,
  p_related_entity_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_related_entity_type is null or p_related_entity_id is null then
      p_related_entity_type is null and p_related_entity_id is null
    when p_related_entity_type = 'campaign' then exists (
      select 1 from public.campaigns as campaign
      where campaign.organization_id = p_org_id
        and campaign.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager','finance','designer')
          or (p_actor_role = 'salesperson' and exists (
            select 1 from public.opportunities as opportunity
            where opportunity.organization_id = p_org_id
              and opportunity.campaign_id = campaign.id
              and opportunity.assigned_membership_id = p_actor_membership_id
          ))
        )
    )
    when p_related_entity_type = 'advertiser' then exists (
      select 1 from public.advertisers as advertiser
      where advertiser.organization_id = p_org_id
        and advertiser.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager','finance')
          or (p_actor_role = 'salesperson' and exists (
            select 1 from public.opportunities as opportunity
            where opportunity.organization_id = p_org_id
              and opportunity.advertiser_id = advertiser.id
              and opportunity.assigned_membership_id = p_actor_membership_id
          ))
        )
    )
    when p_related_entity_type = 'opportunity' then exists (
      select 1 from public.opportunities as opportunity
      where opportunity.organization_id = p_org_id
        and opportunity.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager','finance')
          or (p_actor_role = 'salesperson'
            and opportunity.assigned_membership_id = p_actor_membership_id)
        )
    )
    when p_related_entity_type = 'placement' then exists (
      select 1 from public.placements as placement
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      where placement.organization_id = p_org_id
        and placement.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager','finance','designer')
          or (p_actor_role = 'salesperson' and p_actor_membership_id in (
            placement.assigned_membership_id, opportunity.assigned_membership_id
          ))
        )
    )
    when p_related_entity_type = 'artwork_package' then exists (
      select 1 from public.artwork_packages as package
      join public.placements as placement
        on placement.organization_id = package.organization_id
        and placement.id = package.placement_id
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      where package.organization_id = p_org_id
        and package.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager','designer')
          or (p_actor_role = 'salesperson' and p_actor_membership_id in (
            placement.assigned_membership_id, opportunity.assigned_membership_id
          ))
        )
    )
    when p_related_entity_type = 'payment_receipt' then exists (
      select 1 from public.payment_receipts as receipt
      where receipt.organization_id = p_org_id
        and receipt.id = p_related_entity_id
        and p_actor_role in ('owner','administrator','finance')
    )
    when p_related_entity_type = 'production_package' then exists (
      select 1 from public.campaign_production_packages as package
      where package.organization_id = p_org_id
        and package.id = p_related_entity_id
        and p_actor_role in ('owner','administrator','designer')
    )
    when p_related_entity_type = 'printer_submission' then exists (
      select 1 from public.campaign_printer_submissions as submission
      where submission.organization_id = p_org_id
        and submission.id = p_related_entity_id
        and p_actor_role in ('owner','administrator','designer')
    )
    when p_related_entity_type = 'client' then exists (
      select 1 from public.clients as client
      where client.organization_id = p_org_id
        and client.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager','finance')
          or (p_actor_role = 'salesperson'
            and client.primary_account_owner_membership_id = p_actor_membership_id)
        )
    )
    when p_related_entity_type = 'client_service' then exists (
      select 1 from public.client_services as client_service
      join public.clients as client
        on client.organization_id = client_service.organization_id
        and client.id = client_service.client_id
      where client_service.organization_id = p_org_id
        and client_service.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager')
          or (p_actor_role = 'finance' and client_service.status <> 'draft')
          or (p_actor_role = 'salesperson'
            and client.primary_account_owner_membership_id = p_actor_membership_id
            and client_service.status <> 'draft')
        )
    )
    when p_related_entity_type = 'service_obligation' then exists (
      select 1 from public.service_obligations as obligation
      join public.client_services as client_service
        on client_service.organization_id = obligation.organization_id
        and client_service.id = obligation.client_service_id
      join public.clients as client
        on client.organization_id = client_service.organization_id
        and client.id = client_service.client_id
      where obligation.organization_id = p_org_id
        and obligation.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager')
          or (p_actor_role = 'salesperson'
            and client.primary_account_owner_membership_id = p_actor_membership_id
            and obligation.status = 'active')
        )
    )
    when p_related_entity_type = 'service_obligation_occurrence' then exists (
      select 1 from public.service_obligation_occurrences as occurrence
      join public.service_obligations as obligation
        on obligation.organization_id = occurrence.organization_id
        and obligation.id = occurrence.service_obligation_id
        and obligation.client_service_id = occurrence.client_service_id
      join public.client_services as client_service
        on client_service.organization_id = occurrence.organization_id
        and client_service.id = occurrence.client_service_id
      join public.clients as client
        on client.organization_id = client_service.organization_id
        and client.id = client_service.client_id
      where occurrence.organization_id = p_org_id
        and occurrence.id = p_related_entity_id
        and (
          p_actor_role in ('owner','administrator','sales_manager')
          or (p_actor_role = 'salesperson'
            and client.primary_account_owner_membership_id = p_actor_membership_id
            and obligation.status = 'active')
        )
    )
    else false
  end
$$;

create or replace function public.task_read_related_label(
  p_org_id uuid,
  p_related_entity_type text,
  p_related_entity_id uuid
)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case p_related_entity_type
    when 'campaign' then (select campaign.name from public.campaigns as campaign
      where campaign.organization_id = p_org_id and campaign.id = p_related_entity_id)
    when 'advertiser' then (select advertiser.name from public.advertisers as advertiser
      where advertiser.organization_id = p_org_id and advertiser.id = p_related_entity_id)
    when 'opportunity' then (
      select advertiser.name || coalesce(' — ' || campaign.name, '')
      from public.opportunities as opportunity
      join public.advertisers as advertiser
        on advertiser.organization_id = opportunity.organization_id
        and advertiser.id = opportunity.advertiser_id
      left join public.campaigns as campaign
        on campaign.organization_id = opportunity.organization_id
        and campaign.id = opportunity.campaign_id
      where opportunity.organization_id = p_org_id and opportunity.id = p_related_entity_id)
    when 'placement' then (
      select advertiser.name || ' — ' || campaign.name || ' — ' || slot.identifier
      from public.placements as placement
      join public.advertisers as advertiser on advertiser.organization_id = placement.organization_id and advertiser.id = placement.advertiser_id
      join public.campaigns as campaign on campaign.organization_id = placement.organization_id and campaign.id = placement.campaign_id
      join public.campaign_slots as slot on slot.organization_id = placement.organization_id and slot.id = placement.campaign_slot_id
      where placement.organization_id = p_org_id and placement.id = p_related_entity_id)
    when 'artwork_package' then (
      select campaign.name || ' — ' || advertiser.name
      from public.artwork_packages as package
      join public.placements as placement on placement.organization_id = package.organization_id and placement.id = package.placement_id
      join public.campaigns as campaign on campaign.organization_id = placement.organization_id and campaign.id = placement.campaign_id
      join public.advertisers as advertiser on advertiser.organization_id = placement.organization_id and advertiser.id = placement.advertiser_id
      where package.organization_id = p_org_id and package.id = p_related_entity_id)
    when 'payment_receipt' then (
      select advertiser.name || ' payment receipt'
      from public.payment_receipts as receipt
      join public.advertisers as advertiser on advertiser.organization_id = receipt.organization_id and advertiser.id = receipt.advertiser_id
      where receipt.organization_id = p_org_id and receipt.id = p_related_entity_id)
    when 'production_package' then (
      select campaign.name from public.campaign_production_packages as package
      join public.campaigns as campaign on campaign.organization_id = package.organization_id and campaign.id = package.campaign_id
      where package.organization_id = p_org_id and package.id = p_related_entity_id)
    when 'printer_submission' then (
      select campaign.name from public.campaign_printer_submissions as submission
      join public.campaigns as campaign on campaign.organization_id = submission.organization_id and campaign.id = submission.campaign_id
      where submission.organization_id = p_org_id and submission.id = p_related_entity_id)
    when 'client' then (
      select client.name from public.clients as client
      where client.organization_id = p_org_id and client.id = p_related_entity_id)
    when 'client_service' then (
      select definition.name from public.client_services as client_service
      join public.service_definitions as definition
        on definition.organization_id = client_service.organization_id
        and definition.id = client_service.service_definition_id
      where client_service.organization_id = p_org_id and client_service.id = p_related_entity_id)
    when 'service_obligation' then (
      select obligation.title from public.service_obligations as obligation
      where obligation.organization_id = p_org_id and obligation.id = p_related_entity_id)
    when 'service_obligation_occurrence' then (
      select occurrence.obligation_title_snapshot || ' — '
        || pg_catalog.to_char(occurrence.scheduled_on, 'YYYY-MM-DD')
      from public.service_obligation_occurrences as occurrence
      where occurrence.organization_id = p_org_id and occurrence.id = p_related_entity_id)
    else null
  end
$$;

alter function public.task_read_relation_permitted(
  uuid, uuid, public.organization_role, text, uuid
) owner to postgres;
alter function public.task_read_related_label(uuid, text, uuid) owner to postgres;
revoke all on function public.task_read_relation_permitted(
  uuid, uuid, public.organization_role, text, uuid
), public.task_read_related_label(uuid, text, uuid)
from public, anon, authenticated, service_role;

create or replace function public.create_task(
  p_org_id uuid,
  p_operation_id uuid,
  p_title text,
  p_description text default null,
  p_priority text default 'normal',
  p_assignee_membership_id uuid default null,
  p_due_at timestamptz default null,
  p_related_entity_type text default null,
  p_related_entity_id uuid default null
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_title text;
  v_description text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_task_id uuid;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if p_operation_id is null
    or p_priority is null or p_priority not in ('normal','high','urgent')
    or (p_related_entity_type is null) <> (p_related_entity_id is null)
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  if p_related_entity_type = 'service_obligation_occurrence' then
    raise exception using errcode = '22023', message = 'TASK_RELATION_INVALID';
  end if;

  v_title := public.canonical_task_title(p_title);
  v_description := public.canonical_task_description(p_description);
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1','create_task',v_title,v_description,p_priority,
      p_assignee_membership_id,
      case when p_due_at is null then null else extract(epoch from p_due_at)::text end,
      p_related_entity_type,p_related_entity_id
    )
  );
  v_snapshot := public.claim_task_operation(
    p_org_id,p_operation_id,'create_task',v_fingerprint,
    v_actor.actor_membership_id,v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot,true);
    return;
  end if;

  if not public.task_relation_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    p_related_entity_type,p_related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_RELATION_INVALID';
  end if;
  if not public.task_phase_g_assignee_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    p_assignee_membership_id,p_related_entity_type,p_related_entity_id,false
  ) then
    raise exception using errcode = '22023', message = 'TASK_ASSIGNEE_INVALID';
  end if;
  if v_actor.actor_role not in ('owner','administrator')
    and p_related_entity_type is null
    and p_assignee_membership_id is distinct from v_actor.actor_membership_id
    and not (
      v_actor.actor_role = 'salesperson'
      and p_assignee_membership_id is null and v_description is not null
    )
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  insert into public.tasks(
    organization_id,title,description,priority,assignee_membership_id,
    created_by_membership_id,due_at,related_entity_type,related_entity_id,
    origin,source_attention_key
  ) values (
    p_org_id,v_title,v_description,p_priority,p_assignee_membership_id,
    v_actor.actor_membership_id,p_due_at,p_related_entity_type,
    p_related_entity_id,'manual',null
  ) returning id into v_task_id;

  v_snapshot := public.finish_task_operation(
    p_org_id,p_operation_id,'create_task',v_fingerprint,v_task_id,
    v_actor.actor_membership_id,'created',null,
    pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
      'title',v_title,'description',v_description,'status','open',
      'priority',p_priority,'assignee_membership_id',p_assignee_membership_id,
      'due_at',p_due_at,'related_entity_type',p_related_entity_type,
      'related_entity_id',p_related_entity_id,'origin','manual'
    ))
  );
  return query select * from public.task_result_from_snapshot(v_snapshot,false);
end
$$;

create function public.create_task_from_service_occurrence(
  p_org_id uuid,
  p_operation_id uuid,
  p_service_obligation_occurrence_id uuid,
  p_title text,
  p_description text default null,
  p_priority text default 'normal',
  p_assignee_membership_id uuid default null,
  p_due_at timestamptz default null
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_occurrence public.service_obligation_occurrences;
  v_title text;
  v_description text;
  v_fingerprint text;
  v_snapshot jsonb;
  v_task_id uuid;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_operation_id is null or p_service_obligation_occurrence_id is null
    or p_priority is null or p_priority not in ('normal','high','urgent')
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  v_title := public.canonical_task_title(p_title);
  v_description := public.canonical_task_description(p_description);
  v_fingerprint := public.task_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.task-command.v1','create_from_service_occurrence',
      p_service_obligation_occurrence_id,v_title,v_description,p_priority,
      p_assignee_membership_id,
      case when p_due_at is null then null else extract(epoch from p_due_at)::text end
    )
  );
  v_snapshot := public.claim_task_operation(
    p_org_id,p_operation_id,'create_from_service_occurrence',v_fingerprint,
    v_actor.actor_membership_id,v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot,true);
    return;
  end if;

  select occurrence.* into v_occurrence
  from public.service_obligation_occurrences as occurrence
  join public.service_obligations as obligation
    on obligation.organization_id = occurrence.organization_id
    and obligation.id = occurrence.service_obligation_id
    and obligation.client_service_id = occurrence.client_service_id
  join public.client_services as client_service
    on client_service.organization_id = occurrence.organization_id
    and client_service.id = occurrence.client_service_id
  join public.clients as client
    on client.organization_id = client_service.organization_id
    and client.id = client_service.client_id
  where occurrence.organization_id = p_org_id
    and occurrence.id = p_service_obligation_occurrence_id
  for update of occurrence;
  if not found then
    raise exception using
      errcode = '22023', message = 'TASK_SERVICE_OCCURRENCE_NOT_AVAILABLE';
  end if;
  if v_occurrence.status <> 'open' then
    raise exception using
      errcode = '55000', message = 'TASK_SERVICE_OCCURRENCE_NOT_OPEN';
  end if;
  if exists (
    select 1 from public.tasks as task
    where task.organization_id = p_org_id
      and task.related_entity_id = p_service_obligation_occurrence_id
      and task.origin = 'service_occurrence'
      and task.related_entity_type = 'service_obligation_occurrence'
      and task.status in ('open','in_progress')
  ) then
    raise exception using
      errcode = '55000', message = 'TASK_SERVICE_OCCURRENCE_ALREADY_ACTIVE';
  end if;
  if not public.task_phase_g_assignee_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    p_assignee_membership_id,'service_obligation_occurrence',
    p_service_obligation_occurrence_id,true
  ) then
    raise exception using errcode = '22023', message = 'TASK_ASSIGNEE_INVALID';
  end if;

  insert into public.tasks(
    organization_id,title,description,priority,assignee_membership_id,
    created_by_membership_id,due_at,related_entity_type,related_entity_id,
    origin,source_attention_key
  ) values (
    p_org_id,v_title,v_description,p_priority,p_assignee_membership_id,
    v_actor.actor_membership_id,p_due_at,'service_obligation_occurrence',
    p_service_obligation_occurrence_id,'service_occurrence',null
  ) returning id into v_task_id;
  v_snapshot := public.finish_task_operation(
    p_org_id,p_operation_id,'create_from_service_occurrence',v_fingerprint,
    v_task_id,v_actor.actor_membership_id,'created',null,
    pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
      'title',v_title,'description',v_description,'status','open',
      'priority',p_priority,'assignee_membership_id',p_assignee_membership_id,
      'due_at',p_due_at,
      'related_entity_type','service_obligation_occurrence',
      'related_entity_id',p_service_obligation_occurrence_id,
      'origin','service_occurrence'
    ))
  );
  return query select * from public.task_result_from_snapshot(v_snapshot,false);
exception
  when unique_violation then
    if exists (
      select 1 from public.tasks as task
      where task.organization_id = p_org_id
        and task.related_entity_id = p_service_obligation_occurrence_id
        and task.origin = 'service_occurrence'
        and task.related_entity_type = 'service_obligation_occurrence'
        and task.status in ('open','in_progress')
    ) then
      raise exception using
        errcode = '55000', message = 'TASK_SERVICE_OCCURRENCE_ALREADY_ACTIVE';
    end if;
    raise;
end
$$;

create or replace function public.assign_task(
  p_org_id uuid,
  p_task_id uuid,
  p_operation_id uuid,
  p_assignee_membership_id uuid
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if p_task_id is null or p_operation_id is null then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  v_fingerprint := public.task_request_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.task-command.v1','assign_task',p_task_id,p_assignee_membership_id
  ));
  v_snapshot := public.claim_task_operation(
    p_org_id,p_operation_id,'assign_task',v_fingerprint,
    v_actor.actor_membership_id,v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot,true);
    return;
  end if;
  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id for update;
  if not found or not public.task_existing_access_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    v_task.created_by_membership_id,v_task.assignee_membership_id,
    v_task.related_entity_type,v_task.related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed','canceled') then
    raise exception using errcode = '55000', message = 'TASK_TERMINAL';
  end if;
  if v_task.origin = 'service_occurrence'
    and v_actor.actor_role not in ('owner','administrator')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if not public.task_phase_g_assignee_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    p_assignee_membership_id,v_task.related_entity_type,
    v_task.related_entity_id,v_task.origin = 'service_occurrence'
  ) then
    raise exception using errcode = '22023', message = 'TASK_ASSIGNEE_INVALID';
  end if;
  if v_task.assignee_membership_id is not distinct from p_assignee_membership_id then
    raise exception using errcode = '55000', message = 'TASK_NO_CHANGE';
  end if;
  update public.tasks as task set assignee_membership_id = p_assignee_membership_id
  where task.organization_id = p_org_id and task.id = p_task_id;
  v_snapshot := public.finish_task_operation(
    p_org_id,p_operation_id,'assign_task',v_fingerprint,p_task_id,
    v_actor.actor_membership_id,'reassigned',
    pg_catalog.jsonb_build_object('assignee_membership_id',v_task.assignee_membership_id),
    pg_catalog.jsonb_build_object('assignee_membership_id',p_assignee_membership_id)
  );
  return query select * from public.task_result_from_snapshot(v_snapshot,false);
end
$$;

create or replace function public.update_task_relation(
  p_org_id uuid,
  p_task_id uuid,
  p_operation_id uuid,
  p_related_entity_type text,
  p_related_entity_id uuid
)
returns table(
  task_id uuid, status text, priority text, assignee_membership_id uuid,
  due_at timestamptz, completed_at timestamptz, canceled_at timestamptz,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_task_actor_context(p_org_id);
  if p_task_id is null or p_operation_id is null
    or (p_related_entity_type is null) <> (p_related_entity_id is null)
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  if p_related_entity_type = 'service_obligation_occurrence' then
    raise exception using errcode = '22023', message = 'TASK_RELATION_INVALID';
  end if;
  v_fingerprint := public.task_request_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.task-command.v1','update_task_relation',p_task_id,
    p_related_entity_type,p_related_entity_id
  ));
  v_snapshot := public.claim_task_operation(
    p_org_id,p_operation_id,'update_task_relation',v_fingerprint,
    v_actor.actor_membership_id,v_actor.actor_role
  );
  if v_snapshot is not null then
    return query select * from public.task_result_from_snapshot(v_snapshot,true);
    return;
  end if;
  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id for update;
  if not found or not public.task_existing_access_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    v_task.created_by_membership_id,v_task.assignee_membership_id,
    v_task.related_entity_type,v_task.related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed','canceled') then
    raise exception using errcode = '55000', message = 'TASK_TERMINAL';
  end if;
  if v_task.origin = 'service_occurrence' then
    raise exception using
      errcode = '55000', message = 'TASK_SERVICE_OCCURRENCE_RELATION_IMMUTABLE';
  end if;
  if v_task.related_entity_type is not distinct from p_related_entity_type
    and v_task.related_entity_id is not distinct from p_related_entity_id
  then
    raise exception using errcode = '55000', message = 'TASK_NO_CHANGE';
  end if;
  if not public.task_relation_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    p_related_entity_type,p_related_entity_id
  ) then
    raise exception using errcode = '22023', message = 'TASK_RELATION_INVALID';
  end if;
  if not public.task_phase_g_assignee_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    v_task.assignee_membership_id,p_related_entity_type,p_related_entity_id,false
  ) then
    raise exception using errcode = '22023', message = 'TASK_ASSIGNEE_INVALID';
  end if;
  update public.tasks as task
  set related_entity_type = p_related_entity_type,
      related_entity_id = p_related_entity_id
  where task.organization_id = p_org_id and task.id = p_task_id;
  v_snapshot := public.finish_task_operation(
    p_org_id,p_operation_id,'update_task_relation',v_fingerprint,p_task_id,
    v_actor.actor_membership_id,'relation_changed',
    pg_catalog.jsonb_build_object(
      'related_entity_type',v_task.related_entity_type,
      'related_entity_id',v_task.related_entity_id),
    pg_catalog.jsonb_build_object(
      'related_entity_type',p_related_entity_type,
      'related_entity_id',p_related_entity_id)
  );
  return query select * from public.task_result_from_snapshot(v_snapshot,false);
end
$$;

-- Preserve the accepted Phase F branches behind an internal helper and expose
-- one new closed selector that deliberately excludes Occurrences.
alter function public.get_task_relation_options(uuid, text, integer)
  rename to task_relation_options_phase_f;
revoke all on function public.task_relation_options_phase_f(uuid, text, integer)
  from public, anon, authenticated, service_role;

create function public.get_task_relation_options(
  p_org_id uuid,
  p_relation_type text,
  p_limit integer default 100
)
returns table(
  relation_type text,
  relation_id uuid,
  display_label text,
  secondary_label text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  if p_relation_type is null or p_relation_type not in (
    'campaign','advertiser','opportunity','placement','artwork_package',
    'payment_receipt','production_package','printer_submission',
    'client','client_service','service_obligation'
  ) or p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);

  if p_relation_type in (
    'campaign','advertiser','opportunity','placement','artwork_package',
    'payment_receipt','production_package','printer_submission'
  ) then
    return query select * from public.task_relation_options_phase_f(
      p_org_id,p_relation_type,p_limit
    );
    return;
  end if;

  if not (case p_relation_type
    when 'client' then v_actor.actor_role in (
      'owner','administrator','sales_manager','finance','salesperson')
    when 'client_service' then v_actor.actor_role in (
      'owner','administrator','sales_manager','finance','salesperson')
    when 'service_obligation' then v_actor.actor_role in (
      'owner','administrator','sales_manager','salesperson')
    else false end)
  then
    return;
  end if;

  if p_relation_type = 'client' then
    return query
    select 'client'::text,candidate.id,candidate.label,null::text
    from (
      select client.id,pg_catalog.btrim(client.name) as label
      from public.clients as client
      where client.organization_id = p_org_id
        and (
          v_actor.actor_role in ('owner','administrator','sales_manager','finance')
          or (v_actor.actor_role = 'salesperson'
            and client.primary_account_owner_membership_id = v_actor.actor_membership_id)
        )
    ) as candidate
    where public.task_safe_history_text(candidate.label,500)
    order by pg_catalog.lower(candidate.label) collate "C",candidate.id
    limit p_limit;
  elsif p_relation_type = 'client_service' then
    return query
    select 'client_service'::text,candidate.id,candidate.label,candidate.secondary
    from (
      select client_service.id,pg_catalog.btrim(definition.name) as label,
        case client_service.status
          when 'draft' then 'Draft' when 'active' then 'Active'
          when 'paused' then 'Paused' else 'Ended' end as secondary
      from public.client_services as client_service
      join public.clients as client
        on client.organization_id = client_service.organization_id
        and client.id = client_service.client_id
      join public.service_definitions as definition
        on definition.organization_id = client_service.organization_id
        and definition.id = client_service.service_definition_id
      where client_service.organization_id = p_org_id
        and (
          v_actor.actor_role in ('owner','administrator','sales_manager')
          or (v_actor.actor_role = 'finance' and client_service.status <> 'draft')
          or (v_actor.actor_role = 'salesperson'
            and client.primary_account_owner_membership_id = v_actor.actor_membership_id
            and client_service.status <> 'draft')
        )
    ) as candidate
    where public.task_safe_history_text(candidate.label,500)
      and public.task_safe_history_text(candidate.secondary,200)
    order by pg_catalog.lower(candidate.label) collate "C",candidate.id
    limit p_limit;
  else
    return query
    select 'service_obligation'::text,candidate.id,candidate.label,candidate.secondary
    from (
      select obligation.id,pg_catalog.btrim(obligation.title) as label,
        case obligation.status
          when 'draft' then 'Draft' when 'active' then 'Active'
          else 'Retired' end as secondary
      from public.service_obligations as obligation
      join public.client_services as client_service
        on client_service.organization_id = obligation.organization_id
        and client_service.id = obligation.client_service_id
      join public.clients as client
        on client.organization_id = client_service.organization_id
        and client.id = client_service.client_id
      where obligation.organization_id = p_org_id
        and (
          v_actor.actor_role in ('owner','administrator','sales_manager')
          or (v_actor.actor_role = 'salesperson'
            and client.primary_account_owner_membership_id = v_actor.actor_membership_id
            and obligation.status = 'active')
        )
    ) as candidate
    where public.task_safe_history_text(candidate.label,500)
      and public.task_safe_history_text(candidate.secondary,200)
    order by pg_catalog.lower(candidate.label) collate "C",candidate.id
    limit p_limit;
  end if;
end
$$;

create or replace function public.task_history_relation_display(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_relation_type text,
  p_relation_id_text text
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_relation_id uuid;
  v_label text;
begin
  if p_relation_type is null and p_relation_id_text is null then
    return 'No relation';
  end if;
  if p_relation_type not in (
    'campaign','advertiser','opportunity','placement','artwork_package',
    'payment_receipt','production_package','printer_submission','client',
    'client_service','service_obligation','service_obligation_occurrence'
  ) or p_relation_id_text is null or p_relation_id_text !~
    '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  then return null;
  end if;
  v_relation_id := p_relation_id_text::uuid;
  if not public.task_read_relation_permitted(
    p_org_id,p_actor_membership_id,p_actor_role,p_relation_type,v_relation_id
  ) then return null;
  end if;
  v_label := public.task_read_related_label(p_org_id,p_relation_type,v_relation_id);
  if not public.task_safe_history_text(v_label,500) then return null; end if;
  return case p_relation_type
    when 'campaign' then 'Campaign: ' || v_label
    when 'advertiser' then 'Advertiser: ' || v_label
    when 'opportunity' then 'Opportunity: ' || v_label
    when 'placement' then 'Placement: ' || v_label
    when 'artwork_package' then 'Artwork package: ' || v_label
    when 'payment_receipt' then 'Payment receipt: ' || v_label
    when 'production_package' then 'Production package: ' || v_label
    when 'printer_submission' then 'Printer submission: ' || v_label
    when 'client' then 'Client: ' || v_label
    when 'client_service' then 'Client service: ' || v_label
    when 'service_obligation' then 'Service obligation: ' || v_label
    else 'Service occurrence: ' || v_label
  end;
end
$$;

create function public.get_service_occurrence_task_assignee_options(
  p_org_id uuid,
  p_occurrence_id uuid
)
returns table(
  membership_id uuid,
  display_name text,
  role public.organization_role
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_occurrence_id is null or not exists (
    select 1
    from public.service_obligation_occurrences as occurrence
    join public.service_obligations as obligation
      on obligation.organization_id = occurrence.organization_id
      and obligation.id = occurrence.service_obligation_id
      and obligation.client_service_id = occurrence.client_service_id
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    where occurrence.organization_id = p_org_id
      and occurrence.id = p_occurrence_id
  ) then
    raise exception using
      errcode = '22023', message = 'TASK_SERVICE_OCCURRENCE_NOT_AVAILABLE';
  end if;
  return query
  select membership.id,
    coalesce(nullif(pg_catalog.btrim(profile.display_name),''),'Team member'),
    membership.role
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  where membership.organization_id = p_org_id
    and membership.status = 'active'
    and membership.role in ('owner','administrator')
  order by pg_catalog.lower(
    coalesce(nullif(pg_catalog.btrim(profile.display_name),''),'Team member')
  ) collate "C",membership.id;
end
$$;

create or replace function public.get_tasks(
  p_org_id uuid,
  p_scope text default 'active',
  p_limit integer default 100
)
returns table(
  task_id uuid,title text,description text,status text,priority text,
  due_at timestamptz,is_overdue boolean,assignee_display_name text,
  has_assignee boolean,related_entity_type text,related_display_label text,
  origin text,created_at timestamptz,updated_at timestamptz,
  completed_at timestamptz,canceled_at timestamptz,can_start boolean,
  can_return_to_open boolean,can_complete boolean,can_cancel boolean,
  can_reassign boolean,can_edit_details boolean,can_change_due_at boolean,
  can_change_priority boolean,can_change_relation boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
begin
  if p_scope is null or p_scope not in ('active','completed','canceled','all')
    or p_limit is null or p_limit not between 1 and 200
  then raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  return query
  with projected as (
    select task.*,relation_access.permitted as relation_permitted,
      v_actor.actor_membership_id in (
        task.created_by_membership_id,
        coalesce(task.assignee_membership_id,task.created_by_membership_id)
      ) as personal_lineage,
      case
        when v_actor.actor_role in ('owner','administrator') then true
        when v_actor.actor_role = 'salesperson'
          and v_actor.actor_membership_id not in (
            task.created_by_membership_id,
            coalesce(task.assignee_membership_id,task.created_by_membership_id)
          ) then false
        when task.related_entity_type is null then
          v_actor.actor_membership_id in (
            task.created_by_membership_id,
            coalesce(task.assignee_membership_id,task.created_by_membership_id)
          )
        else relation_access.permitted
      end as command_access
    from public.tasks as task
    cross join lateral (
      select public.task_read_relation_permitted(
        p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
        task.related_entity_type,task.related_entity_id
      ) as permitted
    ) as relation_access
    where task.organization_id = p_org_id
  ), visible as (
    select * from projected as candidate
    where (
      candidate.command_access
      or (candidate.related_entity_type in (
        'client','client_service','service_obligation',
        'service_obligation_occurrence'
      ) and candidate.personal_lineage)
    ) and case p_scope
      when 'active' then candidate.status in ('open','in_progress')
      when 'completed' then candidate.status = 'completed'
      when 'canceled' then candidate.status = 'canceled'
      else true end
  )
  select task.id,task.title,task.description,task.status,task.priority,task.due_at,
    task.status in ('open','in_progress') and task.due_at is not null
      and task.due_at < v_statement_at,
    case
      when task.assignee_membership_id is null then null
      when assignee.status = 'active' and assignee_profile.status = 'active'
        then coalesce(nullif(pg_catalog.btrim(assignee_profile.display_name),''),'Team member')
      else coalesce(nullif(pg_catalog.btrim(assignee_profile.display_name),''),'Unavailable member') || ' (inactive)'
    end,
    task.assignee_membership_id is not null,
    case when task.relation_permitted then task.related_entity_type else null end,
    case when task.relation_permitted then public.task_read_related_label(
      p_org_id,task.related_entity_type,task.related_entity_id) else null end,
    task.origin,task.created_at,task.updated_at,task.completed_at,task.canceled_at,
    task.command_access and task.status = 'open',
    task.command_access and task.status = 'in_progress',
    task.command_access and task.status in ('open','in_progress'),
    task.command_access and task.status in ('open','in_progress'),
    task.command_access and task.status in ('open','in_progress')
      and (task.origin <> 'service_occurrence'
        or v_actor.actor_role in ('owner','administrator')),
    task.command_access and task.status in ('open','in_progress'),
    task.command_access and task.status in ('open','in_progress'),
    task.command_access and task.status in ('open','in_progress'),
    task.command_access and task.status in ('open','in_progress')
      and task.origin <> 'service_occurrence'
  from visible as task
  left join public.organization_memberships as assignee
    on assignee.organization_id = task.organization_id
    and assignee.id = task.assignee_membership_id
  left join public.profiles as assignee_profile
    on assignee_profile.id = assignee.user_id
  order by
    case when task.status in ('open','in_progress') then 0 else 1 end,
    case when task.status in ('open','in_progress') then
      case task.priority when 'urgent' then 0 when 'high' then 1 else 2 end
      else 0 end,
    case when task.status in ('open','in_progress') then
      case when task.due_at is not null and task.due_at < v_statement_at then 0 else 1 end
      else 0 end,
    case when task.status in ('open','in_progress') then task.due_at end asc nulls last,
    case when task.status in ('open','in_progress') then task.created_at end asc,
    case when task.status not in ('open','in_progress') then
      coalesce(task.completed_at,task.canceled_at) end desc nulls last,
    task.id
  limit p_limit;
end
$$;

create or replace function public.get_task_assignable_members(
  p_org_id uuid,
  p_task_id uuid
)
returns table(
  membership_id uuid,
  display_name text,
  role public.organization_role
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_relation_permitted boolean;
  v_access_permitted boolean;
begin
  if p_task_id is null then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id;
  if not found then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  v_relation_permitted := public.task_read_relation_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    v_task.related_entity_type,v_task.related_entity_id
  );
  v_access_permitted := case
    when v_actor.actor_role in ('owner','administrator') then true
    when v_actor.actor_role = 'salesperson'
      and v_actor.actor_membership_id not in (
        v_task.created_by_membership_id,
        coalesce(v_task.assignee_membership_id,v_task.created_by_membership_id)
      ) then false
    when v_task.related_entity_type is null then
      v_actor.actor_membership_id in (
        v_task.created_by_membership_id,
        coalesce(v_task.assignee_membership_id,v_task.created_by_membership_id)
      )
    else v_relation_permitted end;
  if not v_access_permitted then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed','canceled') then return; end if;
  if v_task.origin = 'service_occurrence'
    and v_actor.actor_role not in ('owner','administrator')
  then return;
  end if;

  return query
  select membership.id,
    coalesce(nullif(pg_catalog.btrim(profile.display_name),''),'Team member'),
    membership.role
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id and profile.status = 'active'
  where membership.organization_id = p_org_id
    and membership.status = 'active'
    and membership.role <> 'advertiser'
    and case
      when v_actor.actor_role in ('owner','administrator') then true
      when v_actor.actor_role = 'sales_manager' then membership.role in (
        'owner','administrator','sales_manager','salesperson','designer')
      when v_actor.actor_role = 'finance' then membership.role in (
        'owner','administrator','finance')
      when v_actor.actor_role = 'designer' then membership.role in (
        'owner','administrator','designer')
      when v_actor.actor_role = 'salesperson' then
        membership.id = v_actor.actor_membership_id
      else false end
    and (
      v_task.related_entity_type not in (
        'client','client_service','service_obligation',
        'service_obligation_occurrence'
      )
      or (
        v_task.origin = 'service_occurrence'
        and membership.role in ('owner','administrator')
      )
      or (
        v_task.origin <> 'service_occurrence'
        and public.task_read_relation_permitted(
          p_org_id,membership.id,membership.role,
          v_task.related_entity_type,v_task.related_entity_id
        )
      )
    )
  order by pg_catalog.lower(
    coalesce(nullif(pg_catalog.btrim(profile.display_name),''),'Team member')
  ) collate "C",membership.id;
end
$$;

create or replace function public.get_task_history(
  p_org_id uuid,
  p_task_id uuid,
  p_limit integer default 100
)
returns table(
  event_type text,actor_display_name text,occurred_at timestamptz,
  summary_text text,field_name text,previous_display_value text,
  new_display_value text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_relation_permitted boolean;
  v_command_access boolean;
  v_visible boolean;
begin
  if p_task_id is null or p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  select task.* into v_task from public.tasks as task
  where task.organization_id = p_org_id and task.id = p_task_id;
  if not found then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  v_relation_permitted := public.task_read_relation_permitted(
    p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
    v_task.related_entity_type,v_task.related_entity_id
  );
  v_command_access := case
    when v_actor.actor_role in ('owner','administrator') then true
    when v_actor.actor_role = 'salesperson'
      and v_actor.actor_membership_id not in (
        v_task.created_by_membership_id,
        coalesce(v_task.assignee_membership_id,v_task.created_by_membership_id)
      ) then false
    when v_task.related_entity_type is null then
      v_actor.actor_membership_id in (
        v_task.created_by_membership_id,
        coalesce(v_task.assignee_membership_id,v_task.created_by_membership_id)
      )
    else v_relation_permitted end;
  v_visible := v_command_access or (
    v_task.related_entity_type in (
      'client','client_service','service_obligation',
      'service_obligation_occurrence'
    ) and v_actor.actor_membership_id in (
      v_task.created_by_membership_id,
      coalesce(v_task.assignee_membership_id,v_task.created_by_membership_id)
    )
  );
  if not v_visible then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;

  return query
  with normalized as (
    select event.id as internal_event_id,event.event_type,
      case when public.task_safe_history_text(
        pg_catalog.btrim(actor_profile.display_name),160
      ) then pg_catalog.btrim(actor_profile.display_name)
      else 'Unavailable member' end as safe_actor,
      event.created_at,event.previous_values,event.new_values,
      case when previous_member.id is null then 'Unavailable member'
        when public.task_safe_history_text(
          pg_catalog.btrim(previous_profile.display_name),160
        ) then pg_catalog.btrim(previous_profile.display_name)
        else 'Unavailable member' end as previous_assignee,
      case when new_member.id is null then 'Unavailable member'
        when public.task_safe_history_text(
          pg_catalog.btrim(new_profile.display_name),160
        ) then pg_catalog.btrim(new_profile.display_name)
        else 'Unavailable member' end as new_assignee,
      public.task_history_relation_display(
        p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
        event.previous_values->>'related_entity_type',
        event.previous_values->>'related_entity_id'
      ) as previous_relation,
      public.task_history_relation_display(
        p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
        event.new_values->>'related_entity_type',
        event.new_values->>'related_entity_id'
      ) as new_relation
    from public.task_events as event
    left join public.organization_memberships as actor_member
      on actor_member.organization_id = event.organization_id
      and actor_member.id = event.actor_membership_id
    left join public.profiles as actor_profile on actor_profile.id = actor_member.user_id
    left join public.organization_memberships as previous_member
      on previous_member.organization_id = event.organization_id
      and previous_member.id::text = event.previous_values->>'assignee_membership_id'
    left join public.profiles as previous_profile on previous_profile.id = previous_member.user_id
    left join public.organization_memberships as new_member
      on new_member.organization_id = event.organization_id
      and new_member.id::text = event.new_values->>'assignee_membership_id'
    left join public.profiles as new_profile on new_profile.id = new_member.user_id
    where event.organization_id = p_org_id and event.task_id = p_task_id
  )
  select event.event_type,event.safe_actor,event.created_at,
    case event.event_type
      when 'created' then case when v_task.origin = 'service_occurrence'
        then 'Task created for a service occurrence.' else 'Task created.' end
      when 'started' then 'Task moved to In Progress.'
      when 'returned_to_open' then 'Task returned to Open.'
      when 'completed' then 'Task completed.'
      when 'canceled' then 'Task canceled.'
      when 'reassigned' then case
        when event.previous_values->>'assignee_membership_id' is null
          and event.new_values->>'assignee_membership_id' is not null
          then 'Assigned to ' || event.new_assignee || '.'
        when event.previous_values->>'assignee_membership_id' is not null
          and event.new_values->>'assignee_membership_id' is null
          then 'Task unassigned.'
        else 'Reassigned from ' || event.previous_assignee
          || ' to ' || event.new_assignee || '.' end
      when 'due_date_changed' then 'Task due date updated.'
      when 'priority_changed' then 'Task priority updated.'
      when 'details_updated' then case
        when event.new_values ? 'title' and event.new_values ? 'description'
          then 'Task title and description updated.'
        when event.new_values ? 'title' then 'Task title updated.'
        else 'Task description updated.' end
      else 'Task relation changed.' end,
    case event.event_type
      when 'reassigned' then 'assignee'
      when 'due_date_changed' then 'due_date'
      when 'priority_changed' then 'priority'
      when 'details_updated' then 'details'
      when 'relation_changed' then 'relation' else null end,
    case event.event_type
      when 'reassigned' then case
        when event.previous_values->>'assignee_membership_id' is null
          then 'Unassigned' else event.previous_assignee end
      when 'due_date_changed' then case
        when event.previous_values->>'due_at' is null then 'Not set'
        when event.previous_values->>'due_at' ~
          '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?([+-][0-9]{2}:[0-9]{2}|Z)$'
          then pg_catalog.to_char(
            (event.previous_values->>'due_at')::timestamptz at time zone 'UTC',
            'YYYY-MM-DD HH24:MI UTC') else 'Unavailable' end
      when 'priority_changed' then case event.previous_values->>'priority'
        when 'normal' then 'Normal' when 'high' then 'High'
        when 'urgent' then 'Urgent' else 'Unavailable' end
      when 'relation_changed' then event.previous_relation else null end,
    case event.event_type
      when 'reassigned' then case
        when event.new_values->>'assignee_membership_id' is null
          then 'Unassigned' else event.new_assignee end
      when 'due_date_changed' then case
        when event.new_values->>'due_at' is null then 'Not set'
        when event.new_values->>'due_at' ~
          '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?([+-][0-9]{2}:[0-9]{2}|Z)$'
          then pg_catalog.to_char(
            (event.new_values->>'due_at')::timestamptz at time zone 'UTC',
            'YYYY-MM-DD HH24:MI UTC') else 'Unavailable' end
      when 'priority_changed' then case event.new_values->>'priority'
        when 'normal' then 'Normal' when 'high' then 'High'
        when 'urgent' then 'Urgent' else 'Unavailable' end
      when 'relation_changed' then event.new_relation else null end
  from normalized as event
  order by event.created_at desc,event.internal_event_id desc
  limit p_limit;
end
$$;

create or replace function public.get_task_operational_follow_up(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  task_id uuid,title text,status text,priority text,due_at timestamptz,
  is_overdue boolean,assignee_inactive boolean,assignee_display_name text,
  related_entity_type text,related_display_label text,origin text,
  created_at timestamptz,can_reassign boolean,can_complete boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  return query
  with active_facts as materialized (
    select task.*,
      task.due_at is not null and task.due_at < v_statement_at as overdue,
      task.assignee_membership_id is not null and (
        assignee.status is distinct from 'active'
        or assignee_profile.status is distinct from 'active'
      ) as inactive_assignee,
      case
        when task.assignee_membership_id is null then null
        when assignee.status = 'active' and assignee_profile.status = 'active'
          then coalesce(nullif(pg_catalog.btrim(assignee_profile.display_name),''),'Team member')
        else coalesce(nullif(pg_catalog.btrim(assignee_profile.display_name),''),'Unavailable member') || ' (inactive)'
      end as safe_assignee_display_name
    from public.tasks as task
    left join public.organization_memberships as assignee
      on assignee.organization_id = task.organization_id
      and assignee.id = task.assignee_membership_id
    left join public.profiles as assignee_profile on assignee_profile.id = assignee.user_id
    where task.organization_id = p_org_id and task.status in ('open','in_progress')
  ), eligible as materialized (
    select * from active_facts as task
    where task.overdue or task.priority = 'urgent' or task.inactive_assignee
  ), projected as (
    select task.*,relation_access.permitted as relation_permitted,
      v_actor.actor_membership_id in (
        task.created_by_membership_id,
        coalesce(task.assignee_membership_id,task.created_by_membership_id)
      ) as personal_lineage,
      case
        when v_actor.actor_role in ('owner','administrator') then true
        when v_actor.actor_role = 'salesperson'
          and v_actor.actor_membership_id not in (
            task.created_by_membership_id,
            coalesce(task.assignee_membership_id,task.created_by_membership_id)
          ) then false
        when task.related_entity_type is null then
          v_actor.actor_membership_id in (
            task.created_by_membership_id,
            coalesce(task.assignee_membership_id,task.created_by_membership_id)
          )
        else relation_access.permitted end as command_access
    from eligible as task
    cross join lateral (
      select public.task_read_relation_permitted(
        p_org_id,v_actor.actor_membership_id,v_actor.actor_role,
        task.related_entity_type,task.related_entity_id
      ) as permitted
    ) as relation_access
  ), visible as (
    select * from projected as task
    where task.command_access or (
      task.related_entity_type in (
        'client','client_service','service_obligation',
        'service_obligation_occurrence'
      ) and task.personal_lineage
    )
  )
  select task.id,task.title,task.status,task.priority,task.due_at,
    task.overdue,task.inactive_assignee,task.safe_assignee_display_name,
    case when task.relation_permitted then task.related_entity_type else null end,
    case when task.relation_permitted then public.task_read_related_label(
      p_org_id,task.related_entity_type,task.related_entity_id) else null end,
    task.origin,task.created_at,
    task.command_access and (
      task.origin <> 'service_occurrence'
      or v_actor.actor_role in ('owner','administrator')
    ),
    task.command_access
  from visible as task
  order by
    case when task.overdue then 0 when task.inactive_assignee then 1
      when task.priority = 'urgent' then 2 else 3 end,
    case when task.overdue then task.due_at end asc nulls last,
    task.due_at asc nulls last,task.created_at asc,task.id asc
  limit p_limit;
end
$$;

alter function public.create_task(
  uuid,uuid,text,text,text,uuid,timestamptz,text,uuid
) owner to postgres;
alter function public.create_task_from_service_occurrence(
  uuid,uuid,uuid,text,text,text,uuid,timestamptz
) owner to postgres;
alter function public.assign_task(uuid,uuid,uuid,uuid) owner to postgres;
alter function public.update_task_relation(uuid,uuid,uuid,text,uuid)
  owner to postgres;
alter function public.task_relation_options_phase_f(uuid,text,integer)
  owner to postgres;
alter function public.get_task_relation_options(uuid,text,integer)
  owner to postgres;
alter function public.task_history_relation_display(
  uuid,uuid,public.organization_role,text,text
) owner to postgres;
alter function public.get_service_occurrence_task_assignee_options(uuid,uuid)
  owner to postgres;
alter function public.get_tasks(uuid,text,integer) owner to postgres;
alter function public.get_task_assignable_members(uuid,uuid) owner to postgres;
alter function public.get_task_history(uuid,uuid,integer) owner to postgres;
alter function public.get_task_operational_follow_up(uuid,integer)
  owner to postgres;

revoke all on function
  public.create_task_from_service_occurrence(
    uuid,uuid,uuid,text,text,text,uuid,timestamptz
  ),
  public.get_task_relation_options(uuid,text,integer),
  public.get_service_occurrence_task_assignee_options(uuid,uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.create_task_from_service_occurrence(
    uuid,uuid,uuid,text,text,text,uuid,timestamptz
  ),
  public.get_task_relation_options(uuid,text,integer),
  public.get_service_occurrence_task_assignee_options(uuid,uuid)
to authenticated;

comment on function public.create_task_from_service_occurrence(
  uuid,uuid,uuid,text,text,text,uuid,timestamptz
) is
  'Owner/Administrator-only deliberate Human Task handoff for one open authoritative Service Obligation Occurrence; idempotent in task_operations and lifecycle-independent.';
comment on function public.get_service_occurrence_task_assignee_options(uuid,uuid)
is 'Safe active Owner/Administrator Membership options for an occurrence handoff; returns no email, Profile ID, user ID, or occurrence internals.';
comment on function public.get_task_relation_options(uuid,text,integer) is
  'Bounded role-projected generic Task relation options, including Client, Client Service, and Service Obligation while deliberately excluding Occurrences.';

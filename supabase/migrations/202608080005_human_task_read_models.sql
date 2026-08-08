-- Phase F3C exposes minimal, role-safe Human Task reads. Mutation authority
-- remains exclusively in the F3B command RPCs.

create function public.resolve_task_reader_context(p_org_id uuid)
returns table(
  actor_membership_id uuid,
  actor_role public.organization_role
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  return query
  select membership.id, membership.role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = p_org_id
    and membership.user_id = v_user_id
    and membership.status = 'active'
    and membership.role in (
      'owner', 'administrator', 'sales_manager', 'salesperson',
      'designer', 'finance'
    );

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

-- Stable read counterpart to the accepted F3B relation matrix. Unlike the
-- command helper, it takes no locks and grants no mutation authority.
create function public.task_read_relation_permitted(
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
          p_actor_role in (
            'owner', 'administrator', 'sales_manager', 'finance', 'designer'
          )
          or (
            p_actor_role = 'salesperson'
            and exists (
              select 1 from public.opportunities as opportunity
              where opportunity.organization_id = p_org_id
                and opportunity.campaign_id = campaign.id
                and opportunity.assigned_membership_id = p_actor_membership_id
            )
          )
        )
    )
    when p_related_entity_type = 'advertiser' then exists (
      select 1 from public.advertisers as advertiser
      where advertiser.organization_id = p_org_id
        and advertiser.id = p_related_entity_id
        and (
          p_actor_role in (
            'owner', 'administrator', 'sales_manager', 'finance'
          )
          or (
            p_actor_role = 'salesperson'
            and exists (
              select 1 from public.opportunities as opportunity
              where opportunity.organization_id = p_org_id
                and opportunity.advertiser_id = advertiser.id
                and opportunity.assigned_membership_id = p_actor_membership_id
            )
          )
        )
    )
    when p_related_entity_type = 'opportunity' then exists (
      select 1 from public.opportunities as opportunity
      where opportunity.organization_id = p_org_id
        and opportunity.id = p_related_entity_id
        and (
          p_actor_role in (
            'owner', 'administrator', 'sales_manager', 'finance'
          )
          or (
            p_actor_role = 'salesperson'
            and opportunity.assigned_membership_id = p_actor_membership_id
          )
        )
    )
    when p_related_entity_type = 'placement' then exists (
      select 1
      from public.placements as placement
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      where placement.organization_id = p_org_id
        and placement.id = p_related_entity_id
        and (
          p_actor_role in (
            'owner', 'administrator', 'sales_manager', 'finance', 'designer'
          )
          or (
            p_actor_role = 'salesperson'
            and p_actor_membership_id in (
              placement.assigned_membership_id,
              opportunity.assigned_membership_id
            )
          )
        )
    )
    when p_related_entity_type = 'artwork_package' then exists (
      select 1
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
          p_actor_role in (
            'owner', 'administrator', 'sales_manager', 'designer'
          )
          or (
            p_actor_role = 'salesperson'
            and p_actor_membership_id in (
              placement.assigned_membership_id,
              opportunity.assigned_membership_id
            )
          )
        )
    )
    when p_related_entity_type = 'payment_receipt' then exists (
      select 1 from public.payment_receipts as receipt
      where receipt.organization_id = p_org_id
        and receipt.id = p_related_entity_id
        and p_actor_role in ('owner', 'administrator', 'finance')
    )
    when p_related_entity_type = 'production_package' then exists (
      select 1 from public.campaign_production_packages as package
      where package.organization_id = p_org_id
        and package.id = p_related_entity_id
        and p_actor_role in ('owner', 'administrator', 'designer')
    )
    when p_related_entity_type = 'printer_submission' then exists (
      select 1 from public.campaign_printer_submissions as submission
      where submission.organization_id = p_org_id
        and submission.id = p_related_entity_id
        and p_actor_role in ('owner', 'administrator', 'designer')
    )
    else false
  end
$$;

create function public.task_read_related_label(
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
    when 'campaign' then (
      select campaign.name
      from public.campaigns as campaign
      where campaign.organization_id = p_org_id
        and campaign.id = p_related_entity_id
    )
    when 'advertiser' then (
      select advertiser.name
      from public.advertisers as advertiser
      where advertiser.organization_id = p_org_id
        and advertiser.id = p_related_entity_id
    )
    when 'opportunity' then (
      select advertiser.name || coalesce(' — ' || campaign.name, '')
      from public.opportunities as opportunity
      join public.advertisers as advertiser
        on advertiser.organization_id = opportunity.organization_id
        and advertiser.id = opportunity.advertiser_id
      left join public.campaigns as campaign
        on campaign.organization_id = opportunity.organization_id
        and campaign.id = opportunity.campaign_id
      where opportunity.organization_id = p_org_id
        and opportunity.id = p_related_entity_id
    )
    when 'placement' then (
      select advertiser.name || ' — ' || campaign.name
        || ' — ' || slot.identifier
      from public.placements as placement
      join public.advertisers as advertiser
        on advertiser.organization_id = placement.organization_id
        and advertiser.id = placement.advertiser_id
      join public.campaigns as campaign
        on campaign.organization_id = placement.organization_id
        and campaign.id = placement.campaign_id
      join public.campaign_slots as slot
        on slot.organization_id = placement.organization_id
        and slot.id = placement.campaign_slot_id
      where placement.organization_id = p_org_id
        and placement.id = p_related_entity_id
    )
    when 'artwork_package' then (
      select campaign.name || ' — ' || advertiser.name
      from public.artwork_packages as package
      join public.placements as placement
        on placement.organization_id = package.organization_id
        and placement.id = package.placement_id
      join public.campaigns as campaign
        on campaign.organization_id = placement.organization_id
        and campaign.id = placement.campaign_id
      join public.advertisers as advertiser
        on advertiser.organization_id = placement.organization_id
        and advertiser.id = placement.advertiser_id
      where package.organization_id = p_org_id
        and package.id = p_related_entity_id
    )
    when 'payment_receipt' then (
      select advertiser.name || ' payment receipt'
      from public.payment_receipts as receipt
      join public.advertisers as advertiser
        on advertiser.organization_id = receipt.organization_id
        and advertiser.id = receipt.advertiser_id
      where receipt.organization_id = p_org_id
        and receipt.id = p_related_entity_id
    )
    when 'production_package' then (
      select campaign.name
      from public.campaign_production_packages as package
      join public.campaigns as campaign
        on campaign.organization_id = package.organization_id
        and campaign.id = package.campaign_id
      where package.organization_id = p_org_id
        and package.id = p_related_entity_id
    )
    when 'printer_submission' then (
      select campaign.name
      from public.campaign_printer_submissions as submission
      join public.campaigns as campaign
        on campaign.organization_id = submission.organization_id
        and campaign.id = submission.campaign_id
      where submission.organization_id = p_org_id
        and submission.id = p_related_entity_id
    )
    else null
  end
$$;

create function public.get_tasks(
  p_org_id uuid,
  p_scope text default 'active',
  p_limit integer default 100
)
returns table(
  task_id uuid,
  title text,
  description text,
  status text,
  priority text,
  due_at timestamptz,
  is_overdue boolean,
  assignee_display_name text,
  has_assignee boolean,
  related_entity_type text,
  related_display_label text,
  origin text,
  created_at timestamptz,
  updated_at timestamptz,
  completed_at timestamptz,
  canceled_at timestamptz,
  can_start boolean,
  can_return_to_open boolean,
  can_complete boolean,
  can_cancel boolean,
  can_reassign boolean,
  can_edit_details boolean,
  can_change_due_at boolean,
  can_change_priority boolean,
  can_change_relation boolean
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
  if p_scope is null
    or p_scope not in ('active', 'completed', 'canceled', 'all')
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  return query
  with projected as (
    select
      task.*,
      relation_access.permitted as relation_permitted,
      case
        when v_actor.actor_role in ('owner', 'administrator') then true
        when v_actor.actor_role = 'salesperson'
          and v_actor.actor_membership_id not in (
            task.created_by_membership_id,
            coalesce(task.assignee_membership_id, task.created_by_membership_id)
          ) then false
        when task.related_entity_type is null then
          v_actor.actor_membership_id in (
            task.created_by_membership_id,
            coalesce(task.assignee_membership_id, task.created_by_membership_id)
          )
        else relation_access.permitted
      end as command_access
    from public.tasks as task
    cross join lateral (
      select public.task_read_relation_permitted(
        p_org_id,
        v_actor.actor_membership_id,
        v_actor.actor_role,
        task.related_entity_type,
        task.related_entity_id
      ) as permitted
    ) as relation_access
    where task.organization_id = p_org_id
  ), visible as (
    select *
    from projected as candidate
    where candidate.command_access
      and case p_scope
        when 'active' then candidate.status in ('open', 'in_progress')
        when 'completed' then candidate.status = 'completed'
        when 'canceled' then candidate.status = 'canceled'
        else true
      end
  )
  select
    task.id,
    task.title,
    task.description,
    task.status,
    task.priority,
    task.due_at,
    task.status in ('open', 'in_progress')
      and task.due_at is not null
      and task.due_at < v_statement_at,
    case
      when task.assignee_membership_id is null then null
      when assignee.status = 'active' and assignee_profile.status = 'active'
        then coalesce(nullif(pg_catalog.btrim(assignee_profile.display_name), ''), 'Team member')
      else coalesce(nullif(pg_catalog.btrim(assignee_profile.display_name), ''), 'Unavailable member')
        || ' (inactive)'
    end,
    task.assignee_membership_id is not null,
    case when task.relation_permitted then task.related_entity_type else null end,
    case when task.relation_permitted then public.task_read_related_label(
      p_org_id, task.related_entity_type, task.related_entity_id
    ) else null end,
    task.origin,
    task.created_at,
    task.updated_at,
    task.completed_at,
    task.canceled_at,
    task.command_access and task.status = 'open',
    task.command_access and task.status = 'in_progress',
    task.command_access and task.status in ('open', 'in_progress'),
    task.command_access and task.status in ('open', 'in_progress'),
    task.command_access and task.status in ('open', 'in_progress'),
    task.command_access and task.status in ('open', 'in_progress'),
    task.command_access and task.status in ('open', 'in_progress'),
    task.command_access and task.status in ('open', 'in_progress'),
    task.command_access and task.status in ('open', 'in_progress')
  from visible as task
  left join public.organization_memberships as assignee
    on assignee.organization_id = task.organization_id
    and assignee.id = task.assignee_membership_id
  left join public.profiles as assignee_profile
    on assignee_profile.id = assignee.user_id
  order by
    case when task.status in ('open', 'in_progress') then 0 else 1 end,
    case when task.status in ('open', 'in_progress') then
      case task.priority when 'urgent' then 0 when 'high' then 1 else 2 end
      else 0
    end,
    case when task.status in ('open', 'in_progress') then
      case when task.due_at is not null and task.due_at < v_statement_at then 0 else 1 end
      else 0
    end,
    case when task.status in ('open', 'in_progress') then task.due_at end asc nulls last,
    case when task.status in ('open', 'in_progress') then task.created_at end asc,
    case when task.status not in ('open', 'in_progress') then
      coalesce(task.completed_at, task.canceled_at)
    end desc nulls last,
    task.id
  limit p_limit;
end
$$;

create function public.get_task_assignable_members_for_creation(p_org_id uuid)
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
  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  return query
  select
    membership.id,
    coalesce(nullif(pg_catalog.btrim(profile.display_name), ''), 'Team member'),
    membership.role
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
  where membership.organization_id = p_org_id
    and membership.status = 'active'
    and membership.role <> 'advertiser'
    and case
      when v_actor.actor_role in ('owner', 'administrator') then true
      when v_actor.actor_role = 'sales_manager' then membership.role in (
        'owner', 'administrator', 'sales_manager', 'salesperson', 'designer'
      )
      when v_actor.actor_role = 'finance' then membership.role in (
        'owner', 'administrator', 'finance'
      )
      when v_actor.actor_role = 'designer' then membership.role in (
        'owner', 'administrator', 'designer'
      )
      when v_actor.actor_role = 'salesperson' then
        membership.id = v_actor.actor_membership_id
      else false
    end
  order by pg_catalog.lower(
    coalesce(nullif(pg_catalog.btrim(profile.display_name), ''), 'Team member')
  ), membership.id;
end
$$;

create function public.get_task_assignable_members(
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

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  select task.* into v_task
  from public.tasks as task
  where task.organization_id = p_org_id
    and task.id = p_task_id;

  if not found then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;

  v_relation_permitted := public.task_read_relation_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_task.related_entity_type, v_task.related_entity_id
  );
  v_access_permitted := case
    when v_actor.actor_role in ('owner', 'administrator') then true
    when v_actor.actor_role = 'salesperson'
      and v_actor.actor_membership_id not in (
        v_task.created_by_membership_id,
        coalesce(v_task.assignee_membership_id, v_task.created_by_membership_id)
      ) then false
    when v_task.related_entity_type is null then
      v_actor.actor_membership_id in (
        v_task.created_by_membership_id,
        coalesce(v_task.assignee_membership_id, v_task.created_by_membership_id)
      )
    else v_relation_permitted
  end;

  if not v_access_permitted then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;
  if v_task.status in ('completed', 'canceled') then
    return;
  end if;

  return query
  select * from public.get_task_assignable_members_for_creation(p_org_id);
end
$$;

alter function public.resolve_task_reader_context(uuid) owner to postgres;
alter function public.task_read_relation_permitted(uuid, uuid, public.organization_role, text, uuid) owner to postgres;
alter function public.task_read_related_label(uuid, text, uuid) owner to postgres;
alter function public.get_tasks(uuid, text, integer) owner to postgres;
alter function public.get_task_assignable_members_for_creation(uuid) owner to postgres;
alter function public.get_task_assignable_members(uuid, uuid) owner to postgres;

revoke all on function
  public.resolve_task_reader_context(uuid),
  public.task_read_relation_permitted(uuid, uuid, public.organization_role, text, uuid),
  public.task_read_related_label(uuid, text, uuid),
  public.get_tasks(uuid, text, integer),
  public.get_task_assignable_members_for_creation(uuid),
  public.get_task_assignable_members(uuid, uuid)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_tasks(uuid, text, integer),
  public.get_task_assignable_members_for_creation(uuid),
  public.get_task_assignable_members(uuid, uuid)
to authenticated;

comment on function public.get_tasks(uuid, text, integer) is
  'Role-safe Human Task list projection with read-time overdue state and no internal relation, operation, or attention identifiers.';
comment on function public.get_task_assignable_members_for_creation(uuid) is
  'Minimal active internal Membership options permitted by the F3B assignment matrix for Task creation.';
comment on function public.get_task_assignable_members(uuid, uuid) is
  'Minimal active internal Membership options for one visible, non-terminal Task.';

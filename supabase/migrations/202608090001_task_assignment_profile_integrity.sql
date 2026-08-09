-- Phase F7 closes the remaining active-assignee parity gap. A Membership is
-- assignable only while both the Membership and its backing Profile are
-- active, and an existing assignee is operationally inactive when either
-- side of that identity pair is no longer active.

create or replace function public.task_assignee_permitted(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_assignee_membership_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_target_role public.organization_role;
begin
  if p_assignee_membership_id is null then
    return true;
  end if;

  select membership.role
  into v_target_role
  from public.organization_memberships as membership
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
  where membership.organization_id = p_org_id
    and membership.id = p_assignee_membership_id
    and membership.status = 'active'
    and membership.role <> 'advertiser'
  for key share of membership, profile;

  if not found then
    return false;
  end if;

  return case
    when p_actor_role in ('owner', 'administrator') then true
    when p_actor_role = 'sales_manager' then
      v_target_role in (
        'owner', 'administrator', 'sales_manager', 'salesperson', 'designer'
      )
    when p_actor_role = 'finance' then
      v_target_role in ('owner', 'administrator', 'finance')
    when p_actor_role = 'designer' then
      v_target_role in ('owner', 'administrator', 'designer')
    when p_actor_role = 'salesperson' then
      p_assignee_membership_id = p_actor_membership_id
    else false
  end;
end
$$;

create or replace function public.get_task_operational_follow_up(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  task_id uuid,
  title text,
  status text,
  priority text,
  due_at timestamptz,
  is_overdue boolean,
  assignee_inactive boolean,
  assignee_display_name text,
  related_entity_type text,
  related_display_label text,
  origin text,
  created_at timestamptz,
  can_reassign boolean,
  can_complete boolean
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

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  return query
  with active_tasks as materialized (
    select task.*
    from public.tasks as task
    where task.organization_id = p_org_id
      and task.status in ('open', 'in_progress')
  ), active_facts as materialized (
    select
      task.*,
      task.due_at is not null and task.due_at < v_statement_at as overdue,
      task.assignee_membership_id is not null
        and (
          assignee.status is distinct from 'active'
          or assignee_profile.status is distinct from 'active'
        ) as inactive_assignee,
      case
        when task.assignee_membership_id is null then null
        when assignee.status = 'active' and assignee_profile.status = 'active'
          then coalesce(
            nullif(pg_catalog.btrim(assignee_profile.display_name), ''),
            'Team member'
          )
        else coalesce(
          nullif(pg_catalog.btrim(assignee_profile.display_name), ''),
          'Unavailable member'
        ) || ' (inactive)'
      end as safe_assignee_display_name
    from active_tasks as task
    left join public.organization_memberships as assignee
      on assignee.organization_id = task.organization_id
      and assignee.id = task.assignee_membership_id
    left join public.profiles as assignee_profile
      on assignee_profile.id = assignee.user_id
  ), eligible as materialized (
    select task.*
    from active_facts as task
    where task.overdue
      or task.priority = 'urgent'
      or task.inactive_assignee
  ), projected as (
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
    from eligible as task
    cross join lateral (
      select public.task_read_relation_permitted(
        p_org_id,
        v_actor.actor_membership_id,
        v_actor.actor_role,
        task.related_entity_type,
        task.related_entity_id
      ) as permitted
    ) as relation_access
  ), visible as (
    select task.*
    from projected as task
    where task.command_access
  )
  select
    task.id,
    task.title,
    task.status,
    task.priority,
    task.due_at,
    task.overdue,
    task.inactive_assignee,
    task.safe_assignee_display_name,
    case when task.relation_permitted then task.related_entity_type else null end,
    case when task.relation_permitted then public.task_read_related_label(
      p_org_id, task.related_entity_type, task.related_entity_id
    ) else null end,
    task.origin,
    task.created_at,
    task.command_access,
    task.command_access
  from visible as task
  order by
    case
      when task.overdue then 0
      when task.inactive_assignee then 1
      when task.priority = 'urgent' then 2
      else 3
    end,
    case when task.overdue then task.due_at end asc nulls last,
    task.due_at asc nulls last,
    task.created_at asc,
    task.id asc
  limit p_limit;
end
$$;

alter function public.task_assignee_permitted(
  uuid, uuid, public.organization_role, uuid
) owner to postgres;
alter function public.get_task_operational_follow_up(uuid, integer)
  owner to postgres;

revoke all on function public.task_assignee_permitted(
  uuid, uuid, public.organization_role, uuid
) from public, anon, authenticated, service_role;
revoke all on function public.get_task_operational_follow_up(uuid, integer)
  from public, anon, authenticated, service_role;

grant execute on function public.get_task_operational_follow_up(uuid, integer)
  to authenticated;

comment on function public.get_task_operational_follow_up(uuid, integer) is
  'Role-safe active Human Task follow-up projection for overdue, urgent, or inactive-Membership/Profile assignee Tasks; separate from operational attention.';

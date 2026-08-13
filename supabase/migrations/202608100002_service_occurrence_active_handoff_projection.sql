-- Expose only the bounded active Task handoff state needed to operate a
-- Service Obligation Occurrence. The occurrence read remains the authority
-- boundary and resolves every row in one joined query.

drop function public.get_service_obligation_occurrences(
  uuid, uuid, text, integer
);

create function public.get_service_obligation_occurrences(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_scope text default 'open',
  p_limit integer default 100
)
returns table(
  service_obligation_occurrence_id uuid,
  obligation_code text,
  obligation_title text,
  scheduled_on date,
  status text,
  is_overdue boolean,
  satisfied_at timestamptz,
  waived_at timestamptz,
  resolution_summary text,
  created_at timestamptz,
  can_satisfy boolean,
  can_waive boolean,
  has_active_task_handoff boolean,
  active_handoff_task_id uuid,
  active_handoff_task_status text,
  active_handoff_task_title text,
  active_handoff_assignee_display_name text
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_local_today date;
  v_instant timestamptz := pg_catalog.statement_timestamp();
begin
  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);
  if p_service_obligation_id is null
    or p_scope is null or p_scope not in ('open', 'satisfied', 'waived', 'all')
    or p_limit is null or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'SERVICE_OCCURRENCE_INVALID_INPUT';
  end if;
  if v_actor.actor_role in ('finance', 'designer', 'advertiser') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_local_today := public.client_service_effective_date(p_org_id, v_instant);

  return query
  select
    occurrence.id,
    occurrence.obligation_code_snapshot,
    occurrence.obligation_title_snapshot,
    occurrence.scheduled_on,
    occurrence.status,
    occurrence.status = 'open' and occurrence.scheduled_on < v_local_today,
    occurrence.satisfied_at,
    occurrence.waived_at,
    case when v_actor.actor_role = 'salesperson'
      then null else evidence.summary end,
    occurrence.created_at,
    v_actor.actor_role in ('owner', 'administrator')
      and occurrence.status = 'open',
    v_actor.actor_role in ('owner', 'administrator')
      and occurrence.status = 'open',
    handoff.id is not null,
    handoff.id,
    handoff.status,
    handoff.title,
    case
      when handoff.assignee_membership_id is null then null
      when assignee.status = 'active' and assignee_profile.status = 'active'
        then coalesce(
          nullif(pg_catalog.btrim(assignee_profile.display_name), ''),
          'Team member'
        )
      else coalesce(
        nullif(pg_catalog.btrim(assignee_profile.display_name), ''),
        'Unavailable member'
      ) || ' (inactive)'
    end
  from public.service_obligation_occurrences as occurrence
  join public.service_obligations as obligation
    on obligation.organization_id = occurrence.organization_id
    and obligation.id = occurrence.service_obligation_id
  join public.client_services as client_service
    on client_service.organization_id = occurrence.organization_id
    and client_service.id = occurrence.client_service_id
  join public.clients as client
    on client.organization_id = client_service.organization_id
    and client.id = client_service.client_id
  left join public.service_occurrence_resolution_evidence as evidence
    on evidence.organization_id = occurrence.organization_id
    and evidence.occurrence_id = occurrence.id
  left join public.tasks as handoff
    on handoff.organization_id = occurrence.organization_id
    and handoff.related_entity_id = occurrence.id
    and handoff.origin = 'service_occurrence'
    and handoff.related_entity_type = 'service_obligation_occurrence'
    and handoff.status in ('open', 'in_progress')
  left join public.organization_memberships as assignee
    on assignee.organization_id = handoff.organization_id
    and assignee.id = handoff.assignee_membership_id
  left join public.profiles as assignee_profile
    on assignee_profile.id = assignee.user_id
  where occurrence.organization_id = p_org_id
    and occurrence.service_obligation_id = p_service_obligation_id
    and (p_scope = 'all' or occurrence.status = p_scope)
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id
          = v_actor.actor_membership_id
        and obligation.status = 'active'
      )
    )
  order by
    case when occurrence.status = 'open' then 0 else 1 end,
    case when occurrence.status = 'open' then
      case when occurrence.scheduled_on < v_local_today then 0 else 1 end
    end,
    case when occurrence.status = 'open' then occurrence.scheduled_on end,
    case when occurrence.status <> 'open'
      then coalesce(occurrence.satisfied_at, occurrence.waived_at)
    end desc,
    case when occurrence.status <> 'open' then occurrence.scheduled_on end,
    occurrence.id
  limit p_limit;
end
$$;

alter function public.get_service_obligation_occurrences(
  uuid, uuid, text, integer
) owner to postgres;

revoke all on function public.get_service_obligation_occurrences(
  uuid, uuid, text, integer
) from public, anon, authenticated, service_role;

grant execute on function public.get_service_obligation_occurrences(
  uuid, uuid, text, integer
) to authenticated;

comment on function public.get_service_obligation_occurrences(
  uuid, uuid, text, integer
) is
  'Bounded occurrence projection with at most one active deliberate Task handoff; no broad Task read authority is conferred.';

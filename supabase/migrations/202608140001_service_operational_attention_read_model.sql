-- Phase G5A derives Service Operational Attention from authoritative Service
-- Obligation Occurrences. It remains separate from F1 workflow attention and
-- F6A durable Human Task follow-up, and persists no attention state.

create function public.get_service_operational_attention(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  attention_key text,
  condition_code text,
  severity text,
  queue_scope text,
  subject_type text,
  subject_id uuid,
  client_id uuid,
  client_service_id uuid,
  service_obligation_id uuid,
  display_title text,
  display_detail text,
  scheduled_on date,
  days_relative integer,
  has_active_task_handoff boolean,
  active_task_handoff_status text,
  active_task_handoff_title text,
  active_task_handoff_assignee_display_name text,
  action_code text,
  can_act boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
  v_organization_timezone text;
  v_timezone_valid boolean := false;
  v_organization_today date;
  v_configuration_subject_hash text;
  v_configuration_subject_id uuid;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using
      errcode = '22023', message = 'SERVICE_ATTENTION_INVALID_INPUT';
  end if;

  select * into v_actor
  from public.resolve_service_obligation_actor_context(p_org_id);

  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select organization.timezone into v_organization_timezone
  from public.organizations as organization
  where organization.id = p_org_id;

  select exists (
    select 1
    from pg_catalog.pg_timezone_names as timezone_name
    where timezone_name.name = v_organization_timezone
  ) into v_timezone_valid;

  if v_timezone_valid then
    -- This captured statement instant is the only business-date input.
    v_organization_today :=
      pg_catalog.timezone(v_organization_timezone, v_statement_at)::date;
  end if;

  v_configuration_subject_hash := pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'soa1-configuration-subject', p_org_id::text
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  );
  v_configuration_subject_id := (
    pg_catalog.substring(v_configuration_subject_hash, 1, 8) || '-'
    || pg_catalog.substring(v_configuration_subject_hash, 9, 4) || '-'
    || pg_catalog.substring(v_configuration_subject_hash, 13, 4) || '-'
    || pg_catalog.substring(v_configuration_subject_hash, 17, 4) || '-'
    || pg_catalog.substring(v_configuration_subject_hash, 21, 12)
  )::uuid;

  return query
  with attention_occurrences as materialized (
    select occurrence.*
    from public.service_obligation_occurrences as occurrence
    where v_timezone_valid
      and v_actor.actor_role in (
        'owner', 'administrator', 'sales_manager', 'salesperson'
      )
      and occurrence.organization_id = p_org_id
      and occurrence.status = 'open'
      and occurrence.scheduled_on <= v_organization_today
  ), candidate_rows as (
    -- F1 has its own configuration row. This separately versioned condition
    -- makes the G5A result self-describing without merging attention domains.
    select
      'service_operational_timezone_invalid'::text as condition_code,
      'critical'::text as severity,
      'organization'::text as queue_scope,
      'organization_configuration'::text as subject_type,
      v_configuration_subject_id as subject_id,
      null::uuid as client_id,
      null::uuid as client_service_id,
      null::uuid as service_obligation_id,
      'Service attention timezone needs review'::text as display_title,
      'Service due dates cannot be evaluated until the organization timezone is corrected.'::text
        as display_detail,
      null::date as scheduled_on,
      null::integer as days_relative,
      false as has_active_task_handoff,
      null::text as active_task_handoff_status,
      null::text as active_task_handoff_title,
      null::text as active_task_handoff_assignee_display_name,
      'service_configuration_review'::text as action_code,
      true as can_act,
      1::integer as sort_class
    where not v_timezone_valid
      and v_actor.actor_role in ('owner', 'administrator')

    union all

    select
      case
        when occurrence.scheduled_on < v_organization_today
          then 'service_occurrence_overdue'
        else 'service_occurrence_due_today'
      end,
      'action_required',
      case when v_actor.actor_role = 'salesperson'
        then 'personal' else 'organization' end,
      'service_obligation_occurrence',
      occurrence.id,
      client.id,
      client_service.id,
      obligation.id,
      occurrence.obligation_title_snapshot || case
        when occurrence.scheduled_on < v_organization_today
          then ' is overdue'
        else ' is due today'
      end,
      client.name || ' · ' || definition.name
        || ' · scheduled ' || occurrence.scheduled_on::text,
      occurrence.scheduled_on,
      occurrence.scheduled_on - v_organization_today,
      handoff.id is not null,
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
      end,
      'service_obligation_review',
      v_actor.actor_role in ('owner', 'administrator'),
      case when occurrence.scheduled_on < v_organization_today
        then 2 else 3 end
    from attention_occurrences as occurrence
    join public.service_obligations as obligation
      on obligation.organization_id = occurrence.organization_id
      and obligation.id = occurrence.service_obligation_id
    join public.client_services as client_service
      on client_service.organization_id = occurrence.organization_id
      and client_service.id = occurrence.client_service_id
    join public.clients as client
      on client.organization_id = client_service.organization_id
      and client.id = client_service.client_id
    join public.service_definitions as definition
      on definition.organization_id = client_service.organization_id
      and definition.id = client_service.service_definition_id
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
    where v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id
          = v_actor.actor_membership_id
        and obligation.status = 'active'
      )
  ), keyed_rows as (
    select
      'soa1_' || pg_catalog.encode(
        extensions.digest(
          pg_catalog.convert_to(
            pg_catalog.jsonb_build_array(
              'soa1', p_org_id::text, candidate.condition_code,
              candidate.subject_type, candidate.subject_id::text
            )::text,
            'UTF8'
          ),
          'sha256'
        ),
        'hex'
      ) as attention_key,
      candidate.*
    from candidate_rows as candidate
  )
  select
    keyed.attention_key,
    keyed.condition_code,
    keyed.severity,
    keyed.queue_scope,
    keyed.subject_type,
    keyed.subject_id,
    keyed.client_id,
    keyed.client_service_id,
    keyed.service_obligation_id,
    keyed.display_title,
    keyed.display_detail,
    keyed.scheduled_on,
    keyed.days_relative,
    keyed.has_active_task_handoff,
    keyed.active_task_handoff_status,
    keyed.active_task_handoff_title,
    keyed.active_task_handoff_assignee_display_name,
    keyed.action_code,
    keyed.can_act
  from keyed_rows as keyed
  order by
    keyed.sort_class,
    keyed.scheduled_on asc nulls first,
    keyed.condition_code collate pg_catalog."C",
    keyed.subject_type collate pg_catalog."C",
    keyed.subject_id
  limit p_limit;
end
$$;

alter function public.get_service_operational_attention(uuid, integer)
  owner to postgres;

revoke all on function public.get_service_operational_attention(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_service_operational_attention(uuid, integer)
  to authenticated;

comment on function public.get_service_operational_attention(uuid, integer) is
  'Role-projected Service Operational Attention derived from open due Service Obligation Occurrences, with one bounded active Task handoff tuple and no persisted attention state.';

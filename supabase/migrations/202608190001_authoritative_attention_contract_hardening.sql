-- Harden the Command Center without persisting derived attention. Workflow,
-- Service, and Task state remain authoritative in their existing domains.

alter function public.get_tasks(uuid, text, integer)
  rename to get_tasks_unclassified_internal;
alter function public.get_task_operational_follow_up(uuid, integer)
  rename to get_task_operational_follow_up_unclassified_internal;
alter function public.get_service_operational_attention(uuid, integer)
  rename to get_service_operational_attention_unclassified_internal;
alter function public.get_service_obligation_occurrences(uuid, uuid, text, integer)
  rename to get_service_obligation_occurrences_unclassified_internal;

revoke all on function public.get_tasks_unclassified_internal(uuid, text, integer),
  public.get_task_operational_follow_up_unclassified_internal(uuid, integer),
  public.get_service_operational_attention_unclassified_internal(uuid, integer),
  public.get_service_obligation_occurrences_unclassified_internal(
    uuid, uuid, text, integer
  )
from public, anon, authenticated, service_role;

alter table public.tasks
  add column sensitivity text not null default 'restricted',
  add constraint tasks_sensitivity_check
    check (sensitivity in ('operational', 'restricted'));

update public.tasks set sensitivity = 'restricted';

create function public.enforce_task_sensitivity()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    -- Existing creation RPCs accept human-authored text, so every current
    -- write path remains fail-closed until a classified writer is introduced.
    new.sensitivity := 'restricted';
    if new.origin = 'from_attention' and exists (
      select 1 from public.tasks as active_task
      where active_task.organization_id = new.organization_id
        and active_task.origin = 'from_attention'
        and active_task.status in ('open', 'in_progress')
        and active_task.related_entity_type = new.related_entity_type
        and active_task.related_entity_id = new.related_entity_id
        and public.command_center_attention_family_from_key(
          active_task.organization_id,
          active_task.related_entity_type,
          active_task.related_entity_id,
          active_task.source_attention_key
        ) = public.command_center_attention_family_from_key(
          new.organization_id,
          new.related_entity_type,
          new.related_entity_id,
          new.source_attention_key
        )
    ) then
      raise exception using
        errcode = '55000', message = 'TASK_ATTENTION_ALREADY_ACTIVE';
    end if;
  elsif new.sensitivity is distinct from old.sensitivity then
    raise exception using
      errcode = '55000', message = 'TASK_SENSITIVITY_IMMUTABLE';
  end if;
  return new;
end
$$;

alter function public.enforce_task_sensitivity() owner to postgres;
revoke all on function public.enforce_task_sensitivity()
  from public, anon, authenticated, service_role;

create trigger tasks_enforce_sensitivity
before insert or update on public.tasks
for each row execute function public.enforce_task_sensitivity();

comment on column public.tasks.sensitivity is
  'Authoritative immutable presentation classification. Operational Tasks may be projected across an already-authorized domain; restricted Task details are visible only to supervisors, creators, and assignees.';

create function public.command_center_key(
  p_org_id uuid,
  p_namespace text,
  p_source text
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select 'cc1_' || pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'atlas.command-center.v1', p_org_id::text, p_namespace, p_source
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$$;

alter function public.command_center_key(uuid, text, text) owner to postgres;
revoke all on function public.command_center_key(uuid, text, text)
  from public, anon, authenticated, service_role;

create function public.command_center_navigation_key(
  p_org_id uuid,
  p_subject_type text,
  p_subject_id uuid
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select 'ccn1_' || pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(
        pg_catalog.jsonb_build_array(
          'atlas.command-center-navigation.v1', p_org_id::text,
          p_subject_type, p_subject_id::text
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$$;

alter function public.command_center_navigation_key(uuid,text,uuid)
  owner to postgres;
revoke all on function public.command_center_navigation_key(uuid,text,uuid)
  from public,anon,authenticated,service_role;

create function public.command_center_condition_family(p_condition_code text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select pg_catalog.regexp_replace(
    p_condition_code,
    '(_overdue|_due_today|_upcoming)$',
    ''
  )
$$;

alter function public.command_center_condition_family(text) owner to postgres;
revoke all on function public.command_center_condition_family(text)
  from public, anon, authenticated, service_role;

create function public.command_center_attention_family_from_key(
  p_org_id uuid,
  p_subject_type text,
  p_subject_id uuid,
  p_attention_key text
)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_condition text;
  v_candidate_key text;
begin
  foreach v_condition in array array[
    'sales_inventory_overdue', 'sales_inventory_due_today',
    'placement_confirmation_required',
    'artwork_request_overdue', 'artwork_request_due_today',
    'artwork_submission_overdue', 'artwork_submission_due_today',
    'artwork_revision_overdue', 'artwork_revision_due_today',
    'artwork_uploaded_intake_waiting', 'artwork_review_required',
    'artwork_print_release_required', 'artwork_evidence_conflict',
    'financial_requirement_missing', 'financial_receipt_clearance_required',
    'financial_receipt_allocation_required', 'financial_payment_unsatisfied',
    'financial_evidence_conflict', 'financial_resolve',
    'campaign_production_blocked', 'campaign_release_required',
    'production_package_required', 'printer_submission_required',
    'campaign_mailing_record_overdue', 'campaign_mailing_record_due_today',
    'campaign_mailing_record_upcoming'
  ] loop
    v_candidate_key := 'oa1_' || pg_catalog.encode(
      extensions.digest(
        pg_catalog.convert_to(
          pg_catalog.jsonb_build_array(
            'oa1', p_org_id::text, v_condition,
            p_subject_type, p_subject_id::text
          )::text,
          'UTF8'
        ),
        'sha256'
      ),
      'hex'
    );
    if v_candidate_key = p_attention_key then
      return public.command_center_condition_family(v_condition);
    end if;
  end loop;
  return null;
end
$$;

alter function public.command_center_attention_family_from_key(
  uuid, text, uuid, text
) owner to postgres;
revoke all on function public.command_center_attention_family_from_key(
  uuid, text, uuid, text
) from public, anon, authenticated, service_role;

create unique index tasks_one_active_attention_family_per_org_idx
  on public.tasks(
    organization_id,
    related_entity_type,
    related_entity_id,
    public.command_center_attention_family_from_key(
      organization_id,
      related_entity_type,
      related_entity_id,
      source_attention_key
    )
  )
  where origin = 'from_attention'
    and status in ('open', 'in_progress')
    and source_attention_key is not null;

comment on index public.tasks_one_active_attention_family_per_org_idx is
  'Prevents concurrent active Task handoffs for the same stable attention condition family as urgency windows change.';

create function public.command_center_safe_label(p_value text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select case
    when p_value is not null
      and p_value = pg_catalog.btrim(p_value)
      and pg_catalog.char_length(p_value) between 1 and 200
      and p_value !~ '[<>[:cntrl:]]'
      and p_value !~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
      and p_value !~* '(https?://|www\.|[^[:space:]]+@[^[:space:]]+)'
      and p_value !~* '(sqlstate|membership_id|profile_id|user_id|operation_id|attention_key|storage_object)'
      then p_value
    else null
  end
$$;

alter function public.command_center_safe_label(text) owner to postgres;
revoke all on function public.command_center_safe_label(text)
  from public, anon, authenticated, service_role;

create function public.get_command_center_operational_attention(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  attention_key text,
  correlation_key text,
  navigation_key text,
  urgency_window text,
  condition_code text,
  kind text,
  severity text,
  queue_scope text,
  subject_type text,
  subject_id uuid,
  campaign_id uuid,
  display_title text,
  display_detail text,
  context_label text,
  due_on date,
  due_at timestamptz,
  days_until_due integer,
  action_code text,
  can_act boolean,
  has_active_task_handoff boolean,
  active_task_handoff_status text,
  active_task_handoff_title text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_timezone text;
  v_timezone_valid boolean := false;
  v_today date;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'OPERATIONAL_ATTENTION_INVALID';
  end if;

  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  select organization.timezone into v_timezone
  from public.organizations as organization
  where organization.id = p_org_id;
  select exists (
    select 1 from pg_catalog.pg_timezone_names as timezone_name
    where timezone_name.name = v_timezone
  ) into v_timezone_valid;
  if v_timezone_valid then
    v_today := (pg_catalog.statement_timestamp() at time zone v_timezone)::date;
  end if;

  return query
  with base as materialized (
    select attention.*
    from public.get_operational_attention(p_org_id, p_limit) as attention
  ), configuration_blocker as (
    select
      'oa1_' || pg_catalog.encode(
        extensions.digest(
          pg_catalog.convert_to(
            pg_catalog.jsonb_build_array(
              'oa1', p_org_id::text, 'organization_timezone_invalid',
              'organization_configuration', p_org_id::text
            )::text,
            'UTF8'
          ),
          'sha256'
        ),
        'hex'
      ) as attention_key,
      'organization_timezone_invalid'::text as condition_code,
      'system'::text as kind,
      'critical'::text as severity,
      case when v_actor.actor_role = 'salesperson'
        then 'personal' else 'organization' end::text as queue_scope,
      'organization_configuration'::text as subject_type,
      p_org_id as subject_id,
      null::uuid as campaign_id,
      'Organization timezone needs review'::text as display_title,
      'Local deadline evaluation is unavailable until an administrator corrects the organization timezone.'::text
        as display_detail,
      null::date as due_on,
      null::timestamptz as due_at,
      null::integer as days_until_due,
      'system_investigate'::text as action_code,
      false as can_act
    where not v_timezone_valid
      and v_actor.actor_role not in ('owner', 'administrator')
  ), upcoming as (
    select
      'oa1_' || pg_catalog.encode(
        extensions.digest(
          pg_catalog.convert_to(
            pg_catalog.jsonb_build_array(
              'oa1', p_org_id::text, 'campaign_mailing_record_upcoming',
              'campaign', campaign.id::text
            )::text,
            'UTF8'
          ),
          'sha256'
        ),
        'hex'
      ) as attention_key,
      'campaign_mailing_record_upcoming'::text as condition_code,
      'production'::text as kind,
      'action_required'::text as severity,
      'organization'::text as queue_scope,
      'campaign'::text as subject_type,
      campaign.id as subject_id,
      campaign.id as campaign_id,
      'Campaign mailing record is upcoming'::text as display_title,
      'Prepare to record the mailing or publication lifecycle transition.'::text
        as display_detail,
      campaign.publication_date as due_on,
      null::timestamptz as due_at,
      campaign.publication_date - v_today as days_until_due,
      'campaign_record_mailing'::text as action_code,
      true as can_act
    from public.campaigns as campaign
    where v_timezone_valid
      and v_actor.actor_role in ('owner', 'administrator')
      and campaign.organization_id = p_org_id
      and campaign.status = 'sent_to_printer'
      and campaign.publication_date > v_today
      and campaign.publication_date <= v_today + 7
  ), combined as (
    select base.*, 'immediate'::text as urgency_window from base
    union all
    select configuration_blocker.*, 'immediate'::text
    from configuration_blocker
    union all
    select upcoming.*, 'upcoming'::text as urgency_window from upcoming
  )
  select
    row.attention_key,
    public.command_center_key(
      p_org_id,
      'condition',
      public.command_center_condition_family(row.condition_code)
        || ':' || row.subject_type || ':' || row.subject_id::text
    ),
    public.command_center_navigation_key(
      p_org_id, row.subject_type, row.subject_id
    ),
    row.urgency_window,
    row.condition_code,
    row.kind,
    row.severity,
    row.queue_scope,
    row.subject_type,
    row.subject_id,
    row.campaign_id,
    row.display_title,
    row.display_detail,
    public.command_center_safe_label(coalesce(advertiser.name, campaign.name)),
    row.due_on,
    row.due_at,
    row.days_until_due,
    row.action_code,
    row.can_act,
    handoff.id is not null,
    handoff.status,
    case
      when handoff.id is null then null
      when handoff.sensitivity = 'restricted'
        and v_actor.actor_role not in ('owner', 'administrator')
        and v_actor.actor_membership_id not in (
          handoff.created_by_membership_id,
          coalesce(handoff.assignee_membership_id, handoff.created_by_membership_id)
        ) then 'Restricted Task follow-up'
      else coalesce(
        public.command_center_safe_label(handoff.title),
        'Restricted Task follow-up'
      )
    end
  from combined as row
  left join public.placements as placement
    on row.subject_type = 'placement'
    and placement.organization_id = p_org_id
    and placement.id = row.subject_id
  left join public.advertisers as advertiser
    on advertiser.organization_id = placement.organization_id
    and advertiser.id = placement.advertiser_id
  left join public.campaigns as campaign
    on campaign.organization_id = p_org_id
    and campaign.id = row.campaign_id
  left join public.tasks as handoff
    on handoff.organization_id = p_org_id
    and handoff.origin = 'from_attention'
    and handoff.related_entity_type = row.subject_type
    and handoff.related_entity_id = row.subject_id
    and public.command_center_attention_family_from_key(
      p_org_id, handoff.related_entity_type, handoff.related_entity_id,
      handoff.source_attention_key
    ) = public.command_center_condition_family(row.condition_code)
    and handoff.status in ('open', 'in_progress')
  order by
    case
      when row.severity = 'critical' then 1
      when row.condition_code like '%_overdue' then 2
      when row.condition_code like '%_due_today' then 3
      when row.urgency_window = 'immediate' then 4
      else 5
    end,
    row.due_on asc nulls last,
    row.due_at asc nulls last,
    row.attention_key collate pg_catalog."C"
  limit p_limit;
end
$$;

alter function public.get_command_center_operational_attention(uuid, integer)
  owner to postgres;
revoke all on function public.get_command_center_operational_attention(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_command_center_operational_attention(uuid, integer)
  to authenticated;

create function public.get_command_center_service_attention(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  attention_key text,
  correlation_key text,
  urgency_window text,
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
  context_label text,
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
begin
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  return query
  select
    attention.attention_key,
    public.command_center_key(
      p_org_id, 'service_occurrence', attention.subject_id::text
    ),
    'immediate'::text,
    attention.condition_code,
    attention.severity,
    attention.queue_scope,
    attention.subject_type,
    attention.subject_id,
    attention.client_id,
    attention.client_service_id,
    attention.service_obligation_id,
    attention.display_title,
    attention.display_detail,
    public.command_center_safe_label(client.name),
    attention.scheduled_on,
    attention.days_relative,
    attention.has_active_task_handoff,
    attention.active_task_handoff_status,
    case when attention.has_active_task_handoff
        and v_actor.actor_role not in ('owner', 'administrator')
      then 'Restricted Task follow-up'
      else coalesce(
        public.command_center_safe_label(attention.active_task_handoff_title),
        'Restricted Task follow-up'
      ) end,
    case when attention.has_active_task_handoff
        and v_actor.actor_role not in ('owner', 'administrator')
      then null
      else attention.active_task_handoff_assignee_display_name end,
    attention.action_code,
    attention.can_act
  from public.get_service_operational_attention_unclassified_internal(
    p_org_id, p_limit
  ) as attention
  left join public.clients as client
    on client.organization_id = p_org_id
    and client.id = attention.client_id
  where attention.condition_code <> 'service_operational_timezone_invalid'
  order by
    attention.days_relative asc nulls last,
    attention.attention_key collate pg_catalog."C"
  limit p_limit;
end
$$;

alter function public.get_command_center_service_attention(uuid, integer)
  owner to postgres;
revoke all on function public.get_command_center_service_attention(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_command_center_service_attention(uuid, integer)
  to authenticated;

create function public.get_command_center_task_follow_up(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  task_id uuid,
  correlation_key text,
  urgency_window text,
  title text,
  title_redacted boolean,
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
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  return query
  select
    follow_up.task_id,
    case
      when task.origin = 'from_attention' then public.command_center_key(
        p_org_id,
        'condition',
        coalesce(
          public.command_center_attention_family_from_key(
            p_org_id, task.related_entity_type, task.related_entity_id,
            task.source_attention_key
          ) || ':' || task.related_entity_type || ':' || task.related_entity_id::text,
          'task:' || task.id::text
        )
      )
      when task.origin = 'service_occurrence' then public.command_center_key(
        p_org_id, 'service_occurrence', task.related_entity_id::text
      )
      else public.command_center_key(p_org_id, 'task', task.id::text)
    end,
    'immediate'::text,
    case
      when task.sensitivity = 'restricted'
        and v_actor.actor_role not in ('owner', 'administrator')
        and v_actor.actor_membership_id not in (
          task.created_by_membership_id,
          coalesce(task.assignee_membership_id, task.created_by_membership_id)
        ) then 'Restricted Task follow-up'
      else coalesce(
        public.command_center_safe_label(follow_up.title),
        'Restricted Task follow-up'
      )
    end,
    task.sensitivity = 'restricted'
      and v_actor.actor_role not in ('owner', 'administrator')
      and v_actor.actor_membership_id not in (
        task.created_by_membership_id,
        coalesce(task.assignee_membership_id, task.created_by_membership_id)
      ) or public.command_center_safe_label(follow_up.title) is null,
    follow_up.status,
    follow_up.priority,
    follow_up.due_at,
    follow_up.is_overdue,
    follow_up.assignee_inactive,
    follow_up.assignee_display_name,
    follow_up.related_entity_type,
    follow_up.related_display_label,
    follow_up.origin,
    follow_up.created_at,
    follow_up.can_reassign,
    follow_up.can_complete
  from public.get_task_operational_follow_up_unclassified_internal(
    p_org_id, p_limit
  ) as follow_up
  join public.tasks as task
    on task.organization_id = p_org_id and task.id = follow_up.task_id
  order by
    case when follow_up.is_overdue then 0
      when follow_up.assignee_inactive then 1 else 2 end,
    follow_up.due_at asc nulls last,
    follow_up.created_at asc,
    follow_up.task_id
  limit p_limit;
end
$$;

alter function public.get_command_center_task_follow_up(uuid, integer)
  owner to postgres;
revoke all on function public.get_command_center_task_follow_up(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_command_center_task_follow_up(uuid, integer)
  to authenticated;

create function public.get_secure_tasks(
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
begin
  if p_scope is null
    or p_scope not in ('active', 'completed', 'canceled', 'all')
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  return query
  select
    visible.task_id,
    case when restricted.redacted
        or public.command_center_safe_label(visible.title) is null
      then 'Restricted Task' else visible.title end,
    case when restricted.redacted then null else visible.description end,
    visible.status, visible.priority, visible.due_at, visible.is_overdue,
    visible.assignee_display_name, visible.has_assignee,
    visible.related_entity_type, visible.related_display_label, visible.origin,
    visible.created_at, visible.updated_at, visible.completed_at,
    visible.canceled_at, visible.can_start, visible.can_return_to_open,
    visible.can_complete, visible.can_cancel, visible.can_reassign,
    visible.can_edit_details, visible.can_change_due_at,
    visible.can_change_priority, visible.can_change_relation
  from (
    select source.*, pg_catalog.row_number() over () as ordinal
    from public.get_tasks_unclassified_internal(
      p_org_id, p_scope, p_limit
    ) as source
  ) as visible
  join public.tasks as task
    on task.organization_id = p_org_id and task.id = visible.task_id
  cross join lateral (
    select task.sensitivity = 'restricted'
      and v_actor.actor_role not in ('owner', 'administrator')
      and v_actor.actor_membership_id not in (
        task.created_by_membership_id,
        coalesce(task.assignee_membership_id, task.created_by_membership_id)
      ) as redacted
  ) as restricted
  order by visible.ordinal
  limit p_limit;
end
$$;

alter function public.get_secure_tasks(uuid, text, integer) owner to postgres;
revoke all on function public.get_secure_tasks(uuid, text, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_secure_tasks(uuid, text, integer)
  to authenticated;

create function public.get_tasks(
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
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
begin
  if p_scope is null
    or p_scope not in ('active', 'completed', 'canceled', 'all')
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  return query select *
  from public.get_secure_tasks(p_org_id, p_scope, p_limit);
end
$$;

create function public.get_task_operational_follow_up(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  task_id uuid,title text,status text,priority text,due_at timestamptz,
  is_overdue boolean,assignee_inactive boolean,assignee_display_name text,
  related_entity_type text,related_display_label text,origin text,
  created_at timestamptz,can_reassign boolean,can_complete boolean
)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_statement_at timestamptz := pg_catalog.statement_timestamp();
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;
  return query select follow_up.task_id,follow_up.title,follow_up.status,
    follow_up.priority,follow_up.due_at,follow_up.is_overdue,
    follow_up.assignee_inactive,follow_up.assignee_display_name,
    follow_up.related_entity_type,follow_up.related_display_label,
    follow_up.origin,follow_up.created_at,follow_up.can_reassign,
    follow_up.can_complete
  from public.get_command_center_task_follow_up(p_org_id, p_limit) as follow_up;
end
$$;

create function public.get_service_operational_attention(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  attention_key text,condition_code text,severity text,queue_scope text,
  subject_type text,subject_id uuid,client_id uuid,client_service_id uuid,
  service_obligation_id uuid,display_title text,display_detail text,
  scheduled_on date,days_relative integer,has_active_task_handoff boolean,
  active_task_handoff_status text,active_task_handoff_title text,
  active_task_handoff_assignee_display_name text,action_code text,can_act boolean
)
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);
  return query
  select attention.attention_key,attention.condition_code,attention.severity,
    attention.queue_scope,attention.subject_type,attention.subject_id,
    attention.client_id,attention.client_service_id,
    attention.service_obligation_id,attention.display_title,
    attention.display_detail,attention.scheduled_on,attention.days_relative,
    attention.has_active_task_handoff,attention.active_task_handoff_status,
    case when not attention.has_active_task_handoff then null
      when v_actor.actor_role not in ('owner','administrator')
      then 'Restricted Task follow-up'
      else coalesce(
        public.command_center_safe_label(attention.active_task_handoff_title),
        'Restricted Task follow-up'
      ) end,
    case when attention.has_active_task_handoff
        and v_actor.actor_role not in ('owner','administrator')
      then null else attention.active_task_handoff_assignee_display_name end,
    attention.action_code,attention.can_act
  from public.get_service_operational_attention_unclassified_internal(
    p_org_id,p_limit
  ) as attention;
end
$$;

alter function public.get_tasks(uuid,text,integer) owner to postgres;
alter function public.get_task_operational_follow_up(uuid,integer)
  owner to postgres;
alter function public.get_service_operational_attention(uuid,integer)
  owner to postgres;
revoke all on function public.get_tasks(uuid,text,integer),
  public.get_task_operational_follow_up(uuid,integer),
  public.get_service_operational_attention(uuid,integer)
from public,anon,authenticated,service_role;
grant execute on function public.get_tasks(uuid,text,integer),
  public.get_task_operational_follow_up(uuid,integer),
  public.get_service_operational_attention(uuid,integer)
to authenticated;

create function public.get_service_obligation_occurrences(
  p_org_id uuid,
  p_service_obligation_id uuid,
  p_scope text default 'open',
  p_limit integer default 100
)
returns table(
  service_obligation_occurrence_id uuid,obligation_code text,
  obligation_title text,scheduled_on date,status text,is_overdue boolean,
  satisfied_at timestamptz,waived_at timestamptz,resolution_summary text,
  created_at timestamptz,can_satisfy boolean,can_waive boolean,
  has_active_task_handoff boolean,active_handoff_task_id uuid,
  active_handoff_task_status text,active_handoff_task_title text,
  active_handoff_assignee_display_name text
)
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);
  return query
  select occurrence.service_obligation_occurrence_id,
    occurrence.obligation_code,occurrence.obligation_title,
    occurrence.scheduled_on,occurrence.status,occurrence.is_overdue,
    occurrence.satisfied_at,occurrence.waived_at,
    occurrence.resolution_summary,occurrence.created_at,
    occurrence.can_satisfy,occurrence.can_waive,
    occurrence.has_active_task_handoff,occurrence.active_handoff_task_id,
    occurrence.active_handoff_task_status,
    case when not occurrence.has_active_task_handoff then null
      when v_actor.actor_role not in ('owner','administrator')
      then 'Restricted Task follow-up'
      else coalesce(
        public.command_center_safe_label(occurrence.active_handoff_task_title),
        'Restricted Task follow-up'
      ) end,
    case when occurrence.has_active_task_handoff
        and v_actor.actor_role not in ('owner','administrator')
      then null else occurrence.active_handoff_assignee_display_name end
  from public.get_service_obligation_occurrences_unclassified_internal(
    p_org_id,p_service_obligation_id,p_scope,p_limit
  ) as occurrence;
end
$$;

alter function public.get_service_obligation_occurrences(
  uuid,uuid,text,integer
) owner to postgres;
revoke all on function public.get_service_obligation_occurrences(
  uuid,uuid,text,integer
) from public,anon,authenticated,service_role;
grant execute on function public.get_service_obligation_occurrences(
  uuid,uuid,text,integer
) to authenticated;

create function public.resolve_command_center_artwork_navigation(
  p_org_id uuid,
  p_navigation_key text
)
returns table(placement_id uuid)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if p_navigation_key is null
    or p_navigation_key !~ '^ccn1_[0-9a-f]{64}$'
  then
    raise exception using
      errcode='22023', message='COMMAND_CENTER_NAVIGATION_INVALID';
  end if;
  perform public.resolve_task_reader_context(p_org_id);
  return query
  select attention.subject_id
  from public.get_command_center_operational_attention(p_org_id,200) as attention
  where attention.subject_type='placement'
    and attention.kind='artwork'
    and attention.navigation_key=p_navigation_key
  limit 1;
end
$$;

alter function public.resolve_command_center_artwork_navigation(uuid,text)
  owner to postgres;
revoke all on function public.resolve_command_center_artwork_navigation(uuid,text)
  from public,anon,authenticated,service_role;
grant execute on function public.resolve_command_center_artwork_navigation(uuid,text)
  to authenticated;

create function public.get_command_center_evaluation(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  evaluated_at timestamptz,workflow_count integer,service_count integer,
  task_count integer,evaluation_complete boolean,no_visible_attention boolean
)
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_evaluated_at timestamptz := pg_catalog.statement_timestamp();
  v_workflow_count integer;
  v_service_count integer;
  v_task_count integer;
begin
  if p_limit is null or p_limit not between 1 and 199 then
    raise exception using
      errcode='22023', message='COMMAND_CENTER_EVALUATION_INVALID';
  end if;
  select count(*) into v_workflow_count
  from public.get_command_center_operational_attention(p_org_id,p_limit+1);
  select count(*) into v_service_count
  from public.get_command_center_service_attention(p_org_id,p_limit+1);
  select count(*) into v_task_count
  from public.get_command_center_task_follow_up(p_org_id,p_limit+1);
  return query select v_evaluated_at,v_workflow_count,v_service_count,v_task_count,
    v_workflow_count<=p_limit and v_service_count<=p_limit
      and v_task_count<=p_limit,
    v_workflow_count=0 and v_service_count=0 and v_task_count=0;
end
$$;

alter function public.get_command_center_evaluation(uuid,integer)
  owner to postgres;
revoke all on function public.get_command_center_evaluation(uuid,integer)
  from public,anon,authenticated,service_role;
grant execute on function public.get_command_center_evaluation(uuid,integer)
  to authenticated;

comment on function public.get_command_center_operational_attention(uuid, integer) is
  'Authoritative workflow attention plus a seven-organization-local-day production lookahead, shared condition-family correlation, safe context, and active Task handoff projection.';
comment on function public.get_command_center_service_attention(uuid, integer) is
  'Authoritative Service attention with shared occurrence correlation; organization timezone blindness is emitted only by the workflow Command Center contract.';
comment on function public.get_command_center_task_follow_up(uuid, integer) is
  'Sensitivity-aware Task follow-up with shared workflow/Service correlation and no raw lineage identifiers.';
comment on function public.get_secure_tasks(uuid, text, integer) is
  'Task read model with authoritative restricted-detail projection for non-supervisory readers outside creator/assignee lineage.';

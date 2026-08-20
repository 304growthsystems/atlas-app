-- Preserve the exact nullable handoff tuple for Service attention rows that do
-- not have an active Task. Redaction remains fail-closed for active handoffs.

create or replace function public.get_command_center_service_attention(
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
    case
      when not attention.has_active_task_handoff then null
      when v_actor.actor_role not in ('owner', 'administrator')
        then 'Restricted Task follow-up'
      else coalesce(
        public.command_center_safe_label(
          attention.active_task_handoff_title
        ),
        'Restricted Task follow-up'
      )
    end,
    case
      when not attention.has_active_task_handoff
        or v_actor.actor_role not in ('owner', 'administrator') then null
      else attention.active_task_handoff_assignee_display_name
    end,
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

comment on function public.get_command_center_service_attention(uuid, integer) is
  'Authoritative Service attention with shared occurrence correlation, an exact nullable active-handoff tuple, and no duplicate timezone blocker.';

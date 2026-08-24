-- Managed Lead Detail and Attempt Timeline V1. Detail reads reuse the accepted
-- lead aggregate and immutable attempt evidence without creating parallel state.

create function public.resolve_managed_lead_detail_actor(p_org_id uuid)
returns table(
  actor_user_id uuid,
  actor_membership_id uuid,
  actor_role public.organization_role,
  is_provider boolean,
  provider_organization_id uuid,
  managed_relationship_id uuid,
  managed_assignment_id uuid
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_managed record;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if p_org_id is null then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
  end if;

  return query
  select profile.id, membership.id, membership.role, false,
    null::uuid, null::uuid, null::uuid
  from public.profiles as profile
  join public.organization_memberships as membership
    on membership.user_id = profile.id
    and membership.organization_id = profile.active_organization_id
    and membership.status = 'active'
    and membership.role in ('owner', 'administrator')
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  where profile.id = v_user_id
    and profile.status = 'active'
    and profile.active_organization_id = p_org_id
    and profile.active_managed_service_assignment_id is null
  for share of profile, membership, organization;
  if found then
    return;
  end if;

  select * into v_managed
  from public.resolve_managed_lead_actor_context(p_org_id);
  return query select v_managed.actor_user_id,
    v_managed.actor_membership_id, v_managed.actor_role, true,
    v_managed.provider_organization_id,
    v_managed.managed_relationship_id,
    v_managed.managed_assignment_id;
end
$$;

create function public.managed_lead_attempt_key(
  p_actor_user_id uuid,
  p_attempt_id uuid,
  p_lead_id uuid
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select public.managed_service_opaque_key(
    'managed-lead-attempt', p_actor_user_id, p_attempt_id, p_lead_id
  )
$$;

create function public.get_managed_lead_detail(
  p_org_id uuid,
  p_lead_key text,
  p_attempt_limit integer default 50
)
returns table(
  lead_key text,
  viewer_kind text,
  business_name text,
  contact_name text,
  contact_email text,
  contact_phone text,
  source_label text,
  context_note text,
  lead_stage public.managed_lead_stage,
  assigned_operator_name text,
  next_follow_up_on date,
  created_at timestamptz,
  updated_at timestamptz,
  organization_timezone text,
  attempt_key text,
  attempt_channel public.managed_lead_contact_channel,
  attempt_outcome public.managed_lead_contact_outcome,
  attempt_summary text,
  resulting_stage public.managed_lead_stage,
  attempt_next_follow_up_on date,
  attempted_at timestamptz,
  recorded_by_name text,
  evaluated_attempt_count integer,
  is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_lead public.managed_leads;
  v_assigned_operator_name text;
  v_timezone text;
  v_attempt_count integer;
begin
  if p_lead_key is null
    or p_lead_key !~ '^msp1_[0-9a-f]{64}$'
    or p_attempt_limit is null
    or p_attempt_limit not between 1 and 100
  then
    raise exception using errcode = '22023', message = 'MANAGED_LEAD_INVALID_INPUT';
  end if;

  select * into v_actor
  from public.resolve_managed_lead_detail_actor(p_org_id);

  select lead.* into v_lead
  from public.managed_leads as lead
  where lead.organization_id = p_org_id
    and public.managed_lead_key(
      v_actor.actor_user_id, lead.id, lead.organization_id
    ) = p_lead_key
    and (
      not v_actor.is_provider
      or (
        lead.provider_organization_id = v_actor.provider_organization_id
        and lead.managed_relationship_id = v_actor.managed_relationship_id
        and (
          v_actor.actor_role in ('administrator', 'sales_manager')
          or lead.assigned_assignment_id = v_actor.managed_assignment_id
        )
      )
    );
  if not found then
    return;
  end if;

  if v_actor.is_provider then
    select coalesce(
      public.command_center_safe_label(profile.display_name),
      'Assigned operator'
    ) into v_assigned_operator_name
    from public.managed_service_operator_assignments as assignment
    join public.profiles as profile on profile.id = assignment.operator_user_id
    where assignment.id = v_lead.assigned_assignment_id
      and assignment.relationship_id = v_lead.managed_relationship_id
      and assignment.client_organization_id = v_lead.organization_id;
    v_assigned_operator_name := coalesce(
      v_assigned_operator_name, 'Assigned operator'
    );
  else
    v_assigned_operator_name := '304 team';
  end if;

  select case when organization.timezone_confirmed and exists (
      select 1 from pg_catalog.pg_timezone_names
      where name = organization.timezone
    ) then organization.timezone end
  into v_timezone
  from public.organizations as organization
  where organization.id = p_org_id;

  select pg_catalog.count(*)::integer into v_attempt_count
  from public.managed_lead_contact_attempts as attempt
  where attempt.organization_id = v_lead.organization_id
    and attempt.managed_lead_id = v_lead.id;

  return query
  select p_lead_key,
    case when v_actor.is_provider then 'provider' else 'client' end,
    v_lead.business_name, v_lead.contact_name,
    v_lead.contact_email, v_lead.contact_phone, v_lead.source_label,
    case when v_actor.is_provider then v_lead.context_note else null end,
    v_lead.stage, v_assigned_operator_name, v_lead.next_follow_up_on,
    v_lead.created_at, v_lead.updated_at, v_timezone,
    public.managed_lead_attempt_key(
      v_actor.actor_user_id, attempt.id, v_lead.id
    ),
    attempt.channel, attempt.outcome,
    case when v_actor.is_provider then attempt.summary else null end,
    attempt.resulting_stage, attempt.next_follow_up_on,
    attempt.attempted_at,
    case when v_actor.is_provider then coalesce(
      public.command_center_safe_label(actor_profile.display_name),
      '304 operator'
    ) else '304 team' end,
    v_attempt_count, v_attempt_count > p_attempt_limit,
    v_timezone is not null and v_attempt_count <= p_attempt_limit
  from public.managed_lead_contact_attempts as attempt
  left join public.organization_memberships as actor_membership
    on actor_membership.organization_id = attempt.organization_id
    and actor_membership.id = attempt.actor_membership_id
  left join public.profiles as actor_profile
    on actor_profile.id = actor_membership.user_id
  where attempt.organization_id = v_lead.organization_id
    and attempt.managed_lead_id = v_lead.id
  order by attempt.attempted_at desc, attempt.id desc
  limit p_attempt_limit;

  if v_attempt_count = 0 then
    return query select p_lead_key,
      case when v_actor.is_provider then 'provider' else 'client' end,
      v_lead.business_name, v_lead.contact_name,
      v_lead.contact_email, v_lead.contact_phone, v_lead.source_label,
      case when v_actor.is_provider then v_lead.context_note else null end,
      v_lead.stage, v_assigned_operator_name, v_lead.next_follow_up_on,
      v_lead.created_at, v_lead.updated_at, v_timezone,
      null::text, null::public.managed_lead_contact_channel,
      null::public.managed_lead_contact_outcome, null::text,
      null::public.managed_lead_stage, null::date, null::timestamptz,
      null::text, 0, false, v_timezone is not null;
  end if;
end
$$;

alter function public.resolve_managed_lead_detail_actor(uuid) owner to postgres;
alter function public.managed_lead_attempt_key(uuid, uuid, uuid) owner to postgres;
alter function public.get_managed_lead_detail(uuid, text, integer) owner to postgres;

revoke all on function public.resolve_managed_lead_detail_actor(uuid),
  public.managed_lead_attempt_key(uuid, uuid, uuid)
from public, anon, authenticated, service_role;
revoke all on function public.get_managed_lead_detail(uuid, text, integer)
from public, anon, service_role;
grant execute on function public.get_managed_lead_detail(uuid, text, integer)
to authenticated;

comment on function public.get_managed_lead_detail(uuid, text, integer) is
  'Exact actor-bound managed lead detail with role-projected immutable attempt history and explicit Client-local completeness.';

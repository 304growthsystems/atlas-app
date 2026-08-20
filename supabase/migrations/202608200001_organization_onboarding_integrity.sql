-- Explicit Organization timezone confirmation without rewriting legacy values.

alter table public.organizations
  add column timezone_confirmed boolean not null default false;

comment on column public.organizations.timezone_confirmed is
  'Whether the current IANA timezone has explicit operator confirmation backed by audit evidence.';

update public.organizations as organization
set timezone_confirmed = true
from (
  select distinct on (audit.organization_id)
    audit.organization_id,
    audit.created_at as confirmed_at,
    audit.details->>'timezone' as timezone
  from public.audit_events as audit
  where audit.event_type = 'organization.timezone_updated'
  order by audit.organization_id, audit.created_at desc, audit.id desc
) as evidence
where evidence.organization_id = organization.id
  and evidence.timezone = organization.timezone;

create function public.clear_stale_organization_timezone_confirmation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.timezone is distinct from old.timezone
  then
    new.timezone_confirmed := false;
  end if;
  return new;
end
$$;

alter function public.clear_stale_organization_timezone_confirmation()
  owner to postgres;
revoke all on function public.clear_stale_organization_timezone_confirmation()
  from public, anon, authenticated, service_role;

create trigger clear_stale_organization_timezone_confirmation
before update of timezone on public.organizations
for each row execute function public.clear_stale_organization_timezone_confirmation();

create function public.create_organization_with_owner_and_timezone(
  org_name text,
  org_timezone text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  oid uuid;
  clean_name text := pg_catalog.btrim(org_name);
  clean_timezone text := pg_catalog.btrim(org_timezone);
begin
  if uid is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  perform 1 from auth.users where id = uid for update;
  if not found then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  if exists (
    select 1
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
    where membership.user_id = uid
      and membership.status = 'active'
      and organization.status = 'active'
  ) then
    raise exception using
      errcode = '42501', message = 'ONBOARDING_ALREADY_COMPLETE';
  end if;

  if clean_name is null
    or pg_catalog.char_length(clean_name) not between 1 and 160
    or clean_timezone is null
    or clean_timezone <> org_timezone
    or pg_catalog.char_length(clean_timezone) not between 1 and 100
    or not exists (
      select 1
      from pg_catalog.pg_timezone_names as accepted
      where accepted.name = clean_timezone
    )
  then
    raise exception using
      errcode = '22023', message = 'INVALID_ORGANIZATION';
  end if;

  insert into public.organizations(
    name, timezone, timezone_confirmed
  ) values (
    clean_name, clean_timezone, true
  ) returning id into oid;

  insert into public.organization_memberships(
    organization_id, user_id, role
  ) values (
    oid, uid, 'owner'
  );

  insert into public.profiles(
    id, display_name, normalized_email, active_organization_id
  )
  select
    uid,
    coalesce(
      nullif(pg_catalog.btrim(raw_user_meta_data->>'display_name'), ''),
      pg_catalog.split_part(email, '@', 1)
    ),
    pg_catalog.lower(email),
    oid
  from auth.users
  where id = uid
  on conflict(id) do update set
    active_organization_id = excluded.active_organization_id,
    updated_at = pg_catalog.now();

  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (
    oid, uid, 'organization.created', 'organization', oid,
    pg_catalog.jsonb_build_object('timezone_confirmed', true)
  );

  return oid;
end
$$;

alter function public.create_organization_with_owner_and_timezone(text, text)
  owner to postgres;
revoke all on function public.create_organization_with_owner_and_timezone(text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.create_organization_with_owner_and_timezone(text, text)
  to authenticated;

create function public.get_selected_organization_configuration_status(
  p_org_id uuid
)
returns table(timezone_confirmed boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.resolve_task_reader_context(p_org_id);

  return query
  select organization.timezone_confirmed
  from public.organizations as organization
  where organization.id = p_org_id
    and organization.status = 'active';
end
$$;

alter function public.get_selected_organization_configuration_status(uuid)
  owner to postgres;
revoke all on function public.get_selected_organization_configuration_status(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.get_selected_organization_configuration_status(uuid)
  to authenticated;

create function public.get_selected_organization_timezone_configuration(
  p_org_id uuid
)
returns table(
  timezone text,
  timezone_confirmed boolean,
  context_key text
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

  if v_actor.actor_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    organization.timezone,
    organization.timezone_confirmed,
    public.command_center_navigation_key(
      p_org_id, 'organization_configuration', p_org_id
    )
  from public.organizations as organization
  where organization.id = p_org_id
    and organization.status = 'active';
end
$$;

alter function public.get_selected_organization_timezone_configuration(uuid)
  owner to postgres;
revoke all on function public.get_selected_organization_timezone_configuration(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.get_selected_organization_timezone_configuration(uuid)
  to authenticated;

create function public.update_selected_organization_timezone(
  p_org_id uuid,
  p_context_key text,
  p_expected_timezone text,
  p_expected_confirmed boolean,
  p_timezone text
)
returns table(
  timezone text,
  changed boolean,
  replayed boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_current_timezone text;
  v_current_confirmed boolean;
  v_current_role public.organization_role;
  v_event_type text;
begin
  if p_context_key is null
    or p_context_key !~ '^ccn1_[0-9a-f]{64}$'
    or p_expected_timezone is null
    or pg_catalog.char_length(p_expected_timezone) not between 1 and 100
    or p_expected_confirmed is null
    or p_timezone is null
    or p_timezone <> pg_catalog.btrim(p_timezone)
    or pg_catalog.char_length(p_timezone) not between 1 and 100
    or not exists (
      select 1
      from pg_catalog.pg_timezone_names as accepted
      where accepted.name = p_timezone
    )
  then
    raise exception using
      errcode = '22023', message = 'ORGANIZATION_TIMEZONE_INVALID';
  end if;

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  perform 1
  from public.profiles as profile
  where profile.id = auth.uid()
    and profile.status = 'active'
    and profile.active_organization_id = p_org_id
  for update;

  if not found then
    raise exception using
      errcode = '40001', message = 'ORGANIZATION_CONTEXT_STALE';
  end if;

  select membership.role
  into v_current_role
  from public.organization_memberships as membership
  where membership.id = v_actor.actor_membership_id
    and membership.organization_id = p_org_id
    and membership.user_id = auth.uid()
    and membership.status = 'active'
  for update;

  if not found or v_current_role not in ('owner', 'administrator') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if p_context_key <> public.command_center_navigation_key(
    p_org_id, 'organization_configuration', p_org_id
  ) then
    raise exception using
      errcode = '40001', message = 'ORGANIZATION_CONTEXT_STALE';
  end if;

  select
    organization.timezone,
    organization.timezone_confirmed
  into v_current_timezone, v_current_confirmed
  from public.organizations as organization
  where organization.id = p_org_id
    and organization.status = 'active'
  for update;

  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if v_current_timezone = p_timezone and v_current_confirmed then
    return query select v_current_timezone, false, true;
    return;
  end if;

  if v_current_timezone is distinct from p_expected_timezone
    or v_current_confirmed is distinct from p_expected_confirmed
  then
    raise exception using
      errcode = '40001', message = 'ORGANIZATION_TIMEZONE_STALE';
  end if;

  v_event_type := case
    when v_current_timezone = p_timezone
      then 'organization.timezone_confirmed'
    else 'organization.timezone_updated'
  end;

  update public.organizations as organization
  set timezone = p_timezone
  where organization.id = p_org_id;

  update public.organizations as organization
  set timezone_confirmed = true
  where organization.id = p_org_id;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  ) values (
    p_org_id,
    auth.uid(),
    v_event_type,
    'organization',
    p_org_id,
    pg_catalog.jsonb_build_object(
      'previous_timezone', v_current_timezone,
      'timezone', p_timezone,
      'timezone_confirmed', true
    )
  );

  return query select p_timezone, true, false;
end
$$;

alter function public.update_selected_organization_timezone(
  uuid, text, text, boolean, text
) owner to postgres;
revoke all on function public.update_selected_organization_timezone(
  uuid, text, text, boolean, text
) from public, anon, authenticated, service_role;
grant execute on function public.update_selected_organization_timezone(
  uuid, text, text, boolean, text
) to authenticated;

create or replace function public.update_selected_organization_timezone(
  p_org_id uuid,
  p_context_key text,
  p_expected_timezone text,
  p_timezone text
)
returns table(
  timezone text,
  changed boolean,
  replayed boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_expected_confirmed boolean;
begin
  select coalesce((
    select organization.timezone_confirmed
    from public.organizations as organization
    where organization.id = p_org_id
  ), false) into v_expected_confirmed;

  return query
  select result.timezone, result.changed, result.replayed
  from public.update_selected_organization_timezone(
    p_org_id,
    p_context_key,
    p_expected_timezone,
    v_expected_confirmed,
    p_timezone
  ) as result;
end
$$;

alter function public.update_selected_organization_timezone(uuid, text, text, text)
  owner to postgres;
revoke all on function public.update_selected_organization_timezone(uuid, text, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.update_selected_organization_timezone(uuid, text, text, text)
  to authenticated;

create or replace function public.command_center_condition_family(
  p_condition_code text
)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select case
    when p_condition_code in (
      'organization_timezone_invalid',
      'organization_timezone_unconfirmed'
    ) then 'organization_timezone_configuration'
    else pg_catalog.regexp_replace(
      p_condition_code,
      '(_overdue|_due_today|_upcoming)$',
      ''
    )
  end
$$;

alter function public.command_center_condition_family(text) owner to postgres;
revoke all on function public.command_center_condition_family(text)
  from public, anon, authenticated, service_role;

alter function public.get_command_center_operational_attention(uuid, integer)
  rename to get_command_center_attention_pre_onboarding;
revoke all on function public.get_command_center_attention_pre_onboarding(uuid, integer)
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
  v_timezone_confirmed boolean;
  v_timezone_valid boolean;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'OPERATIONAL_ATTENTION_INVALID';
  end if;

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  select
    organization.timezone,
    organization.timezone_confirmed
  into v_timezone, v_timezone_confirmed
  from public.organizations as organization
  where organization.id = p_org_id
    and organization.status = 'active';

  select exists (
    select 1
    from pg_catalog.pg_timezone_names as accepted
    where accepted.name = v_timezone
  ) into v_timezone_valid;

  return query
  with base as materialized (
    select attention.*
    from public.get_command_center_attention_pre_onboarding(
      p_org_id, p_limit
    ) as attention
    where v_timezone_confirmed
      or (
        attention.due_on is null
        and attention.due_at is null
        and attention.days_until_due is null
      )
  ), configuration_blocker as (
    select
      'oa1_' || pg_catalog.encode(
        extensions.digest(
          pg_catalog.convert_to(
            pg_catalog.jsonb_build_array(
              'oa1', p_org_id::text, 'organization_timezone_unconfirmed',
              'organization_configuration', p_org_id::text
            )::text,
            'UTF8'
          ),
          'sha256'
        ),
        'hex'
      ) as attention_key,
      public.command_center_key(
        p_org_id,
        'condition',
        'organization_timezone_configuration:organization_configuration:'
          || p_org_id::text
      ) as correlation_key,
      public.command_center_navigation_key(
        p_org_id, 'organization_configuration', p_org_id
      ) as navigation_key,
      'immediate'::text as urgency_window,
      'organization_timezone_unconfirmed'::text as condition_code,
      'system'::text as kind,
      'critical'::text as severity,
      case when v_actor.actor_role = 'salesperson'
        then 'personal' else 'organization' end::text as queue_scope,
      'organization_configuration'::text as subject_type,
      p_org_id as subject_id,
      null::uuid as campaign_id,
      case when v_actor.actor_role in ('owner', 'administrator')
        then 'Organization timezone confirmation required'
        else 'Organization setup requires administrator attention'
      end::text as display_title,
      case when v_actor.actor_role in ('owner', 'administrator')
        then 'Confirm the Organization timezone before relying on local calendar urgency.'
        else 'An administrator must confirm Organization setup before Atlas can report a healthy workspace.'
      end::text as display_detail,
      null::text as context_label,
      null::date as due_on,
      null::timestamptz as due_at,
      null::integer as days_until_due,
      'system_investigate'::text as action_code,
      (v_actor.actor_role in ('owner', 'administrator')) as can_act,
      false as has_active_task_handoff,
      null::text as active_task_handoff_status,
      null::text as active_task_handoff_title
    where v_timezone_valid and not v_timezone_confirmed
  ), combined as (
    select * from base
    union all
    select * from configuration_blocker
  )
  select combined.*
  from combined
  order by
    case
      when combined.condition_code = 'organization_timezone_unconfirmed' then 0
      when combined.severity = 'critical' then 1
      when combined.condition_code like '%_overdue' then 2
      when combined.condition_code like '%_due_today' then 3
      when combined.urgency_window = 'immediate' then 4
      else 5
    end,
    combined.due_on asc nulls last,
    combined.due_at asc nulls last,
    combined.attention_key collate pg_catalog."C"
  limit p_limit;
end
$$;

alter function public.get_command_center_operational_attention(uuid, integer)
  owner to postgres;
revoke all on function public.get_command_center_operational_attention(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_command_center_operational_attention(uuid, integer)
  to authenticated;

alter function public.get_command_center_service_attention(uuid, integer)
  rename to get_command_center_service_attention_pre_onboarding;
revoke all on function public.get_command_center_service_attention_pre_onboarding(uuid, integer)
  from public, anon, authenticated, service_role;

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
  v_timezone_confirmed boolean;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'SERVICE_ATTENTION_INVALID';
  end if;

  perform public.resolve_task_reader_context(p_org_id);

  select organization.timezone_confirmed
  into v_timezone_confirmed
  from public.organizations as organization
  where organization.id = p_org_id
    and organization.status = 'active';

  if not v_timezone_confirmed then
    return;
  end if;

  return query
  select attention.*
  from public.get_command_center_service_attention_pre_onboarding(
    p_org_id, p_limit
  ) as attention;
end
$$;

alter function public.get_command_center_service_attention(uuid, integer)
  owner to postgres;
revoke all on function public.get_command_center_service_attention(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_command_center_service_attention(uuid, integer)
  to authenticated;

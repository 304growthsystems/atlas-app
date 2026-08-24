-- General Sales Opportunities V1 is a tenant-owned Sales aggregate. It is
-- intentionally separate from the legacy Direct Mail public.opportunities table.

create type public.general_sales_opportunity_stage as enum (
  'new', 'qualified', 'proposal', 'decision', 'won', 'lost'
);
create type public.general_sales_opportunity_source_type as enum (
  'manual', 'referral', 'inbound', 'outbound', 'managed_lead', 'website'
);

create table public.general_sales_opportunities (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  title text not null,
  source_type public.general_sales_opportunity_source_type not null,
  client_id uuid,
  prospect_name text,
  owner_membership_id uuid,
  owner_assignment_id uuid,
  owner_relationship_id uuid,
  owner_provider_organization_id uuid,
  created_by_membership_id uuid not null,
  created_by_assignment_id uuid,
  created_by_relationship_id uuid,
  created_by_provider_organization_id uuid,
  stage public.general_sales_opportunity_stage not null default 'new',
  next_action text,
  next_action_due_at timestamptz,
  estimated_value_cents bigint,
  currency text,
  version bigint not null default 1 check (version > 0),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint general_sales_opportunities_org_id_key unique (organization_id, id),
  constraint general_sales_opportunities_client_fk foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint general_sales_opportunities_owner_membership_fk
    foreign key (organization_id, owner_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint general_sales_opportunities_created_membership_fk
    foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint general_sales_opportunities_owner_assignment_fk foreign key (
    owner_assignment_id, owner_relationship_id,
    owner_provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments (
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint general_sales_opportunities_created_assignment_fk foreign key (
    created_by_assignment_id, created_by_relationship_id,
    created_by_provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments (
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint general_sales_opportunities_party_check check (
    (client_id is not null and prospect_name is null)
    or (client_id is null and prospect_name is not null)
  ),
  constraint general_sales_opportunities_owner_check check (
    (owner_membership_id is not null and owner_assignment_id is null
      and owner_relationship_id is null and owner_provider_organization_id is null)
    or (owner_membership_id is null and owner_assignment_id is not null
      and owner_relationship_id is not null and owner_provider_organization_id is not null)
  ),
  constraint general_sales_opportunities_creator_check check (
    (created_by_assignment_id is null and created_by_relationship_id is null
      and created_by_provider_organization_id is null)
    or (created_by_assignment_id is not null and created_by_relationship_id is not null
      and created_by_provider_organization_id is not null)
  ),
  constraint general_sales_opportunities_next_action_check check (
    (stage in ('new', 'qualified', 'proposal', 'decision')
      and next_action is not null and next_action_due_at is not null)
    or (stage in ('won', 'lost')
      and next_action is null and next_action_due_at is null)
  ),
  constraint general_sales_opportunities_value_check check (
    (estimated_value_cents is null and currency is null)
    or (estimated_value_cents between 0 and 100000000000
      and currency ~ '^[A-Z]{3}$')
  )
);

create table public.general_sales_opportunity_service_interests (
  organization_id uuid not null,
  opportunity_id uuid not null,
  service_definition_id uuid not null,
  is_primary boolean not null default false,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  primary key (organization_id, opportunity_id, service_definition_id),
  foreign key (organization_id, opportunity_id)
    references public.general_sales_opportunities(organization_id, id),
  foreign key (organization_id, service_definition_id)
    references public.service_definitions(organization_id, id)
);
create unique index general_sales_opportunity_one_primary_service_idx
  on public.general_sales_opportunity_service_interests(organization_id, opportunity_id)
  where is_primary;

create table public.general_sales_opportunity_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  opportunity_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  actor_membership_id uuid not null,
  actor_assignment_id uuid,
  event_type text not null check (event_type in ('created', 'updated')),
  resulting_stage public.general_sales_opportunity_stage not null,
  resulting_owner_name text not null,
  resulting_next_action text,
  resulting_next_action_due_at timestamptz,
  opportunity_version bigint not null check (opportunity_version > 0),
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint general_sales_opportunity_events_opportunity_fk
    foreign key (organization_id, opportunity_id)
    references public.general_sales_opportunities(organization_id, id),
  constraint general_sales_opportunity_events_actor_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint general_sales_opportunity_events_org_id_key
    unique (organization_id, opportunity_id, id),
  constraint general_sales_opportunity_events_result_check check (
    (resulting_stage in ('new', 'qualified', 'proposal', 'decision')
      and resulting_next_action is not null and resulting_next_action_due_at is not null)
    or (resulting_stage in ('won', 'lost')
      and resulting_next_action is null and resulting_next_action_due_at is null)
  )
);

create table public.general_sales_opportunity_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  opportunity_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  operation_type text not null check (operation_type in ('create', 'update')),
  request_fingerprint_sha256_checksum text not null check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  primary key (organization_id, operation_id),
  foreign key (organization_id, opportunity_id)
    references public.general_sales_opportunities(organization_id, id),
  foreign key (organization_id, opportunity_id, event_id)
    references public.general_sales_opportunity_events(organization_id, opportunity_id, id)
);

alter table public.general_sales_opportunities owner to postgres;
alter table public.general_sales_opportunity_service_interests owner to postgres;
alter table public.general_sales_opportunity_events owner to postgres;
alter table public.general_sales_opportunity_operations owner to postgres;
alter table public.general_sales_opportunities enable row level security;
alter table public.general_sales_opportunity_service_interests enable row level security;
alter table public.general_sales_opportunity_events enable row level security;
alter table public.general_sales_opportunity_operations enable row level security;
revoke all on table public.general_sales_opportunities,
  public.general_sales_opportunity_service_interests,
  public.general_sales_opportunity_events,
  public.general_sales_opportunity_operations from public, anon, authenticated, service_role;

create function public.reject_general_sales_opportunity_evidence_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  raise exception using errcode = '55000', message = 'GENERAL_SALES_INVARIANT_FAILURE';
end
$$;

create function public.guard_general_sales_opportunity_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE'
    or pg_catalog.current_setting('atlas.general_sales_mutation', true) <> 'allowed'
    or new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.title is distinct from old.title
    or new.source_type is distinct from old.source_type
    or new.client_id is distinct from old.client_id
    or new.prospect_name is distinct from old.prospect_name
    or new.created_by_membership_id is distinct from old.created_by_membership_id
    or new.created_by_assignment_id is distinct from old.created_by_assignment_id
    or new.created_by_relationship_id is distinct from old.created_by_relationship_id
    or new.created_by_provider_organization_id is distinct from old.created_by_provider_organization_id
    or new.estimated_value_cents is distinct from old.estimated_value_cents
    or new.currency is distinct from old.currency
    or new.created_at is distinct from old.created_at
    or new.version <> old.version + 1
    or old.stage in ('won', 'lost')
  then
    raise exception using errcode = '55000', message = 'GENERAL_SALES_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

create trigger general_sales_opportunities_guard_mutation before update or delete
on public.general_sales_opportunities for each row
execute function public.guard_general_sales_opportunity_mutation();
create trigger general_sales_service_interests_reject_mutation before update or delete
on public.general_sales_opportunity_service_interests for each row
execute function public.reject_general_sales_opportunity_evidence_mutation();
create trigger general_sales_events_reject_mutation before update or delete
on public.general_sales_opportunity_events for each row
execute function public.reject_general_sales_opportunity_evidence_mutation();
create trigger general_sales_operations_reject_mutation before update or delete
on public.general_sales_opportunity_operations for each row
execute function public.reject_general_sales_opportunity_evidence_mutation();

create function public.canonical_general_sales_text(
  p_value text, p_max_length integer, p_required boolean
)
returns text language plpgsql immutable security definer set search_path = '' as $$
declare v_value text;
begin
  v_value := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
  if p_max_length is null or p_max_length < 1
    or (p_required and coalesce(v_value, '') = '')
    or (not p_required and v_value = '')
    or pg_catalog.char_length(v_value) > p_max_length
    or v_value ~ '[<>[:cntrl:]]'
    or v_value ~ U&'[\00AD\061C\200B-\200F\202A-\202E\2060-\206F\FEFF\FFF9-\FFFB]'
    or v_value ~* '(password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)[[:space:]]*[:=]'
    or v_value ~ '(^|[^0-9])[0-9][0-9 -]{11,23}[0-9]([^0-9]|$)'
    or v_value ~ '(^|[^A-Za-z0-9])(sk|pk|rk)_[A-Za-z0-9_-]{16,}'
    or v_value ~ 'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'
  then
    raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

create function public.general_sales_fingerprint(p_request jsonb)
returns text language sql immutable security definer set search_path = '' as $$
  select pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(p_request::text, 'UTF8'), 'sha256'
  ), 'hex')
$$;

create function public.resolve_general_sales_actor_context(p_org_id uuid)
returns table(
  actor_user_id uuid, actor_membership_id uuid,
  effective_role public.organization_role, is_managed boolean,
  provider_organization_id uuid, relationship_id uuid, assignment_id uuid
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_user_id uuid := auth.uid(); v_profile public.profiles; v_managed record;
begin
  if v_user_id is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  select * into v_profile from public.profiles where id = v_user_id for share;
  if not found or v_profile.status <> 'active'
    or v_profile.active_organization_id is distinct from p_org_id
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_profile.active_managed_service_assignment_id is not null then
    select * into v_managed
    from public.resolve_active_managed_service_context(p_org_id, 'sales');
    if v_managed.effective_role not in ('administrator', 'sales_manager', 'salesperson') then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
    return query select v_managed.actor_user_id, v_managed.execution_membership_id,
      v_managed.effective_role, true, v_managed.provider_organization_id,
      v_managed.relationship_id, v_managed.assignment_id;
  else
    return query
    select membership.user_id, membership.id, membership.role, false,
      null::uuid, null::uuid, null::uuid
    from public.organization_memberships as membership
    join public.organizations as organization on organization.id = membership.organization_id
      and organization.status = 'active'
    where membership.organization_id = p_org_id and membership.user_id = v_user_id
      and membership.status = 'active'
      and membership.role in ('owner', 'administrator', 'sales_manager', 'salesperson')
    for share of membership, organization;
    if not found then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
  end if;
end
$$;

create function public.general_sales_opportunity_key(uuid, uuid, uuid)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key('general-sales-opportunity', $1, $2, $3)
$$;
create function public.general_sales_owner_key(uuid, uuid, uuid, boolean)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    case when $4 then 'general-sales-managed-owner' else 'general-sales-direct-owner' end,
    $1, $2, $3
  )
$$;
create function public.general_sales_client_key(uuid, uuid, uuid)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key('general-sales-client', $1, $2, $3)
$$;
create function public.general_sales_service_key(uuid, uuid, uuid)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key('general-sales-service', $1, $2, $3)
$$;

create function public.general_sales_owner_name(
  p_membership_id uuid, p_assignment_id uuid
)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(public.command_center_safe_label(profile.display_name), 'Sales owner')
  from public.organization_memberships membership
  join public.profiles profile on profile.id = membership.user_id
  where membership.id = coalesce(
    p_membership_id,
    (select assignment.execution_membership_id
     from public.managed_service_operator_assignments assignment
     where assignment.id = p_assignment_id)
  )
$$;

create function public.get_general_sales_opportunity_owners(p_org_id uuid)
returns table(owner_key text, owner_name text,
  effective_role public.organization_role, is_current_actor boolean)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  if v_actor.is_managed then
    return query
    select public.general_sales_owner_key(v_actor.actor_user_id, assignment.id,
        assignment.relationship_id, true),
      coalesce(public.command_center_safe_label(profile.display_name), 'Sales owner'),
      assignment.effective_role, assignment.id = v_actor.assignment_id
    from public.managed_service_operator_assignments assignment
    join public.managed_service_relationships relationship
      on relationship.id = assignment.relationship_id
      and relationship.status = 'active' and 'sales' = any(relationship.scopes)
    join public.organization_memberships provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.status = 'active'
    join public.organization_memberships execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = p_org_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    join public.profiles profile on profile.id = assignment.operator_user_id
      and profile.status = 'active'
    where assignment.relationship_id = v_actor.relationship_id
      and assignment.client_organization_id = p_org_id
      and assignment.status = 'active' and 'sales' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
      and assignment.effective_role in ('administrator', 'sales_manager', 'salesperson')
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role)
      and (v_actor.effective_role in ('administrator', 'sales_manager')
        or assignment.id = v_actor.assignment_id)
    order by assignment.id <> v_actor.assignment_id,
      pg_catalog.lower(coalesce(profile.display_name, '')), assignment.id;
  else
    return query
    select public.general_sales_owner_key(v_actor.actor_user_id, membership.id,
        p_org_id, false),
      coalesce(public.command_center_safe_label(profile.display_name), 'Sales owner'),
      membership.role, membership.id = v_actor.actor_membership_id
    from public.organization_memberships membership
    join public.profiles profile on profile.id = membership.user_id
      and profile.status = 'active'
    where membership.organization_id = p_org_id and membership.status = 'active'
      and membership.role in ('owner', 'administrator', 'sales_manager', 'salesperson')
      and (v_actor.effective_role in ('owner', 'administrator', 'sales_manager')
        or membership.id = v_actor.actor_membership_id)
    order by membership.id <> v_actor.actor_membership_id,
      pg_catalog.lower(coalesce(profile.display_name, '')), membership.id;
  end if;
end
$$;

create function public.get_general_sales_opportunity_clients(
  p_org_id uuid, p_limit integer default 200
)
returns table(client_key text, client_name text)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  return query select public.general_sales_client_key(
      v_actor.actor_user_id, client.id, p_org_id), client.name
    from public.clients client
    where client.organization_id = p_org_id and client.status = 'active'
    order by pg_catalog.lower(client.name), client.id limit p_limit;
end
$$;

create function public.get_general_sales_opportunity_services(
  p_org_id uuid, p_limit integer default 200
)
returns table(service_key text, service_name text)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  return query select public.general_sales_service_key(
      v_actor.actor_user_id, service.id, p_org_id), service.name
    from public.service_definitions service
    where service.organization_id = p_org_id and service.status = 'active'
    order by pg_catalog.lower(service.name), service.id limit p_limit;
end
$$;

create function public.get_general_sales_opportunities(
  p_org_id uuid, p_limit integer default 100
)
returns table(
  opportunity_key text, title text, party_name text,
  opportunity_stage public.general_sales_opportunity_stage, owner_name text,
  next_action text, next_action_due_at timestamptz, urgency_code text,
  primary_service_name text, additional_service_count integer,
  estimated_value_cents text, currency text, can_view_value boolean,
  opportunity_version bigint, evaluated_opportunity_count integer, is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_count integer; v_incomplete boolean;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  select pg_catalog.count(*)::integer,
    coalesce(pg_catalog.bool_or(opportunity.stage not in ('won','lost') and not (
      (opportunity.owner_membership_id is not null and exists (
        select 1 from public.organization_memberships membership
        join public.profiles profile on profile.id = membership.user_id
          and profile.status = 'active'
        where membership.id = opportunity.owner_membership_id
          and membership.organization_id = p_org_id and membership.status = 'active'
          and membership.role in ('owner','administrator','sales_manager','salesperson')))
      or (opportunity.owner_assignment_id is not null and exists (
        select 1 from public.managed_service_operator_assignments assignment
        join public.managed_service_relationships relationship
          on relationship.id = assignment.relationship_id
          and relationship.provider_organization_id = assignment.provider_organization_id
          and relationship.client_organization_id = assignment.client_organization_id
          and relationship.status = 'active'
          and 'sales' = any(relationship.scopes)
        join public.organizations provider
          on provider.id = assignment.provider_organization_id
          and provider.status = 'active'
        join public.organization_memberships provider_membership
          on provider_membership.id = assignment.provider_membership_id
          and provider_membership.organization_id = assignment.provider_organization_id
          and provider_membership.user_id = assignment.operator_user_id
          and provider_membership.status = 'active'
        join public.organization_memberships execution_membership
          on execution_membership.id = assignment.execution_membership_id
          and execution_membership.organization_id = assignment.client_organization_id
          and execution_membership.user_id = assignment.operator_user_id
          and execution_membership.status = 'archived'
          and execution_membership.role = assignment.effective_role
        join public.profiles profile on profile.id = assignment.operator_user_id
          and profile.status = 'active'
        where assignment.id = opportunity.owner_assignment_id
          and assignment.client_organization_id = p_org_id
          and assignment.status = 'active' and 'sales' = any(assignment.scopes)
          and assignment.scopes <@ relationship.scopes
          and assignment.effective_role in ('administrator','sales_manager','salesperson')
          and public.managed_service_role_permitted(
            provider_membership.role, assignment.effective_role)))
    )), false)
  into v_count, v_incomplete
  from public.general_sales_opportunities opportunity
  where opportunity.organization_id = p_org_id
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed and opportunity.owner_assignment_id = v_actor.assignment_id));
  return query
  select public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id),
    opportunity.title, coalesce(client.name, opportunity.prospect_name),
    opportunity.stage,
    coalesce(public.general_sales_owner_name(
      opportunity.owner_membership_id, opportunity.owner_assignment_id), 'Owner unavailable'),
    opportunity.next_action, opportunity.next_action_due_at,
    case when opportunity.stage in ('won','lost') then 'terminal'
      when opportunity.next_action_due_at <= pg_catalog.statement_timestamp() then 'overdue'
      else 'upcoming' end,
    primary_service.name,
    (select pg_catalog.count(*)::integer
      from public.general_sales_opportunity_service_interests extra
      where extra.organization_id = p_org_id and extra.opportunity_id = opportunity.id
        and not extra.is_primary),
    opportunity.estimated_value_cents::text, opportunity.currency, true,
    opportunity.version, v_count, v_count > p_limit,
    not v_incomplete and v_count <= p_limit
  from public.general_sales_opportunities opportunity
  left join public.clients client on client.organization_id = p_org_id
    and client.id = opportunity.client_id
  left join public.general_sales_opportunity_service_interests primary_interest
    on primary_interest.organization_id = p_org_id
    and primary_interest.opportunity_id = opportunity.id and primary_interest.is_primary
  left join public.service_definitions primary_service
    on primary_service.organization_id = p_org_id
    and primary_service.id = primary_interest.service_definition_id
  where opportunity.organization_id = p_org_id
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed and opportunity.owner_assignment_id = v_actor.assignment_id))
  order by opportunity.stage in ('won','lost'), opportunity.next_action_due_at nulls last,
    opportunity.created_at, opportunity.id limit p_limit;
  if not found then
    return query select null::text, null::text, null::text,
      null::public.general_sales_opportunity_stage, null::text, null::text,
      null::timestamptz, null::text, null::text, null::integer,
      null::text, null::text, null::boolean, null::bigint, v_count, false,
      not v_incomplete;
  end if;
end
$$;

create function public.get_general_sales_opportunity_detail(
  p_org_id uuid, p_opportunity_key text
)
returns table(
  opportunity_key text, title text, party_name text,
  stage public.general_sales_opportunity_stage, owner_name text,
  next_action text, next_action_due_at timestamptz, urgency_code text,
  primary_service_name text, additional_service_count integer,
  estimated_value_cents text, currency text, can_view_value boolean,
  version bigint, source_type public.general_sales_opportunity_source_type,
  service_names text[], event_type text,
  event_stage public.general_sales_opportunity_stage,
  event_owner_name text, event_next_action text,
  event_next_action_due_at timestamptz, event_version bigint,
  event_occurred_at timestamptz, history_count integer,
  history_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_opportunity public.general_sales_opportunities; v_history_count integer;
begin
  if p_opportunity_key is null or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  select opportunity.* into v_opportunity
  from public.general_sales_opportunities opportunity
  where opportunity.organization_id = p_org_id
    and public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id) = p_opportunity_key
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed and opportunity.owner_assignment_id = v_actor.assignment_id));
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select pg_catalog.count(*)::integer into v_history_count
    from public.general_sales_opportunity_events event
    where event.organization_id = p_org_id and event.opportunity_id = v_opportunity.id;
  return query
  select p_opportunity_key, v_opportunity.title,
    coalesce(client.name, v_opportunity.prospect_name), v_opportunity.stage,
    coalesce(public.general_sales_owner_name(
      v_opportunity.owner_membership_id, v_opportunity.owner_assignment_id), 'Owner unavailable'),
    v_opportunity.next_action, v_opportunity.next_action_due_at,
    case when v_opportunity.stage in ('won','lost') then 'terminal'
      when v_opportunity.next_action_due_at <= pg_catalog.statement_timestamp() then 'overdue'
      else 'upcoming' end,
    (select service.name from public.general_sales_opportunity_service_interests interest
      join public.service_definitions service on service.organization_id = interest.organization_id
        and service.id = interest.service_definition_id
      where interest.organization_id = p_org_id and interest.opportunity_id = v_opportunity.id
        and interest.is_primary),
    (select pg_catalog.count(*)::integer
      from public.general_sales_opportunity_service_interests interest
      where interest.organization_id = p_org_id and interest.opportunity_id = v_opportunity.id
        and not interest.is_primary),
    v_opportunity.estimated_value_cents::text, v_opportunity.currency, true,
    v_opportunity.version, v_opportunity.source_type,
    (select pg_catalog.array_agg(service.name order by interest.is_primary desc,
        pg_catalog.lower(service.name), service.id)
      from public.general_sales_opportunity_service_interests interest
      join public.service_definitions service on service.organization_id = interest.organization_id
        and service.id = interest.service_definition_id
      where interest.organization_id = p_org_id and interest.opportunity_id = v_opportunity.id),
    event.event_type, event.resulting_stage, event.resulting_owner_name,
    event.resulting_next_action, event.resulting_next_action_due_at,
    event.opportunity_version, event.occurred_at,
    v_history_count, v_history_count > 100, v_history_count <= 100
  from public.general_sales_opportunity_events event
  left join public.clients client on client.organization_id = p_org_id
    and client.id = v_opportunity.client_id
  where event.organization_id = p_org_id and event.opportunity_id = v_opportunity.id
  order by event.opportunity_version desc, event.id desc limit 100;
end
$$;

create function public.resolve_general_sales_owner(
  p_org_id uuid, p_owner_key text, p_actor_user_id uuid,
  p_effective_role public.organization_role, p_is_managed boolean,
  p_relationship_id uuid, p_assignment_id uuid,
  out owner_membership_id uuid, out owner_assignment_id uuid,
  out owner_relationship_id uuid, out owner_provider_organization_id uuid,
  out owner_name text
)
language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_owner_key is null or p_owner_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
  end if;
  if p_is_managed then
    select null::uuid, assignment.id, assignment.relationship_id,
      assignment.provider_organization_id,
      coalesce(public.command_center_safe_label(profile.display_name), 'Sales owner')
    into owner_membership_id, owner_assignment_id, owner_relationship_id,
      owner_provider_organization_id, owner_name
    from public.managed_service_operator_assignments assignment
    join public.managed_service_relationships relationship
      on relationship.id = assignment.relationship_id
      and relationship.provider_organization_id = assignment.provider_organization_id
      and relationship.client_organization_id = assignment.client_organization_id
      and relationship.status = 'active'
      and 'sales' = any(relationship.scopes)
    join public.organizations provider
      on provider.id = assignment.provider_organization_id
      and provider.status = 'active'
    join public.organization_memberships provider_membership
      on provider_membership.id = assignment.provider_membership_id
      and provider_membership.organization_id = assignment.provider_organization_id
      and provider_membership.user_id = assignment.operator_user_id
      and provider_membership.status = 'active'
    join public.organization_memberships execution_membership
      on execution_membership.id = assignment.execution_membership_id
      and execution_membership.organization_id = p_org_id
      and execution_membership.user_id = assignment.operator_user_id
      and execution_membership.status = 'archived'
      and execution_membership.role = assignment.effective_role
    join public.profiles profile on profile.id = assignment.operator_user_id
      and profile.status = 'active'
    where assignment.relationship_id = p_relationship_id
      and assignment.client_organization_id = p_org_id
      and assignment.status = 'active' and 'sales' = any(assignment.scopes)
      and assignment.scopes <@ relationship.scopes
      and assignment.effective_role in ('administrator','sales_manager','salesperson')
      and public.managed_service_role_permitted(
        provider_membership.role, assignment.effective_role)
      and public.general_sales_owner_key(p_actor_user_id, assignment.id,
        assignment.relationship_id, true) = p_owner_key
      and (p_effective_role in ('administrator','sales_manager')
        or assignment.id = p_assignment_id)
    for share of assignment, relationship, provider_membership, execution_membership, profile;
  else
    select membership.id, null::uuid, null::uuid, null::uuid,
      coalesce(public.command_center_safe_label(profile.display_name), 'Sales owner')
    into owner_membership_id, owner_assignment_id, owner_relationship_id,
      owner_provider_organization_id, owner_name
    from public.organization_memberships membership
    join public.profiles profile on profile.id = membership.user_id and profile.status = 'active'
    where membership.organization_id = p_org_id and membership.status = 'active'
      and membership.role in ('owner','administrator','sales_manager','salesperson')
      and public.general_sales_owner_key(p_actor_user_id, membership.id,
        p_org_id, false) = p_owner_key
      and (p_effective_role in ('owner','administrator','sales_manager')
        or membership.user_id = p_actor_user_id)
    for share of membership, profile;
  end if;
  if owner_membership_id is null and owner_assignment_id is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.create_general_sales_opportunity(
  p_org_id uuid, p_operation_id uuid, p_title text,
  p_source_type public.general_sales_opportunity_source_type,
  p_client_key text, p_prospect_name text, p_owner_key text,
  p_next_action text, p_next_action_due_at timestamptz,
  p_estimated_value_cents text, p_currency text,
  p_primary_service_key text, p_additional_service_keys text[]
)
returns table(opportunity_key text,
  opportunity_stage public.general_sales_opportunity_stage,
  opportunity_version bigint, replayed boolean)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_existing public.general_sales_opportunity_operations;
  v_opportunity public.general_sales_opportunities; v_owner record;
  v_title text; v_prospect text; v_action text; v_currency text;
  v_value bigint; v_client_id uuid; v_primary_id uuid; v_service_id uuid;
  v_additional_ids uuid[] := array[]::uuid[]; v_key text; v_fingerprint text;
  v_event_id uuid; v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  if p_operation_id is null or p_source_type is null
    or p_next_action_due_at is null
    or (p_client_key is null) = (p_prospect_name is null)
  then raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT'; end if;
  v_title := public.canonical_general_sales_text(p_title, 160, true);
  v_action := public.canonical_general_sales_text(p_next_action, 500, true);
  if p_prospect_name is not null then
    v_prospect := public.canonical_general_sales_text(p_prospect_name, 160, true);
  end if;
  if p_estimated_value_cents is null then
    if p_currency is not null then
      raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
    end if;
  else
    if p_estimated_value_cents !~ '^(0|[1-9][0-9]{0,11})$' then
      raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
    end if;
    v_value := p_estimated_value_cents::bigint;
    if v_value > 100000000000 then
      raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT';
    end if;
    v_currency := pg_catalog.upper(pg_catalog.btrim(p_currency));
  end if;
  v_fingerprint := public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.general-sales-command.v1','create',v_title,p_source_type,p_client_key,
    v_prospect,p_owner_key,v_action,p_next_action_due_at,
    v_value,v_currency,p_primary_service_key,p_additional_service_keys));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text,0));
  select * into v_existing from public.general_sales_opportunity_operations
    where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.operation_type <> 'create'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then raise exception using errcode = '23505', message = 'GENERAL_SALES_OPERATION_CONFLICT'; end if;
    return query select v_existing.result_snapshot->>'opportunity_key',
      (v_existing.result_snapshot->>'stage')::public.general_sales_opportunity_stage,
      (v_existing.result_snapshot->>'version')::bigint, true;
    return;
  end if;
  perform 1 from public.organizations organization where organization.id = p_org_id
    and organization.status = 'active'
    and (v_value is null or organization.default_currency = v_currency) for share;
  if not found then raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT'; end if;
  select * into v_owner from public.resolve_general_sales_owner(
    p_org_id,p_owner_key,v_actor.actor_user_id,v_actor.effective_role,
    v_actor.is_managed,v_actor.relationship_id,v_actor.assignment_id);
  if p_client_key is not null then
    select client.id into v_client_id from public.clients client
    where client.organization_id = p_org_id and client.status = 'active'
      and public.general_sales_client_key(v_actor.actor_user_id, client.id, p_org_id) = p_client_key
    for share;
    if not found then raise exception using errcode = '42501', message = 'NOT_AUTHORIZED'; end if;
  end if;
  if p_additional_service_keys is null then p_additional_service_keys := array[]::text[]; end if;
  if pg_catalog.cardinality(p_additional_service_keys) > 20
    or pg_catalog.array_position(p_additional_service_keys, null) is not null
  then raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT'; end if;
  if p_primary_service_key is not null then
    select service.id into v_primary_id from public.service_definitions service
    where service.organization_id = p_org_id and service.status = 'active'
      and public.general_sales_service_key(v_actor.actor_user_id, service.id, p_org_id)
        = p_primary_service_key for share;
    if not found then raise exception using errcode = '42501', message = 'NOT_AUTHORIZED'; end if;
  end if;
  foreach v_key in array p_additional_service_keys loop
    select service.id into v_service_id from public.service_definitions service
    where service.organization_id = p_org_id and service.status = 'active'
      and public.general_sales_service_key(v_actor.actor_user_id, service.id, p_org_id) = v_key
    for share;
    if not found or v_service_id = v_primary_id or v_service_id = any(v_additional_ids) then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
    v_additional_ids := pg_catalog.array_append(v_additional_ids, v_service_id);
  end loop;
  insert into public.general_sales_opportunities(
    organization_id,title,source_type,client_id,prospect_name,
    owner_membership_id,owner_assignment_id,owner_relationship_id,
    owner_provider_organization_id,created_by_membership_id,
    created_by_assignment_id,created_by_relationship_id,
    created_by_provider_organization_id,next_action,next_action_due_at,
    estimated_value_cents,currency
  ) values (p_org_id,v_title,p_source_type,v_client_id,v_prospect,
    v_owner.owner_membership_id,v_owner.owner_assignment_id,
    v_owner.owner_relationship_id,v_owner.owner_provider_organization_id,
    v_actor.actor_membership_id,v_actor.assignment_id,v_actor.relationship_id,
    v_actor.provider_organization_id,v_action,p_next_action_due_at,v_value,v_currency)
  returning * into v_opportunity;
  if v_primary_id is not null then insert into public.general_sales_opportunity_service_interests
    values(p_org_id,v_opportunity.id,v_primary_id,true,pg_catalog.transaction_timestamp()); end if;
  insert into public.general_sales_opportunity_service_interests(
    organization_id,opportunity_id,service_definition_id,is_primary)
  select p_org_id,v_opportunity.id,service_id,false
    from pg_catalog.unnest(v_additional_ids) service_id;
  insert into public.general_sales_opportunity_events(
    organization_id,opportunity_id,actor_user_id,actor_membership_id,
    actor_assignment_id,event_type,resulting_stage,resulting_owner_name,
    resulting_next_action,resulting_next_action_due_at,opportunity_version
  ) values (p_org_id,v_opportunity.id,v_actor.actor_user_id,v_actor.actor_membership_id,
    v_actor.assignment_id,'created',v_opportunity.stage,v_owner.owner_name,
    v_action,p_next_action_due_at,1) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object(
    'opportunity_key',public.general_sales_opportunity_key(
      v_actor.actor_user_id,v_opportunity.id,p_org_id),
    'stage',v_opportunity.stage,'version',v_opportunity.version);
  insert into public.general_sales_opportunity_operations values(
    p_org_id,p_operation_id,v_opportunity.id,v_actor.actor_user_id,'create',
    v_fingerprint,v_event_id,v_snapshot,pg_catalog.transaction_timestamp());
  if v_actor.is_managed then
    insert into public.managed_service_events(event_kind,actor_user_id,
      provider_organization_id,client_organization_id,relationship_id,
      assignment_id,scope,action) values ('delegated_mutation',v_actor.actor_user_id,
      v_actor.provider_organization_id,p_org_id,v_actor.relationship_id,
      v_actor.assignment_id,'sales','create_general_sales_opportunity');
  end if;
  return query select v_snapshot->>'opportunity_key',v_opportunity.stage,1::bigint,false;
end
$$;

create function public.update_general_sales_opportunity(
  p_org_id uuid, p_opportunity_key text, p_operation_id uuid,
  p_expected_version bigint, p_target_stage public.general_sales_opportunity_stage,
  p_next_action text, p_next_action_due_at timestamptz, p_owner_key text
)
returns table(opportunity_key text,
  opportunity_stage public.general_sales_opportunity_stage,
  opportunity_version bigint, replayed boolean)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_existing public.general_sales_opportunity_operations;
  v_opportunity public.general_sales_opportunities; v_owner record;
  v_action text; v_fingerprint text; v_event_id uuid; v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  if p_opportunity_key is null or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operation_id is null or p_expected_version is null or p_target_stage is null
    or (p_target_stage in ('won','lost')
      and (p_next_action is not null or p_next_action_due_at is not null))
    or (p_target_stage not in ('won','lost')
      and (p_next_action is null or p_next_action_due_at is null))
  then raise exception using errcode = '22023', message = 'GENERAL_SALES_INVALID_INPUT'; end if;
  if p_target_stage not in ('won','lost') then
    v_action := public.canonical_general_sales_text(p_next_action,500,true);
  end if;
  v_fingerprint := public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.general-sales-command.v1','update',p_opportunity_key,p_expected_version,
    p_target_stage,v_action,p_next_action_due_at,p_owner_key));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text,0));
  select opportunity.* into v_opportunity from public.general_sales_opportunities opportunity
  where opportunity.organization_id = p_org_id
    and public.general_sales_opportunity_key(v_actor.actor_user_id,opportunity.id,p_org_id)
      = p_opportunity_key
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed and opportunity.owner_assignment_id = v_actor.assignment_id))
  for update;
  if not found then raise exception using errcode = '42501', message = 'NOT_AUTHORIZED'; end if;
  select * into v_existing from public.general_sales_opportunity_operations
    where organization_id = p_org_id and operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.operation_type <> 'update'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then raise exception using errcode = '23505', message = 'GENERAL_SALES_OPERATION_CONFLICT'; end if;
    return query select v_existing.result_snapshot->>'opportunity_key',
      (v_existing.result_snapshot->>'stage')::public.general_sales_opportunity_stage,
      (v_existing.result_snapshot->>'version')::bigint,true;
    return;
  end if;
  if v_opportunity.version <> p_expected_version then
    raise exception using errcode = '40001', message = 'GENERAL_SALES_STALE_VERSION';
  end if;
  if v_opportunity.stage in ('won','lost') or not (
    p_target_stage = v_opportunity.stage
    or (v_opportunity.stage='new' and p_target_stage='qualified')
    or (v_opportunity.stage='qualified' and p_target_stage='proposal')
    or (v_opportunity.stage='proposal' and p_target_stage='decision')
    or (v_opportunity.stage='decision' and p_target_stage='won')
    or p_target_stage='lost'
  ) or (p_target_stage = 'won' and v_opportunity.client_id is null)
  then raise exception using errcode = '55000', message = 'GENERAL_SALES_INVALID_TRANSITION'; end if;
  select * into v_owner from public.resolve_general_sales_owner(
    p_org_id,p_owner_key,v_actor.actor_user_id,v_actor.effective_role,
    v_actor.is_managed,v_actor.relationship_id,v_actor.assignment_id);
  perform pg_catalog.set_config('atlas.general_sales_mutation','allowed',true);
  update public.general_sales_opportunities as opportunity set stage=p_target_stage,
    owner_membership_id=v_owner.owner_membership_id,
    owner_assignment_id=v_owner.owner_assignment_id,
    owner_relationship_id=v_owner.owner_relationship_id,
    owner_provider_organization_id=v_owner.owner_provider_organization_id,
    next_action=v_action,next_action_due_at=p_next_action_due_at,
    version=opportunity.version+1,updated_at=pg_catalog.transaction_timestamp()
  where opportunity.organization_id=p_org_id and opportunity.id=v_opportunity.id
  returning opportunity.* into v_opportunity;
  perform pg_catalog.set_config('atlas.general_sales_mutation','',true);
  insert into public.general_sales_opportunity_events(
    organization_id,opportunity_id,actor_user_id,actor_membership_id,
    actor_assignment_id,event_type,resulting_stage,resulting_owner_name,
    resulting_next_action,resulting_next_action_due_at,opportunity_version)
  values(p_org_id,v_opportunity.id,v_actor.actor_user_id,v_actor.actor_membership_id,
    v_actor.assignment_id,'updated',v_opportunity.stage,v_owner.owner_name,
    v_opportunity.next_action,v_opportunity.next_action_due_at,v_opportunity.version)
  returning id into v_event_id;
  v_snapshot:=pg_catalog.jsonb_build_object('opportunity_key',p_opportunity_key,
    'stage',v_opportunity.stage,'version',v_opportunity.version);
  insert into public.general_sales_opportunity_operations values(
    p_org_id,p_operation_id,v_opportunity.id,v_actor.actor_user_id,'update',
    v_fingerprint,v_event_id,v_snapshot,pg_catalog.transaction_timestamp());
  if v_actor.is_managed then
    insert into public.managed_service_events(event_kind,actor_user_id,
      provider_organization_id,client_organization_id,relationship_id,
      assignment_id,scope,action) values ('delegated_mutation',v_actor.actor_user_id,
      v_actor.provider_organization_id,p_org_id,v_actor.relationship_id,
      v_actor.assignment_id,'sales','update_general_sales_opportunity');
  end if;
  return query select p_opportunity_key,v_opportunity.stage,v_opportunity.version,false;
end
$$;

alter function public.reject_general_sales_opportunity_evidence_mutation() owner to postgres;
alter function public.guard_general_sales_opportunity_mutation() owner to postgres;
alter function public.canonical_general_sales_text(text,integer,boolean) owner to postgres;
alter function public.general_sales_fingerprint(jsonb) owner to postgres;
alter function public.resolve_general_sales_actor_context(uuid) owner to postgres;
alter function public.general_sales_opportunity_key(uuid,uuid,uuid) owner to postgres;
alter function public.general_sales_owner_key(uuid,uuid,uuid,boolean) owner to postgres;
alter function public.general_sales_client_key(uuid,uuid,uuid) owner to postgres;
alter function public.general_sales_service_key(uuid,uuid,uuid) owner to postgres;
alter function public.general_sales_owner_name(uuid,uuid) owner to postgres;
alter function public.resolve_general_sales_owner(uuid,text,uuid,
  public.organization_role,boolean,uuid,uuid) owner to postgres;
alter function public.get_general_sales_opportunity_owners(uuid) owner to postgres;
alter function public.get_general_sales_opportunity_clients(uuid,integer) owner to postgres;
alter function public.get_general_sales_opportunity_services(uuid,integer) owner to postgres;
alter function public.get_general_sales_opportunities(uuid,integer) owner to postgres;
alter function public.get_general_sales_opportunity_detail(uuid,text) owner to postgres;
alter function public.create_general_sales_opportunity(uuid,uuid,text,
  public.general_sales_opportunity_source_type,text,text,text,text,timestamptz,
  text,text,text,text[]) owner to postgres;
alter function public.update_general_sales_opportunity(uuid,text,uuid,bigint,
  public.general_sales_opportunity_stage,text,timestamptz,text) owner to postgres;

revoke all on function public.reject_general_sales_opportunity_evidence_mutation(),
  public.guard_general_sales_opportunity_mutation(),
  public.canonical_general_sales_text(text,integer,boolean),
  public.general_sales_fingerprint(jsonb),
  public.resolve_general_sales_actor_context(uuid),
  public.general_sales_opportunity_key(uuid,uuid,uuid),
  public.general_sales_owner_key(uuid,uuid,uuid,boolean),
  public.general_sales_client_key(uuid,uuid,uuid),
  public.general_sales_service_key(uuid,uuid,uuid),
  public.general_sales_owner_name(uuid,uuid),
  public.resolve_general_sales_owner(uuid,text,uuid,
    public.organization_role,boolean,uuid,uuid)
from public,anon,authenticated,service_role;
revoke all on function public.get_general_sales_opportunity_owners(uuid),
  public.get_general_sales_opportunity_clients(uuid,integer),
  public.get_general_sales_opportunity_services(uuid,integer),
  public.get_general_sales_opportunities(uuid,integer),
  public.get_general_sales_opportunity_detail(uuid,text),
  public.create_general_sales_opportunity(uuid,uuid,text,
    public.general_sales_opportunity_source_type,text,text,text,text,timestamptz,
    text,text,text,text[]),
  public.update_general_sales_opportunity(uuid,text,uuid,bigint,
    public.general_sales_opportunity_stage,text,timestamptz,text)
from public,anon,service_role;
grant execute on function public.get_general_sales_opportunity_owners(uuid),
  public.get_general_sales_opportunity_clients(uuid,integer),
  public.get_general_sales_opportunity_services(uuid,integer),
  public.get_general_sales_opportunities(uuid,integer),
  public.get_general_sales_opportunity_detail(uuid,text),
  public.create_general_sales_opportunity(uuid,uuid,text,
    public.general_sales_opportunity_source_type,text,text,text,text,timestamptz,
    text,text,text,text[]),
  public.update_general_sales_opportunity(uuid,text,uuid,bigint,
    public.general_sales_opportunity_stage,text,timestamptz,text)
to authenticated;

comment on table public.general_sales_opportunities is
  'Tenant-owned general Sales aggregate, separate from legacy Direct Mail Opportunities.';
comment on table public.general_sales_opportunity_events is
  'Immutable role-safe stage, ownership, and next-action history.';
comment on table public.general_sales_opportunity_operations is
  'Immutable exact-replay evidence for general Sales commands.';

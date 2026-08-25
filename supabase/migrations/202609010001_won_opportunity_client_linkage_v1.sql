-- Won Opportunity Client Linkage V1 requires an explicit, authoritative Client
-- decision before the terminal Won transition. General Sales remains separate
-- from Direct Mail and no Service Delivery state is created here.

alter table public.general_sales_opportunity_events
  drop constraint general_sales_opportunity_events_event_type_check,
  add constraint general_sales_opportunity_events_event_type_check check (
    event_type in ('created', 'updated', 'won_client_linked')
  ),
  add column resulting_client_id uuid,
  add column client_resolution text,
  add column create_separate_confirmed boolean,
  add constraint general_sales_events_resulting_client_fk foreign key (
    organization_id, resulting_client_id
  ) references public.clients(organization_id, id),
  add constraint general_sales_events_client_linkage_check check (
    (event_type = 'won_client_linked'
      and resulting_stage = 'won'
      and resulting_client_id is not null
      and client_resolution in ('existing_client', 'new_client')
      and create_separate_confirmed is not null)
    or (event_type <> 'won_client_linked'
      and resulting_client_id is null
      and client_resolution is null
      and create_separate_confirmed is null)
  );

alter table public.general_sales_opportunity_operations
  drop constraint general_sales_opportunity_operations_operation_type_check,
  add constraint general_sales_opportunity_operations_operation_type_check check (
    operation_type in ('create', 'update', 'win_client_linkage')
  );

create table public.general_sales_won_client_linkages (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  opportunity_id uuid not null,
  client_id uuid not null,
  source_managed_lead_id uuid,
  actor_user_id uuid not null references auth.users(id),
  actor_membership_id uuid not null,
  actor_assignment_id uuid,
  resolution text not null,
  duplicate_candidate_count integer not null check (duplicate_candidate_count >= 0),
  create_separate_confirmed boolean not null,
  client_created boolean not null,
  client_event_id uuid,
  opportunity_event_id uuid not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint general_sales_won_linkages_opportunity_fk foreign key (
    organization_id, opportunity_id
  ) references public.general_sales_opportunities(organization_id, id),
  constraint general_sales_won_linkages_client_fk foreign key (
    organization_id, client_id
  ) references public.clients(organization_id, id),
  constraint general_sales_won_linkages_source_lead_fk foreign key (
    organization_id, source_managed_lead_id
  ) references public.managed_leads(organization_id, id),
  constraint general_sales_won_linkages_actor_membership_fk foreign key (
    organization_id, actor_membership_id
  ) references public.organization_memberships(organization_id, id),
  constraint general_sales_won_linkages_client_event_fk foreign key (
    organization_id, client_id, client_event_id
  ) references public.client_events(organization_id, client_id, id),
  constraint general_sales_won_linkages_opportunity_event_fk foreign key (
    organization_id, opportunity_id, opportunity_event_id
  ) references public.general_sales_opportunity_events(
    organization_id, opportunity_id, id
  ),
  constraint general_sales_won_linkages_resolution_check check (
    (resolution = 'existing_client'
      and not client_created
      and client_event_id is null
      and not create_separate_confirmed)
    or (resolution = 'new_client'
      and client_created
      and client_event_id is not null)
  ),
  constraint general_sales_won_linkages_opportunity_key unique (
    organization_id, opportunity_id
  ),
  constraint general_sales_won_linkages_event_key unique (opportunity_event_id),
  constraint general_sales_won_linkages_client_event_key unique (client_event_id)
);

alter table public.general_sales_won_client_linkages owner to postgres;
alter table public.general_sales_won_client_linkages enable row level security;
revoke all on table public.general_sales_won_client_linkages
from public, anon, authenticated, service_role;

create function public.reject_general_sales_won_linkage_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  raise exception using
    errcode = '55000', message = 'GENERAL_SALES_WON_LINKAGE_INVARIANT_FAILURE';
end
$$;

create trigger general_sales_won_linkages_reject_mutation
before update or delete on public.general_sales_won_client_linkages
for each row execute function public.reject_general_sales_won_linkage_mutation();

-- Candidate matching is intentionally deterministic and advisory. It uses only
-- exact canonical business name, exact lower-cased email, or exact phone digits.
create function public.general_sales_won_client_candidates(
  p_org_id uuid,
  p_opportunity_id uuid,
  p_client_name text,
  p_include_source_contact boolean
)
returns table(
  client_id uuid,
  client_name text,
  is_exact_name_match boolean
)
language sql stable security definer set search_path = '' as $$
  with source as (
    select
      opportunity.source_managed_lead_id,
      case when p_include_source_contact
        and lead.contact_email is not null
        and pg_catalog.char_length(lead.contact_email) <= 254
        then pg_catalog.lower(pg_catalog.btrim(lead.contact_email)) end as email,
      case when p_include_source_contact and lead.contact_phone is not null
        then pg_catalog.regexp_replace(lead.contact_phone, '[^0-9]', '', 'g') end
        as phone_digits
    from public.general_sales_opportunities as opportunity
    left join public.managed_leads as lead
      on lead.organization_id = opportunity.organization_id
      and lead.id = opportunity.source_managed_lead_id
    where opportunity.organization_id = p_org_id
      and opportunity.id = p_opportunity_id
  )
  select distinct
    client.id,
    client.name,
    client.normalized_name = pg_catalog.lower(p_client_name)
  from public.clients as client
  cross join source
  where client.organization_id = p_org_id
    and client.status = 'active'
    and (
      client.normalized_name = pg_catalog.lower(p_client_name)
      or exists (
        select 1
        from public.advertiser_contacts as contact
        where contact.organization_id = p_org_id
          and contact.client_id = client.id
          and contact.status = 'active'
          and (
            (source.email is not null
              and pg_catalog.lower(pg_catalog.btrim(contact.email)) = source.email)
            or (source.phone_digits is not null
              and source.phone_digits <> ''
              and pg_catalog.regexp_replace(
                contact.phone, '[^0-9]', '', 'g'
              ) = source.phone_digits)
          )
      )
    )
$$;

create function public.get_general_sales_won_client_review(
  p_org_id uuid,
  p_opportunity_key text,
  p_limit integer default 200
)
returns table(
  client_key text,
  client_name text,
  is_exact_name_match boolean,
  linked_client_key text,
  linked_client_name text,
  candidate_count integer,
  exact_match_count integer,
  is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record;
  v_opportunity public.general_sales_opportunities;
  v_linked_client public.clients;
  v_review_name text;
  v_include_source_contact boolean := false;
  v_candidate_count integer;
  v_exact_match_count integer;
  v_linked_complete boolean := true;
begin
  if p_opportunity_key is null
    or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_limit is null or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'GENERAL_SALES_WON_LINKAGE_INVALID_INPUT';
  end if;

  select * into v_actor
  from public.resolve_general_sales_actor_context(p_org_id);
  select opportunity.* into v_opportunity
  from public.general_sales_opportunities as opportunity
  where opportunity.organization_id = p_org_id
    and public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ) = p_opportunity_key
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed
        and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed
        and opportunity.owner_assignment_id = v_actor.assignment_id));
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if v_opportunity.client_id is not null then
    select client.* into v_linked_client
    from public.clients as client
    where client.organization_id = p_org_id
      and client.id = v_opportunity.client_id
      and client.status = 'active';
    v_linked_complete := found;
  end if;
  v_review_name := public.canonical_client_name(coalesce(
    v_opportunity.prospect_name, v_linked_client.name
  ));
  if v_opportunity.source_managed_lead_id is not null then
    v_include_source_contact := exists (
      select 1
      from public.managed_leads as lead
      where lead.organization_id = p_org_id
        and lead.id = v_opportunity.source_managed_lead_id
        and lead.stage::text = 'converted'
        and ((v_actor.is_managed
            and lead.provider_organization_id = v_actor.provider_organization_id
            and lead.managed_relationship_id = v_actor.relationship_id
            and (v_actor.effective_role in ('administrator', 'sales_manager')
              or lead.assigned_assignment_id = v_actor.assignment_id))
          or (not v_actor.is_managed
            and v_actor.effective_role in ('owner', 'administrator')))
    );
  end if;

  select pg_catalog.count(*)::integer,
    pg_catalog.count(*) filter (where candidate.is_exact_name_match)::integer
  into v_candidate_count, v_exact_match_count
  from public.general_sales_won_client_candidates(
    p_org_id, v_opportunity.id, v_review_name, v_include_source_contact
  ) as candidate;

  return query
  with candidates as (
    select candidate.*
    from public.general_sales_won_client_candidates(
      p_org_id, v_opportunity.id, v_review_name, v_include_source_contact
    ) as candidate
    order by candidate.is_exact_name_match desc,
      pg_catalog.lower(candidate.client_name), candidate.client_id
    limit p_limit
  )
  select
    public.general_sales_client_key(
      v_actor.actor_user_id, candidate.client_id, p_org_id
    ),
    public.command_center_safe_label(candidate.client_name),
    candidate.is_exact_name_match,
    case when v_linked_complete and v_opportunity.client_id is not null
      then public.general_sales_client_key(
        v_actor.actor_user_id, v_opportunity.client_id, p_org_id
      ) end,
    case when v_linked_complete
      then public.command_center_safe_label(v_linked_client.name) end,
    v_candidate_count,
    v_exact_match_count,
    v_candidate_count > p_limit,
    v_linked_complete and v_candidate_count <= p_limit
  from candidates as candidate
  union all
  select
    null::text, null::text, null::boolean,
    case when v_linked_complete and v_opportunity.client_id is not null
      then public.general_sales_client_key(
        v_actor.actor_user_id, v_opportunity.client_id, p_org_id
      ) end,
    case when v_linked_complete
      then public.command_center_safe_label(v_linked_client.name) end,
    0, 0, false, v_linked_complete
  where v_candidate_count = 0;
end
$$;

create or replace function public.guard_general_sales_opportunity_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op <> 'DELETE'
    and new.stage = 'won'
    and pg_catalog.current_setting(
      'atlas.general_sales_won_client_linkage', true
    ) is distinct from 'allowed'
  then
    raise exception using
      errcode = '55000', message = 'GENERAL_SALES_EXPLICIT_CLIENT_LINK_REQUIRED';
  end if;
  if tg_op = 'DELETE'
    or pg_catalog.current_setting('atlas.general_sales_mutation', true) <> 'allowed'
    or new.id is distinct from old.id
    or new.organization_id is distinct from old.organization_id
    or new.title is distinct from old.title
    or new.source_type is distinct from old.source_type
    or new.source_managed_lead_id is distinct from old.source_managed_lead_id
    or ((new.client_id is distinct from old.client_id
        or new.prospect_name is distinct from old.prospect_name)
      and (new.stage <> 'won'
        or pg_catalog.current_setting(
          'atlas.general_sales_won_client_linkage', true
        ) is distinct from 'allowed'))
    or new.created_by_membership_id is distinct from old.created_by_membership_id
    or new.created_by_assignment_id is distinct from old.created_by_assignment_id
    or new.created_by_relationship_id is distinct from old.created_by_relationship_id
    or new.created_by_provider_organization_id is distinct from
      old.created_by_provider_organization_id
    or new.created_at is distinct from old.created_at
    or new.version <> old.version + 1
    or old.stage in ('won', 'lost')
  then
    raise exception using
      errcode = '55000', message = 'GENERAL_SALES_INVARIANT_FAILURE';
  end if;
  return new;
end
$$;

create function public.win_general_sales_opportunity(
  p_org_id uuid,
  p_opportunity_key text,
  p_operation_id uuid,
  p_expected_version bigint,
  p_resolution text,
  p_client_key text,
  p_new_client_name text,
  p_create_separate_confirmed boolean
)
returns table(
  opportunity_key text,
  opportunity_stage public.general_sales_opportunity_stage,
  opportunity_version bigint,
  replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record;
  v_client_actor record;
  v_existing public.general_sales_opportunity_operations;
  v_opportunity public.general_sales_opportunities;
  v_owner record;
  v_owner_key text;
  v_client public.clients;
  v_lead public.managed_leads;
  v_source_contact_safe boolean := false;
  v_new_client_name text;
  v_fingerprint text;
  v_candidate_count integer := 0;
  v_exact_match_count integer := 0;
  v_service_count integer;
  v_active_service_count integer;
  v_primary_service_id uuid;
  v_service_ids uuid[] := array[]::uuid[];
  v_service_names text[] := array[]::text[];
  v_contact_email text;
  v_contact_phone text;
  v_client_event_id uuid;
  v_opportunity_event_id uuid;
  v_snapshot jsonb;
begin
  select * into v_actor
  from public.resolve_general_sales_actor_context(p_org_id);
  if p_opportunity_key is null
    or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_operation_id is null
    or p_expected_version is null or p_expected_version < 1
    or p_resolution not in ('existing_client', 'new_client')
    or p_create_separate_confirmed is null
    or (p_resolution = 'existing_client' and (
      p_client_key is null
      or p_client_key !~ '^msp1_[0-9a-f]{64}$'
      or p_new_client_name is not null
      or p_create_separate_confirmed))
    or (p_resolution = 'new_client' and (
      p_client_key is not null or p_new_client_name is null))
  then
    raise exception using
      errcode = '22023', message = 'GENERAL_SALES_WON_LINKAGE_INVALID_INPUT';
  end if;
  if p_resolution = 'new_client' then
    v_new_client_name := public.canonical_client_name(p_new_client_name);
    if v_actor.effective_role not in ('owner', 'administrator', 'sales_manager') then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
    if v_actor.is_managed then
      select * into v_client_actor
      from public.resolve_active_managed_service_context(p_org_id, 'client_core');
      if v_client_actor.assignment_id <> v_actor.assignment_id
        or v_client_actor.relationship_id <> v_actor.relationship_id
      then
        raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
      end if;
    end if;
  end if;

  v_fingerprint := public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.general-sales-won-client-linkage.v1', p_opportunity_key,
    p_expected_version, p_resolution, p_client_key, v_new_client_name,
    p_create_separate_confirmed
  ));
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_operation_id::text, 0)
  );
  select opportunity.* into v_opportunity
  from public.general_sales_opportunities as opportunity
  where opportunity.organization_id = p_org_id
    and public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ) = p_opportunity_key
    and (v_actor.effective_role <> 'salesperson'
      or (not v_actor.is_managed
        and opportunity.owner_membership_id = v_actor.actor_membership_id)
      or (v_actor.is_managed
        and opportunity.owner_assignment_id = v_actor.assignment_id))
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  if v_actor.is_managed
    and v_opportunity.owner_assignment_id is not null
    and v_opportunity.owner_relationship_id = v_actor.relationship_id
    and v_opportunity.owner_provider_organization_id
      = v_actor.provider_organization_id
  then
    v_owner_key := public.general_sales_owner_key(
      v_actor.actor_user_id, v_opportunity.owner_assignment_id,
      v_opportunity.owner_relationship_id, true
    );
  elsif not v_actor.is_managed
    and v_opportunity.owner_membership_id is not null
  then
    v_owner_key := public.general_sales_owner_key(
      v_actor.actor_user_id, v_opportunity.owner_membership_id,
      p_org_id, false
    );
  else
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into v_owner
  from public.resolve_general_sales_owner(
    p_org_id, v_owner_key, v_actor.actor_user_id, v_actor.effective_role,
    v_actor.is_managed, v_actor.relationship_id, v_actor.assignment_id
  );

  select * into v_existing
  from public.general_sales_opportunity_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;
  if found then
    if v_existing.actor_user_id <> v_actor.actor_user_id
      or v_existing.opportunity_id <> v_opportunity.id
      or v_existing.operation_type <> 'win_client_linkage'
      or v_existing.request_fingerprint_sha256_checksum <> v_fingerprint
    then
      raise exception using
        errcode = '23505', message = 'GENERAL_SALES_WON_LINKAGE_OPERATION_CONFLICT';
    end if;
    return query select
      v_existing.result_snapshot->>'opportunity_key',
      (v_existing.result_snapshot->>'stage')::public.general_sales_opportunity_stage,
      (v_existing.result_snapshot->>'version')::bigint,
      true;
    return;
  end if;

  if v_opportunity.version <> p_expected_version then
    raise exception using
      errcode = '40001', message = 'GENERAL_SALES_WON_LINKAGE_STALE_VERSION';
  end if;
  if v_opportunity.stage <> 'decision' then
    raise exception using
      errcode = '55000', message = 'GENERAL_SALES_WON_LINKAGE_INVALID_TRANSITION';
  end if;

  if v_opportunity.source_managed_lead_id is not null then
    select lead.* into v_lead
    from public.managed_leads as lead
    where lead.organization_id = p_org_id
      and lead.id = v_opportunity.source_managed_lead_id
      and lead.stage::text = 'converted'
    for share;
    if not found then
      raise exception using
        errcode = '55000', message = 'GENERAL_SALES_WON_LINKAGE_LINEAGE_INVALID';
    end if;
    v_source_contact_safe := (
      v_actor.is_managed
      and v_lead.provider_organization_id = v_actor.provider_organization_id
      and v_lead.managed_relationship_id = v_actor.relationship_id
      and (v_actor.effective_role in ('administrator', 'sales_manager')
        or v_lead.assigned_assignment_id = v_actor.assignment_id)
    ) or (
      not v_actor.is_managed
      and v_actor.effective_role in ('owner', 'administrator')
    );
  end if;

  perform 1
  from public.general_sales_opportunity_service_interests as interest
  where interest.organization_id = p_org_id
    and interest.opportunity_id = v_opportunity.id
  for share;
  perform 1
  from public.general_sales_opportunity_service_interests as interest
  join public.service_definitions as service
    on service.organization_id = interest.organization_id
    and service.id = interest.service_definition_id
  where interest.organization_id = p_org_id
    and interest.opportunity_id = v_opportunity.id
  for share of service;
  select pg_catalog.count(*)::integer into v_service_count
  from public.general_sales_opportunity_service_interests as interest
  where interest.organization_id = p_org_id
    and interest.opportunity_id = v_opportunity.id;
  select pg_catalog.count(*)::integer,
    (pg_catalog.array_agg(interest.service_definition_id)
      filter (where interest.is_primary))[1],
    coalesce(pg_catalog.array_agg(
      interest.service_definition_id order by interest.is_primary desc,
      pg_catalog.lower(service.name), interest.service_definition_id
    ), array[]::uuid[]),
    coalesce(pg_catalog.array_agg(
      public.command_center_safe_label(service.name)
      order by interest.is_primary desc,
      pg_catalog.lower(service.name), interest.service_definition_id
    ), array[]::text[])
  into v_active_service_count, v_primary_service_id,
    v_service_ids, v_service_names
  from public.general_sales_opportunity_service_interests as interest
  join public.service_definitions as service
    on service.organization_id = interest.organization_id
    and service.id = interest.service_definition_id
    and service.status = 'active'
  where interest.organization_id = p_org_id
    and interest.opportunity_id = v_opportunity.id;
  if v_service_count <> v_active_service_count then
    raise exception using
      errcode = '55000', message = 'GENERAL_SALES_WON_LINKAGE_SERVICE_UNAVAILABLE';
  end if;

  if p_resolution = 'existing_client' then
    select client.* into v_client
    from public.clients as client
    where client.organization_id = p_org_id
      and client.status = 'active'
      and public.general_sales_client_key(
        v_actor.actor_user_id, client.id, p_org_id
      ) = p_client_key
    for share;
    if not found
      or (v_opportunity.client_id is not null
        and v_opportunity.client_id <> v_client.id)
    then
      raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
    end if;
  else
    if v_opportunity.client_id is not null then
      raise exception using
        errcode = '55000', message = 'GENERAL_SALES_WON_LINKAGE_ALREADY_LINKED';
    end if;
    select pg_catalog.count(*)::integer,
      pg_catalog.count(*) filter (where candidate.is_exact_name_match)::integer
    into v_candidate_count, v_exact_match_count
    from public.general_sales_won_client_candidates(
      p_org_id, v_opportunity.id, v_new_client_name, v_source_contact_safe
    ) as candidate;
    if (v_candidate_count > 0) is distinct from p_create_separate_confirmed then
      raise exception using
        errcode = '40001', message = 'GENERAL_SALES_WON_LINKAGE_DUPLICATE_REVIEW_STALE';
    end if;
    if v_exact_match_count > 0 then
      raise exception using
        errcode = '23505', message = 'GENERAL_SALES_WON_LINKAGE_CLIENT_NAME_CONFLICT';
    end if;

    select created.client_id into v_client.id
    from public.create_client(
      p_org_id, p_operation_id, v_new_client_name, null
    ) as created;
    select client.* into v_client
    from public.clients as client
    where client.organization_id = p_org_id and client.id = v_client.id
    for share;
    select operation.client_event_id into v_client_event_id
    from public.client_operations as operation
    where operation.organization_id = p_org_id
      and operation.operation_id = p_operation_id
      and operation.client_id = v_client.id
      and operation.operation_type = 'create_client';
    if v_client_event_id is null then
      raise exception using
        errcode = '55000', message = 'GENERAL_SALES_WON_LINKAGE_INVARIANT_FAILURE';
    end if;

    if v_source_contact_safe and v_opportunity.source_managed_lead_id is not null then
      v_contact_email := case
        when v_lead.contact_email is not null
          and pg_catalog.char_length(v_lead.contact_email) <= 254
        then public.canonical_client_contact_email(v_lead.contact_email)
      end;
      v_contact_phone := public.canonical_client_contact_phone(v_lead.contact_phone);
      perform 1
      from public.create_client_contact(
        p_org_id, v_client.id, p_operation_id,
        v_lead.contact_name, v_contact_email, v_contact_phone,
        array['primary']::text[]
      );
    end if;
  end if;

  perform pg_catalog.set_config('atlas.general_sales_mutation', 'allowed', true);
  perform pg_catalog.set_config(
    'atlas.general_sales_won_client_linkage', 'allowed', true
  );
  update public.general_sales_opportunities as opportunity
  set client_id = v_client.id,
      prospect_name = null,
      stage = 'won',
      next_action = null,
      next_action_due_at = null,
      version = opportunity.version + 1,
      updated_at = pg_catalog.transaction_timestamp()
  where opportunity.organization_id = p_org_id
    and opportunity.id = v_opportunity.id
  returning opportunity.* into v_opportunity;
  perform pg_catalog.set_config(
    'atlas.general_sales_won_client_linkage', '', true
  );
  perform pg_catalog.set_config('atlas.general_sales_mutation', '', true);

  insert into public.general_sales_opportunity_events(
    organization_id, opportunity_id, actor_user_id, actor_membership_id,
    actor_assignment_id, event_type, resulting_stage, resulting_owner_name,
    resulting_next_action, resulting_next_action_due_at, opportunity_version,
    resulting_owner_membership_id, resulting_owner_assignment_id,
    resulting_owner_relationship_id, resulting_owner_provider_organization_id,
    resulting_primary_service_definition_id,
    resulting_service_definition_ids, resulting_service_names,
    resulting_estimated_value_cents, resulting_currency,
    resulting_client_id, client_resolution, create_separate_confirmed
  ) values (
    p_org_id, v_opportunity.id, v_actor.actor_user_id,
    v_actor.actor_membership_id, v_actor.assignment_id,
    'won_client_linked', 'won', v_owner.owner_name,
    null, null, v_opportunity.version,
    v_owner.owner_membership_id, v_owner.owner_assignment_id,
    v_owner.owner_relationship_id, v_owner.owner_provider_organization_id,
    v_primary_service_id, v_service_ids, v_service_names,
    v_opportunity.estimated_value_cents, v_opportunity.currency,
    v_client.id, p_resolution, p_create_separate_confirmed
  ) returning id into v_opportunity_event_id;

  insert into public.general_sales_won_client_linkages(
    organization_id, opportunity_id, client_id, source_managed_lead_id,
    actor_user_id, actor_membership_id, actor_assignment_id,
    resolution, duplicate_candidate_count, create_separate_confirmed,
    client_created, client_event_id, opportunity_event_id
  ) values (
    p_org_id, v_opportunity.id, v_client.id,
    v_opportunity.source_managed_lead_id,
    v_actor.actor_user_id, v_actor.actor_membership_id, v_actor.assignment_id,
    p_resolution, v_candidate_count, p_create_separate_confirmed,
    p_resolution = 'new_client', v_client_event_id, v_opportunity_event_id
  );
  v_snapshot := pg_catalog.jsonb_build_object(
    'opportunity_key', p_opportunity_key,
    'stage', v_opportunity.stage,
    'version', v_opportunity.version,
    'client_id', v_client.id,
    'resolution', p_resolution
  );
  insert into public.general_sales_opportunity_operations(
    organization_id, operation_id, opportunity_id, actor_user_id,
    operation_type, request_fingerprint_sha256_checksum,
    event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, v_opportunity.id, v_actor.actor_user_id,
    'win_client_linkage', v_fingerprint, v_opportunity_event_id, v_snapshot
  );
  if v_actor.is_managed then
    insert into public.managed_service_events(
      event_kind, actor_user_id, provider_organization_id,
      client_organization_id, relationship_id, assignment_id, scope, action
    ) values (
      'delegated_mutation', v_actor.actor_user_id,
      v_actor.provider_organization_id, p_org_id, v_actor.relationship_id,
      v_actor.assignment_id, 'sales', 'win_general_sales_opportunity'
    );
  end if;
  return query select p_opportunity_key, v_opportunity.stage,
    v_opportunity.version, false;
end
$$;

alter function public.reject_general_sales_won_linkage_mutation() owner to postgres;
alter function public.general_sales_won_client_candidates(
  uuid, uuid, text, boolean
) owner to postgres;
alter function public.get_general_sales_won_client_review(
  uuid, text, integer
) owner to postgres;
alter function public.win_general_sales_opportunity(
  uuid, text, uuid, bigint, text, text, text, boolean
) owner to postgres;

revoke all on function
  public.reject_general_sales_won_linkage_mutation(),
  public.general_sales_won_client_candidates(uuid, uuid, text, boolean)
from public, anon, authenticated, service_role;
revoke all on function
  public.get_general_sales_won_client_review(uuid, text, integer),
  public.win_general_sales_opportunity(
    uuid, text, uuid, bigint, text, text, text, boolean
  )
from public, anon, service_role;
grant execute on function
  public.get_general_sales_won_client_review(uuid, text, integer),
  public.win_general_sales_opportunity(
    uuid, text, uuid, bigint, text, text, text, boolean
  )
to authenticated;

comment on table public.general_sales_won_client_linkages is
  'Immutable exact Opportunity-to-Client lineage for the explicit atomic Won decision.';
comment on function public.get_general_sales_won_client_review(uuid, text, integer) is
  'Returns bounded authorized exact duplicate warnings and current Client linkage using actor-bound keys.';
comment on function public.win_general_sales_opportunity(
  uuid, text, uuid, bigint, text, text, text, boolean
) is
  'Atomically resolves one explicit existing/new Client choice and transitions one Decision Opportunity to Won.';

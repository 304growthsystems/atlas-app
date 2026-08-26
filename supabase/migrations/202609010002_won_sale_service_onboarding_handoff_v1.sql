-- Guided Won-Sale Service Onboarding Handoff V1 records explicit sold-Service
-- evidence before reusing the existing atomic Service Delivery Playbook launch.

-- Internal Playbook Request lineage must pass the same sensitive-text guard as
-- user-authored Request fields. Chunk only those digests so a random numeric run
-- cannot be mistaken for payment-card data; all operation fingerprints stay the
-- original 64-character hexadecimal digest.
create or replace function public.service_delivery_playbook_fingerprint(
  p_request jsonb
)
returns text language sql immutable security definer set search_path = '' as $$
  with fingerprint as (
    select pg_catalog.encode(extensions.digest(
      pg_catalog.convert_to(p_request::text, 'UTF8'), 'sha256'
    ), 'hex') as value
  )
  select case when p_request->>0 = 'atlas.playbook-request.v1' then
    pg_catalog.concat_ws('x',
      pg_catalog.substr(value, 1, 8),
      pg_catalog.substr(value, 9, 8),
      pg_catalog.substr(value, 17, 8),
      pg_catalog.substr(value, 25, 8),
      pg_catalog.substr(value, 33, 8),
      pg_catalog.substr(value, 41, 8),
      pg_catalog.substr(value, 49, 8),
      pg_catalog.substr(value, 57, 8)
    )
  else value end
  from fingerprint
$$;

create type public.won_sale_onboarding_outcome as enum (
  'no_onboarding', 'services_confirmed'
);

alter table public.general_sales_won_client_linkages
  add constraint general_sales_won_linkages_handoff_lineage_key unique (
    organization_id, id, opportunity_id, client_id
  );

alter table public.service_delivery_playbook_applications
  add constraint service_delivery_applications_handoff_lineage_key unique (
    organization_id, id, playbook_version_id, client_service_id
  );

alter table public.service_delivery_playbooks
  add constraint service_delivery_playbooks_handoff_lineage_key unique (
    organization_id, id, service_definition_id
  );

alter table public.service_delivery_playbook_versions
  add constraint service_delivery_versions_handoff_lineage_key unique (
    organization_id, id, playbook_id
  );

alter table public.client_services
  add constraint client_services_won_handoff_lineage_key unique (
    organization_id, id, client_id, service_definition_id
  );

create table public.won_sale_onboarding_decisions (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  opportunity_id uuid not null,
  won_client_linkage_id uuid not null,
  client_id uuid not null,
  outcome public.won_sale_onboarding_outcome not null,
  sold_service_count integer not null check (sold_service_count between 0 and 50),
  won_opportunity_version bigint not null check (won_opportunity_version > 0),
  actor_user_id uuid not null references auth.users(id),
  actor_membership_id uuid not null,
  actor_assignment_id uuid,
  actor_relationship_id uuid,
  actor_provider_organization_id uuid,
  recorded_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint won_sale_decisions_org_id_key unique (organization_id, id),
  constraint won_sale_decisions_opportunity_key unique (
    organization_id, opportunity_id
  ),
  constraint won_sale_decisions_won_lineage_fk foreign key (
    organization_id, won_client_linkage_id, opportunity_id, client_id
  ) references public.general_sales_won_client_linkages(
    organization_id, id, opportunity_id, client_id
  ),
  constraint won_sale_decisions_actor_membership_fk foreign key (
    organization_id, actor_membership_id
  ) references public.organization_memberships(organization_id, id),
  constraint won_sale_decisions_assignment_fk foreign key (
    actor_assignment_id, actor_relationship_id,
    actor_provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments(
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint won_sale_decisions_actor_lineage_check check (
    (actor_assignment_id is null and actor_relationship_id is null
      and actor_provider_organization_id is null)
    or (actor_assignment_id is not null and actor_relationship_id is not null
      and actor_provider_organization_id is not null)
  ),
  constraint won_sale_decisions_outcome_count_check check (
    (outcome = 'no_onboarding' and sold_service_count = 0)
    or (outcome = 'services_confirmed' and sold_service_count > 0)
  )
);

create table public.won_sale_onboarding_decision_services (
  organization_id uuid not null,
  decision_id uuid not null,
  opportunity_id uuid not null,
  client_id uuid not null,
  service_definition_id uuid not null,
  service_code_snapshot text not null,
  service_name_snapshot text not null,
  was_suggested boolean not null,
  confirmed_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint won_sale_decision_services_pkey primary key (
    organization_id, decision_id, service_definition_id
  ),
  constraint won_sale_decision_services_lineage_key unique (
    organization_id, decision_id, service_definition_id,
    opportunity_id, client_id
  ),
  constraint won_sale_decision_services_opportunity_key unique (
    organization_id, opportunity_id, service_definition_id
  ),
  constraint won_sale_decision_services_decision_fk foreign key (
    organization_id, decision_id
  ) references public.won_sale_onboarding_decisions(organization_id, id),
  constraint won_sale_decision_services_opportunity_fk foreign key (
    organization_id, opportunity_id
  ) references public.general_sales_opportunities(organization_id, id),
  constraint won_sale_decision_services_client_fk foreign key (
    organization_id, client_id
  ) references public.clients(organization_id, id),
  constraint won_sale_decision_services_definition_fk foreign key (
    organization_id, service_definition_id
  ) references public.service_definitions(organization_id, id),
  constraint won_sale_decision_services_code_check check (
    service_code_snapshot ~ '^[a-z][a-z0-9_]{0,39}$'
  ),
  constraint won_sale_decision_services_name_check check (
    service_name_snapshot = pg_catalog.btrim(
      pg_catalog.normalize(service_name_snapshot, 'NFKC')
    )
    and pg_catalog.char_length(service_name_snapshot) between 1 and 160
    and service_name_snapshot !~ '[<>[:cntrl:]]'
  )
);

create table public.won_sale_service_handoffs (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  opportunity_id uuid not null,
  decision_id uuid not null,
  service_definition_id uuid not null,
  client_id uuid not null,
  playbook_id uuid not null,
  playbook_version_id uuid not null,
  playbook_application_id uuid not null,
  client_service_id uuid not null,
  primary_owner_membership_id uuid not null,
  first_due_on date not null,
  completed_by_user_id uuid not null references auth.users(id),
  completed_by_membership_id uuid not null,
  completed_by_assignment_id uuid,
  completed_by_relationship_id uuid,
  completed_by_provider_organization_id uuid,
  completed_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint won_sale_handoffs_org_id_key unique (organization_id, id),
  constraint won_sale_handoffs_event_lineage_key unique (
    organization_id, id, opportunity_id, decision_id, service_definition_id
  ),
  constraint won_sale_handoffs_opportunity_service_key unique (
    organization_id, opportunity_id, service_definition_id
  ),
  constraint won_sale_handoffs_application_key unique (
    organization_id, playbook_application_id
  ),
  constraint won_sale_handoffs_decision_service_fk foreign key (
    organization_id, decision_id, service_definition_id,
    opportunity_id, client_id
  ) references public.won_sale_onboarding_decision_services(
    organization_id, decision_id, service_definition_id,
    opportunity_id, client_id
  ),
  constraint won_sale_handoffs_opportunity_fk foreign key (
    organization_id, opportunity_id
  ) references public.general_sales_opportunities(organization_id, id),
  constraint won_sale_handoffs_client_fk foreign key (
    organization_id, client_id
  ) references public.clients(organization_id, id),
  constraint won_sale_handoffs_application_fk foreign key (
    organization_id, playbook_application_id,
    playbook_version_id, client_service_id
  ) references public.service_delivery_playbook_applications(
    organization_id, id, playbook_version_id, client_service_id
  ),
  constraint won_sale_handoffs_playbook_fk foreign key (
    organization_id, playbook_id, service_definition_id
  ) references public.service_delivery_playbooks(
    organization_id, id, service_definition_id
  ),
  constraint won_sale_handoffs_playbook_version_fk foreign key (
    organization_id, playbook_version_id, playbook_id
  ) references public.service_delivery_playbook_versions(
    organization_id, id, playbook_id
  ),
  constraint won_sale_handoffs_client_service_fk foreign key (
    organization_id, client_service_id, client_id, service_definition_id
  ) references public.client_services(
    organization_id, id, client_id, service_definition_id
  ),
  constraint won_sale_handoffs_owner_fk foreign key (
    organization_id, primary_owner_membership_id
  ) references public.organization_memberships(organization_id, id),
  constraint won_sale_handoffs_actor_membership_fk foreign key (
    organization_id, completed_by_membership_id
  ) references public.organization_memberships(organization_id, id),
  constraint won_sale_handoffs_assignment_fk foreign key (
    completed_by_assignment_id, completed_by_relationship_id,
    completed_by_provider_organization_id, organization_id
  ) references public.managed_service_operator_assignments(
    id, relationship_id, provider_organization_id, client_organization_id
  ),
  constraint won_sale_handoffs_actor_lineage_check check (
    (completed_by_assignment_id is null
      and completed_by_relationship_id is null
      and completed_by_provider_organization_id is null)
    or (completed_by_assignment_id is not null
      and completed_by_relationship_id is not null
      and completed_by_provider_organization_id is not null)
  )
);

create table public.won_sale_onboarding_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  opportunity_id uuid not null,
  decision_id uuid not null,
  handoff_id uuid,
  service_definition_id uuid,
  actor_user_id uuid not null references auth.users(id),
  actor_membership_id uuid not null,
  actor_assignment_id uuid,
  event_type text not null check (
    event_type in ('decision_recorded', 'service_handoff_completed')
  ),
  occurred_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint won_sale_onboarding_events_org_id_key unique (
    organization_id, opportunity_id, id
  ),
  constraint won_sale_onboarding_events_decision_fk foreign key (
    organization_id, decision_id
  ) references public.won_sale_onboarding_decisions(organization_id, id),
  constraint won_sale_onboarding_events_handoff_fk foreign key (
    organization_id, handoff_id, opportunity_id,
    decision_id, service_definition_id
  ) references public.won_sale_service_handoffs(
    organization_id, id, opportunity_id,
    decision_id, service_definition_id
  ),
  constraint won_sale_onboarding_events_actor_fk foreign key (
    organization_id, actor_membership_id
  ) references public.organization_memberships(organization_id, id),
  constraint won_sale_onboarding_events_shape_check check (
    (event_type = 'decision_recorded'
      and handoff_id is null and service_definition_id is null)
    or (event_type = 'service_handoff_completed'
      and handoff_id is not null and service_definition_id is not null)
  )
);

create table public.won_sale_onboarding_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  actor_user_id uuid not null references auth.users(id),
  opportunity_id uuid not null,
  operation_type text not null check (
    operation_type in ('record_decision', 'complete_handoff')
  ),
  request_fingerprint_sha256_checksum text not null check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  event_id uuid not null,
  result_snapshot jsonb not null check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  ),
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint won_sale_onboarding_operations_pkey primary key (
    organization_id, operation_id
  ),
  constraint won_sale_onboarding_operations_opportunity_fk foreign key (
    organization_id, opportunity_id
  ) references public.general_sales_opportunities(organization_id, id),
  constraint won_sale_onboarding_operations_event_fk foreign key (
    organization_id, opportunity_id, event_id
  ) references public.won_sale_onboarding_events(
    organization_id, opportunity_id, id
  ),
  constraint won_sale_onboarding_operations_event_key unique (event_id)
);

alter table public.won_sale_onboarding_decisions owner to postgres;
alter table public.won_sale_onboarding_decision_services owner to postgres;
alter table public.won_sale_service_handoffs owner to postgres;
alter table public.won_sale_onboarding_events owner to postgres;
alter table public.won_sale_onboarding_operations owner to postgres;

alter table public.won_sale_onboarding_decisions enable row level security;
alter table public.won_sale_onboarding_decision_services enable row level security;
alter table public.won_sale_service_handoffs enable row level security;
alter table public.won_sale_onboarding_events enable row level security;
alter table public.won_sale_onboarding_operations enable row level security;

revoke all on table public.won_sale_onboarding_decisions,
  public.won_sale_onboarding_decision_services,
  public.won_sale_service_handoffs,
  public.won_sale_onboarding_events,
  public.won_sale_onboarding_operations
from public, anon, authenticated, service_role;

create function public.reject_won_sale_onboarding_evidence_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  raise exception using
    errcode = '55000', message = 'WON_SALE_ONBOARDING_EVIDENCE_IMMUTABLE';
end
$$;

create function public.validate_won_sale_onboarding_service_count()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_decision_id uuid; v_org_id uuid; v_expected integer; v_actual integer;
begin
  v_decision_id := coalesce(
    (pg_catalog.to_jsonb(new)->>'decision_id')::uuid,
    (pg_catalog.to_jsonb(new)->>'id')::uuid
  );
  v_org_id := new.organization_id;
  select decision.sold_service_count into v_expected
  from public.won_sale_onboarding_decisions decision
  where decision.organization_id = v_org_id and decision.id = v_decision_id;
  select pg_catalog.count(*)::integer into v_actual
  from public.won_sale_onboarding_decision_services selected
  where selected.organization_id = v_org_id
    and selected.decision_id = v_decision_id;
  if v_expected is null or v_actual <> v_expected then
    raise exception using
      errcode = '23514', message = 'WON_SALE_ONBOARDING_SERVICE_COUNT_INVALID';
  end if;
  return new;
end
$$;

create trigger won_sale_decisions_reject_mutation
before update or delete on public.won_sale_onboarding_decisions
for each row execute function public.reject_won_sale_onboarding_evidence_mutation();
create trigger won_sale_decision_services_reject_mutation
before update or delete on public.won_sale_onboarding_decision_services
for each row execute function public.reject_won_sale_onboarding_evidence_mutation();
create trigger won_sale_handoffs_reject_mutation
before update or delete on public.won_sale_service_handoffs
for each row execute function public.reject_won_sale_onboarding_evidence_mutation();
create trigger won_sale_events_reject_mutation
before update or delete on public.won_sale_onboarding_events
for each row execute function public.reject_won_sale_onboarding_evidence_mutation();
create trigger won_sale_operations_reject_mutation
before update or delete on public.won_sale_onboarding_operations
for each row execute function public.reject_won_sale_onboarding_evidence_mutation();

create constraint trigger won_sale_decisions_validate_service_count
after insert on public.won_sale_onboarding_decisions
deferrable initially deferred
for each row execute function public.validate_won_sale_onboarding_service_count();
create constraint trigger won_sale_decision_services_validate_count
after insert on public.won_sale_onboarding_decision_services
deferrable initially deferred
for each row execute function public.validate_won_sale_onboarding_service_count();

create function public.won_sale_onboarding_decision_key(uuid, uuid, uuid)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'won-sale-onboarding-decision', $1, $2, $3
  )
$$;

create function public.won_sale_service_handoff_key(uuid, uuid, uuid)
returns text language sql immutable security definer set search_path = '' as $$
  select public.managed_service_opaque_key(
    'won-sale-service-handoff', $1, $2, $3
  )
$$;

create function public.won_sale_onboarding_child_operation_id(uuid, text)
returns uuid language sql immutable security definer set search_path = '' as $$
  select (
    pg_catalog.substr(checksum,1,8) || '-' ||
    pg_catalog.substr(checksum,9,4) || '-4' ||
    pg_catalog.substr(checksum,14,3) || '-a' ||
    pg_catalog.substr(checksum,18,3) || '-' ||
    pg_catalog.substr(checksum,21,12)
  )::uuid
  from (
    select public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
      'atlas.won-sale-onboarding-child.v1', $1, $2
    )) as checksum
  ) as derived
$$;

create function public.won_sale_opportunity_is_visible(
  p_effective_role public.organization_role,
  p_is_managed boolean,
  p_actor_membership_id uuid,
  p_assignment_id uuid,
  p_owner_membership_id uuid,
  p_owner_assignment_id uuid
)
returns boolean language sql immutable security definer set search_path = '' as $$
  select p_effective_role <> 'salesperson'
    or (not p_is_managed and p_owner_membership_id = p_actor_membership_id)
    or (p_is_managed and p_owner_assignment_id = p_assignment_id)
$$;

create function public.claim_won_sale_onboarding_operation(
  p_org_id uuid, p_operation_id uuid, p_actor_user_id uuid,
  p_operation_type text, p_fingerprint text
)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_operation public.won_sale_onboarding_operations;
begin
  if p_operation_id is null then
    raise exception using
      errcode = '22023', message = 'WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'atlas_won_sale_onboarding_operation:' || p_org_id::text || ':' ||
      p_operation_id::text, 0
  ));
  select operation.* into v_operation
  from public.won_sale_onboarding_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;
  if found then
    if v_operation.actor_user_id is distinct from p_actor_user_id
      or v_operation.operation_type is distinct from p_operation_type
      or v_operation.request_fingerprint_sha256_checksum is distinct from p_fingerprint
    then
      raise exception using
        errcode = '23505', message = 'WON_SALE_ONBOARDING_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.won_sale_onboarding_decision_result(
  p_snapshot jsonb, p_replayed boolean
)
returns table(
  opportunity_key text, decision_key text,
  outcome public.won_sale_onboarding_outcome,
  sold_service_count integer, replayed boolean
)
language sql immutable security definer set search_path = '' as $$
  select p_snapshot->>'opportunity_key', p_snapshot->>'decision_key',
    (p_snapshot->>'outcome')::public.won_sale_onboarding_outcome,
    (p_snapshot->>'sold_service_count')::integer, p_replayed
$$;

create function public.won_sale_service_handoff_result(
  p_snapshot jsonb, p_replayed boolean
)
returns table(
  opportunity_key text, service_code text, handoff_key text,
  client_service_status text, obligation_count integer,
  request_count integer, replayed boolean
)
language sql immutable security definer set search_path = '' as $$
  select p_snapshot->>'opportunity_key', p_snapshot->>'service_code',
    p_snapshot->>'handoff_key', p_snapshot->>'client_service_status',
    (p_snapshot->>'obligation_count')::integer,
    (p_snapshot->>'request_count')::integer, p_replayed
$$;

create function public.record_won_sale_onboarding_decision(
  p_org_id uuid, p_opportunity_key text, p_operation_id uuid,
  p_expected_won_version bigint, p_outcome text,
  p_sold_service_keys text[] default array[]::text[]
)
returns table(
  opportunity_key text, decision_key text,
  outcome public.won_sale_onboarding_outcome,
  sold_service_count integer, replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_opportunity public.general_sales_opportunities;
  v_linkage public.general_sales_won_client_linkages;
  v_decision public.won_sale_onboarding_decisions;
  v_outcome public.won_sale_onboarding_outcome; v_fingerprint text;
  v_snapshot jsonb; v_event_id uuid; v_service record;
  v_requested_count integer; v_resolved_count integer;
begin
  if p_opportunity_key is null
    or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_expected_won_version is null
    or p_outcome not in ('no_onboarding', 'services_confirmed')
    or p_sold_service_keys is null
    or pg_catalog.cardinality(p_sold_service_keys) > 50
    or exists (select 1 from pg_catalog.unnest(p_sold_service_keys) key
      where key is null or key !~ '^msp1_[0-9a-f]{64}$')
    or (select pg_catalog.count(*) from pg_catalog.unnest(p_sold_service_keys))
      <> (select pg_catalog.count(distinct key)
          from pg_catalog.unnest(p_sold_service_keys) key)
    or (p_outcome = 'no_onboarding'
      and pg_catalog.cardinality(p_sold_service_keys) <> 0)
    or (p_outcome = 'services_confirmed'
      and pg_catalog.cardinality(p_sold_service_keys) = 0)
  then
    raise exception using
      errcode = '22023', message = 'WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  v_outcome := p_outcome::public.won_sale_onboarding_outcome;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  v_fingerprint := public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.won-sale-onboarding-decision.v1', p_opportunity_key,
    p_expected_won_version, v_outcome,
    (select coalesce(pg_catalog.jsonb_agg(key order by key), '[]'::jsonb)
     from pg_catalog.unnest(p_sold_service_keys) key)
  ));
  v_snapshot := public.claim_won_sale_onboarding_operation(
    p_org_id, p_operation_id, v_actor.actor_user_id,
    'record_decision', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.won_sale_onboarding_decision_result(v_snapshot, true);
    return;
  end if;

  select opportunity.* into v_opportunity
  from public.general_sales_opportunities opportunity
  where opportunity.organization_id = p_org_id
    and public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ) = p_opportunity_key
    and public.won_sale_opportunity_is_visible(
      v_actor.effective_role, v_actor.is_managed,
      v_actor.actor_membership_id, v_actor.assignment_id,
      opportunity.owner_membership_id, opportunity.owner_assignment_id
    )
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_opportunity.version <> p_expected_won_version then
    raise exception using
      errcode = '40001', message = 'WON_SALE_ONBOARDING_STALE_VERSION';
  end if;
  if v_opportunity.stage <> 'won' then
    raise exception using
      errcode = '55000', message = 'WON_SALE_ONBOARDING_REQUIRES_WON';
  end if;
  select linkage.* into v_linkage
  from public.general_sales_won_client_linkages linkage
  where linkage.organization_id = p_org_id
    and linkage.opportunity_id = v_opportunity.id
    and linkage.client_id = v_opportunity.client_id
  for share;
  if not found then
    raise exception using
      errcode = '55000', message = 'WON_SALE_ONBOARDING_LINEAGE_INVALID';
  end if;
  if exists (select 1 from public.won_sale_onboarding_decisions decision
    where decision.organization_id = p_org_id
      and decision.opportunity_id = v_opportunity.id)
  then
    raise exception using
      errcode = '55000', message = 'WON_SALE_ONBOARDING_ALREADY_DECIDED';
  end if;

  v_requested_count := pg_catalog.cardinality(p_sold_service_keys);
  perform 1
  from public.service_definitions service
  where service.organization_id = p_org_id and service.status = 'active'
    and public.general_sales_service_key(
      v_actor.actor_user_id, service.id, p_org_id
    ) = any(p_sold_service_keys)
  for share;
  select pg_catalog.count(*)::integer into v_resolved_count
  from public.service_definitions service
  where service.organization_id = p_org_id and service.status = 'active'
    and public.general_sales_service_key(
      v_actor.actor_user_id, service.id, p_org_id
    ) = any(p_sold_service_keys);
  if v_resolved_count <> v_requested_count then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  insert into public.won_sale_onboarding_decisions(
    organization_id, opportunity_id, won_client_linkage_id, client_id,
    outcome, sold_service_count, won_opportunity_version,
    actor_user_id, actor_membership_id,
    actor_assignment_id, actor_relationship_id,
    actor_provider_organization_id
  ) values (
    p_org_id, v_opportunity.id, v_linkage.id, v_linkage.client_id,
    v_outcome, v_requested_count, v_opportunity.version, v_actor.actor_user_id,
    v_actor.actor_membership_id, v_actor.assignment_id,
    v_actor.relationship_id, v_actor.provider_organization_id
  ) returning * into v_decision;

  for v_service in
    select service.*
    from public.service_definitions service
    where service.organization_id = p_org_id and service.status = 'active'
      and public.general_sales_service_key(
        v_actor.actor_user_id, service.id, p_org_id
      ) = any(p_sold_service_keys)
    order by service.code
    for share
  loop
    insert into public.won_sale_onboarding_decision_services(
      organization_id, decision_id, opportunity_id, client_id,
      service_definition_id, service_code_snapshot,
      service_name_snapshot, was_suggested
    ) values (
      p_org_id, v_decision.id, v_opportunity.id, v_linkage.client_id,
      v_service.id, v_service.code,
      public.command_center_safe_label(v_service.name),
      exists (select 1
        from public.general_sales_opportunity_service_interests interest
        where interest.organization_id = p_org_id
          and interest.opportunity_id = v_opportunity.id
          and interest.service_definition_id = v_service.id)
    );
  end loop;

  insert into public.won_sale_onboarding_events(
    organization_id, opportunity_id, decision_id,
    actor_user_id, actor_membership_id, actor_assignment_id, event_type
  ) values (
    p_org_id, v_opportunity.id, v_decision.id,
    v_actor.actor_user_id, v_actor.actor_membership_id,
    v_actor.assignment_id, 'decision_recorded'
  ) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object(
    'opportunity_key', p_opportunity_key,
    'decision_key', public.won_sale_onboarding_decision_key(
      v_actor.actor_user_id, v_decision.id, p_org_id
    ),
    'outcome', v_outcome,
    'sold_service_count', v_requested_count
  );
  insert into public.won_sale_onboarding_operations(
    organization_id, operation_id, actor_user_id, opportunity_id,
    operation_type, request_fingerprint_sha256_checksum,
    event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, v_actor.actor_user_id, v_opportunity.id,
    'record_decision', v_fingerprint, v_event_id, v_snapshot
  );
  if v_actor.is_managed then
    insert into public.managed_service_events(
      event_kind, actor_user_id, provider_organization_id,
      client_organization_id, relationship_id, assignment_id, scope, action
    ) values (
      'delegated_mutation', v_actor.actor_user_id,
      v_actor.provider_organization_id, p_org_id,
      v_actor.relationship_id, v_actor.assignment_id,
      'sales', 'record_won_sale_onboarding_decision'
    );
  end if;
  return query select *
  from public.won_sale_onboarding_decision_result(v_snapshot, false);
end
$$;

create function public.get_won_sale_onboarding_status(
  p_org_id uuid, p_opportunity_key text
)
returns table(
  opportunity_key text, opportunity_title text, client_name text,
  won_version bigint, decision_key text,
  decision_outcome public.won_sale_onboarding_outcome,
  decision_recorded_at timestamptz, service_options jsonb,
  handoff_count integer, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor record; v_opportunity public.general_sales_opportunities;
  v_decision public.won_sale_onboarding_decisions;
begin
  if p_opportunity_key is null
    or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$' then
    raise exception using
      errcode = '22023', message = 'WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  select opportunity.* into v_opportunity
  from public.general_sales_opportunities opportunity
  where opportunity.organization_id = p_org_id
    and opportunity.stage = 'won'
    and public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ) = p_opportunity_key
    and public.won_sale_opportunity_is_visible(
      v_actor.effective_role, v_actor.is_managed,
      v_actor.actor_membership_id, v_actor.assignment_id,
      opportunity.owner_membership_id, opportunity.owner_assignment_id
    );
  if not found or not exists (
    select 1 from public.general_sales_won_client_linkages linkage
    where linkage.organization_id = p_org_id
      and linkage.opportunity_id = v_opportunity.id
      and linkage.client_id = v_opportunity.client_id
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select decision.* into v_decision
  from public.won_sale_onboarding_decisions decision
  where decision.organization_id = p_org_id
    and decision.opportunity_id = v_opportunity.id;
  return query
  select p_opportunity_key,
    public.command_center_safe_label(v_opportunity.title),
    public.command_center_safe_label(client.name), v_opportunity.version,
    case when v_decision.id is null then null
      else public.won_sale_onboarding_decision_key(
        v_actor.actor_user_id, v_decision.id, p_org_id
      ) end,
    v_decision.outcome, v_decision.recorded_at,
    coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'service_key', public.general_sales_service_key(
        v_actor.actor_user_id, service.id, p_org_id
      ),
      'service_code', service.code,
      'service_name', public.command_center_safe_label(service.name),
      'was_suggested', exists (select 1
        from public.general_sales_opportunity_service_interests interest
        where interest.organization_id = p_org_id
          and interest.opportunity_id = v_opportunity.id
          and interest.service_definition_id = service.id),
      'is_confirmed_sold', exists (select 1
        from public.won_sale_onboarding_decision_services selected
        where selected.organization_id = p_org_id
          and selected.decision_id = v_decision.id
          and selected.service_definition_id = service.id),
      'handoff_completed', exists (select 1
        from public.won_sale_service_handoffs handoff
        where handoff.organization_id = p_org_id
          and handoff.opportunity_id = v_opportunity.id
          and handoff.service_definition_id = service.id)
    ) order by pg_catalog.lower(service.name) collate "C", service.code)
    from public.service_definitions service
    where service.organization_id = p_org_id and service.status = 'active'),
    '[]'::jsonb),
    (select pg_catalog.count(*)::integer
      from public.won_sale_service_handoffs handoff
      where handoff.organization_id = p_org_id
        and handoff.opportunity_id = v_opportunity.id), true
  from public.clients client
  where client.organization_id = p_org_id
    and client.id = v_opportunity.client_id and client.status = 'active';
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
end
$$;

create function public.get_won_sale_service_handoff_options(
  p_org_id uuid, p_opportunity_key text, p_service_key text,
  p_limit integer default 100
)
returns table(
  service_code text, service_name text, playbook_key text,
  playbook_version integer, playbook_revision bigint,
  playbook_name text, eligible_owners jsonb, blocker_code text
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_sales record; v_delivery record;
  v_opportunity public.general_sales_opportunities;
  v_selected public.won_sale_onboarding_decision_services;
  v_version public.service_delivery_playbook_versions;
begin
  if p_opportunity_key is null or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_service_key is null or p_service_key !~ '^msp1_[0-9a-f]{64}$'
    or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_sales from public.resolve_general_sales_actor_context(p_org_id);
  select * into v_delivery from public.resolve_client_service_actor_context(p_org_id);
  if v_delivery.actor_user_id <> v_sales.actor_user_id
    or v_delivery.actor_membership_id <> v_sales.actor_membership_id
    or v_delivery.actor_role not in ('owner', 'administrator')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select opportunity.* into v_opportunity
  from public.general_sales_opportunities opportunity
  where opportunity.organization_id = p_org_id and opportunity.stage = 'won'
    and public.general_sales_opportunity_key(
      v_sales.actor_user_id, opportunity.id, p_org_id
    ) = p_opportunity_key
    and public.won_sale_opportunity_is_visible(
      v_sales.effective_role, v_sales.is_managed,
      v_sales.actor_membership_id, v_sales.assignment_id,
      opportunity.owner_membership_id, opportunity.owner_assignment_id
    );
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select selected.* into v_selected
  from public.won_sale_onboarding_decision_services selected
  join public.won_sale_onboarding_decisions decision
    on decision.organization_id = selected.organization_id
    and decision.id = selected.decision_id
    and decision.opportunity_id = selected.opportunity_id
    and decision.client_id = selected.client_id
  join public.service_definitions service
    on service.organization_id = selected.organization_id
    and service.id = selected.service_definition_id
    and service.status = 'active'
  where selected.organization_id = p_org_id
    and selected.opportunity_id = v_opportunity.id
    and selected.client_id = v_opportunity.client_id
    and decision.outcome = 'services_confirmed'
    and public.general_sales_service_key(
      v_sales.actor_user_id, service.id, p_org_id
    ) = p_service_key;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select version.* into v_version
  from public.service_delivery_playbook_versions version
  join public.service_delivery_playbooks playbook
    on playbook.organization_id = version.organization_id
    and playbook.id = version.playbook_id
    and playbook.service_definition_id = v_selected.service_definition_id
  where version.organization_id = p_org_id and version.state = 'active';
  return query select v_selected.service_code_snapshot,
    v_selected.service_name_snapshot,
    case when v_version.id is null then null
      else public.service_delivery_playbook_key(
        v_sales.actor_user_id, v_version.id, p_org_id
      ) end,
    v_version.version_number, v_version.revision,
    public.command_center_safe_label(v_version.name),
    case when v_version.id is null then '[]'::jsonb else
      coalesce((select pg_catalog.jsonb_agg(option.item order by option.display_name)
        from (select profile.display_name, pg_catalog.jsonb_build_object(
          'owner_key', public.service_delivery_playbook_owner_key(
            v_sales.actor_user_id, membership.id, p_org_id
          ),
          'display_name', public.command_center_safe_label(profile.display_name),
          'role', membership.role
        ) item
        from public.organization_memberships membership
        join public.profiles profile on profile.id = membership.user_id
          and profile.status = 'active'
        where membership.organization_id = p_org_id
          and membership.status = 'active'
          and membership.role in ('owner', 'administrator')
          and not exists (
            select 1 from (
              select template.responsible_role
              from public.service_delivery_playbook_obligation_templates template
              where template.organization_id = p_org_id
                and template.playbook_version_id = v_version.id
              union all
              select template.responsible_role
              from public.service_delivery_playbook_request_templates template
              where template.organization_id = p_org_id
                and template.playbook_version_id = v_version.id
            ) required where required.responsible_role <> membership.role
          )
        order by pg_catalog.lower(profile.display_name) collate "C", membership.id
        limit p_limit) option), '[]'::jsonb)
    end,
    case
      when exists (select 1 from public.won_sale_service_handoffs handoff
        where handoff.organization_id = p_org_id
          and handoff.opportunity_id = v_opportunity.id
          and handoff.service_definition_id = v_selected.service_definition_id)
        then 'handoff_complete'
      when exists (select 1 from public.client_services client_service
        where client_service.organization_id = p_org_id
          and client_service.client_id = v_opportunity.client_id
          and client_service.service_definition_id = v_selected.service_definition_id
          and client_service.status <> 'ended')
        then 'service_already_current'
      when v_version.id is null then 'active_playbook_required'
      else null
    end;
end
$$;

create function public.complete_won_sale_service_handoff(
  p_org_id uuid, p_opportunity_key text, p_service_key text,
  p_operation_id uuid, p_expected_won_version bigint,
  p_playbook_key text, p_expected_playbook_revision bigint,
  p_primary_owner_key text, p_first_due_on date
)
returns table(
  opportunity_key text, service_code text, handoff_key text,
  client_service_status text, obligation_count integer,
  request_count integer, replayed boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_sales record; v_delivery record;
  v_opportunity public.general_sales_opportunities;
  v_decision public.won_sale_onboarding_decisions;
  v_selected public.won_sale_onboarding_decision_services;
  v_version public.service_delivery_playbook_versions;
  v_application_result record;
  v_application public.service_delivery_playbook_applications;
  v_handoff public.won_sale_service_handoffs;
  v_child_operation_id uuid; v_fingerprint text; v_snapshot jsonb;
  v_event_id uuid;
begin
  if p_opportunity_key is null or p_opportunity_key !~ '^msp1_[0-9a-f]{64}$'
    or p_service_key is null or p_service_key !~ '^msp1_[0-9a-f]{64}$'
    or p_expected_won_version is null or p_playbook_key is null
    or p_expected_playbook_revision is null or p_primary_owner_key is null
    or p_first_due_on is null
  then
    raise exception using
      errcode = '22023', message = 'WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_sales from public.resolve_general_sales_actor_context(p_org_id);
  select * into v_delivery from public.resolve_client_service_actor_context(p_org_id);
  if v_delivery.actor_user_id <> v_sales.actor_user_id
    or v_delivery.actor_membership_id <> v_sales.actor_membership_id
    or v_delivery.actor_role not in ('owner', 'administrator')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  v_fingerprint := public.general_sales_fingerprint(pg_catalog.jsonb_build_array(
    'atlas.won-sale-service-handoff.v1', p_opportunity_key,
    p_service_key, p_expected_won_version, p_playbook_key,
    p_expected_playbook_revision, p_primary_owner_key, p_first_due_on
  ));
  v_snapshot := public.claim_won_sale_onboarding_operation(
    p_org_id, p_operation_id, v_sales.actor_user_id,
    'complete_handoff', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.won_sale_service_handoff_result(v_snapshot, true);
    return;
  end if;
  select opportunity.* into v_opportunity
  from public.general_sales_opportunities opportunity
  where opportunity.organization_id = p_org_id
    and public.general_sales_opportunity_key(
      v_sales.actor_user_id, opportunity.id, p_org_id
    ) = p_opportunity_key
    and public.won_sale_opportunity_is_visible(
      v_sales.effective_role, v_sales.is_managed,
      v_sales.actor_membership_id, v_sales.assignment_id,
      opportunity.owner_membership_id, opportunity.owner_assignment_id
    )
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_opportunity.version <> p_expected_won_version then
    raise exception using
      errcode = '40001', message = 'WON_SALE_ONBOARDING_STALE_VERSION';
  end if;
  if v_opportunity.stage <> 'won' then
    raise exception using
      errcode = '55000', message = 'WON_SALE_ONBOARDING_REQUIRES_WON';
  end if;
  select decision.* into v_decision
  from public.won_sale_onboarding_decisions decision
  where decision.organization_id = p_org_id
    and decision.opportunity_id = v_opportunity.id
    and decision.client_id = v_opportunity.client_id
    and decision.outcome = 'services_confirmed'
  for share;
  if not found then
    raise exception using
      errcode = '55000', message = 'WON_SALE_ONBOARDING_DECISION_REQUIRED';
  end if;
  select selected.* into v_selected
  from public.won_sale_onboarding_decision_services selected
  join public.service_definitions service
    on service.organization_id = selected.organization_id
    and service.id = selected.service_definition_id
    and service.status = 'active'
  where selected.organization_id = p_org_id
    and selected.decision_id = v_decision.id
    and selected.opportunity_id = v_opportunity.id
    and selected.client_id = v_opportunity.client_id
    and public.general_sales_service_key(
      v_sales.actor_user_id, service.id, p_org_id
    ) = p_service_key
  for share of selected, service;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if exists (select 1 from public.won_sale_service_handoffs handoff
    where handoff.organization_id = p_org_id
      and handoff.opportunity_id = v_opportunity.id
      and handoff.service_definition_id = v_selected.service_definition_id)
  then
    raise exception using
      errcode = '55000', message = 'WON_SALE_SERVICE_HANDOFF_ALREADY_COMPLETE';
  end if;
  select version.* into v_version
  from public.service_delivery_playbook_versions version
  join public.service_delivery_playbooks playbook
    on playbook.organization_id = version.organization_id
    and playbook.id = version.playbook_id
    and playbook.service_definition_id = v_selected.service_definition_id
  where version.organization_id = p_org_id and version.state = 'active'
    and public.service_delivery_playbook_key(
      v_sales.actor_user_id, version.id, p_org_id
    ) = p_playbook_key
  for update of version;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_version.revision <> p_expected_playbook_revision then
    raise exception using
      errcode = '40001', message = 'WON_SALE_PLAYBOOK_STALE_VERSION';
  end if;
  v_child_operation_id := public.won_sale_onboarding_child_operation_id(
    p_operation_id, 'playbook:apply'
  );
  select * into v_application_result
  from public.apply_service_delivery_playbook(
    p_org_id, v_selected.service_code_snapshot, p_playbook_key,
    p_expected_playbook_revision,
    public.service_delivery_playbook_client_key(
      v_sales.actor_user_id, v_opportunity.client_id, p_org_id
    ),
    p_primary_owner_key, p_first_due_on, v_child_operation_id
  );
  -- The accepted Playbook operation stores the application only through its
  -- actor-bound key; resolve exact child lineage by its immutable event.
  select application.* into v_application
  from public.service_delivery_playbook_operations operation
  join public.service_delivery_playbook_events event
    on event.organization_id = operation.organization_id
    and event.id = operation.event_id
    and event.playbook_version_id = operation.playbook_version_id
  join public.service_delivery_playbook_applications application
    on application.organization_id = event.organization_id
    and application.id = event.application_id
  where operation.organization_id = p_org_id
    and operation.operation_id = v_child_operation_id
    and operation.operation_type = 'apply_version';
  if not found
    or v_application.playbook_version_id <> v_version.id
    or v_application.client_service_id is null
  then
    raise exception using
      errcode = '55000', message = 'WON_SALE_ONBOARDING_LINEAGE_INVALID';
  end if;
  insert into public.won_sale_service_handoffs(
    organization_id, opportunity_id, decision_id,
    service_definition_id, client_id, playbook_id, playbook_version_id,
    playbook_application_id, client_service_id,
    primary_owner_membership_id, first_due_on,
    completed_by_user_id, completed_by_membership_id,
    completed_by_assignment_id, completed_by_relationship_id,
    completed_by_provider_organization_id
  ) values (
    p_org_id, v_opportunity.id, v_decision.id,
    v_selected.service_definition_id, v_opportunity.client_id,
    v_version.playbook_id, v_version.id,
    v_application.id, v_application.client_service_id,
    v_application.primary_owner_membership_id, v_application.first_due_on,
    v_sales.actor_user_id, v_sales.actor_membership_id,
    v_sales.assignment_id, v_sales.relationship_id,
    v_sales.provider_organization_id
  ) returning * into v_handoff;
  insert into public.won_sale_onboarding_events(
    organization_id, opportunity_id, decision_id, handoff_id,
    service_definition_id, actor_user_id, actor_membership_id,
    actor_assignment_id, event_type
  ) values (
    p_org_id, v_opportunity.id, v_decision.id, v_handoff.id,
    v_selected.service_definition_id, v_sales.actor_user_id,
    v_sales.actor_membership_id, v_sales.assignment_id,
    'service_handoff_completed'
  ) returning id into v_event_id;
  v_snapshot := pg_catalog.jsonb_build_object(
    'opportunity_key', p_opportunity_key,
    'service_code', v_selected.service_code_snapshot,
    'handoff_key', public.won_sale_service_handoff_key(
      v_sales.actor_user_id, v_handoff.id, p_org_id
    ),
    'client_service_status', v_application_result.client_service_status,
    'obligation_count', v_application_result.obligation_count,
    'request_count', v_application_result.request_count
  );
  insert into public.won_sale_onboarding_operations(
    organization_id, operation_id, actor_user_id, opportunity_id,
    operation_type, request_fingerprint_sha256_checksum,
    event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, v_sales.actor_user_id, v_opportunity.id,
    'complete_handoff', v_fingerprint, v_event_id, v_snapshot
  );
  if v_sales.is_managed then
    insert into public.managed_service_events(
      event_kind, actor_user_id, provider_organization_id,
      client_organization_id, relationship_id, assignment_id, scope, action
    ) values (
      'delegated_mutation', v_sales.actor_user_id,
      v_sales.provider_organization_id, p_org_id,
      v_sales.relationship_id, v_sales.assignment_id,
      'service_delivery', 'complete_won_sale_service_handoff'
    );
  end if;
  return query select *
  from public.won_sale_service_handoff_result(v_snapshot, false);
end
$$;

create function public.get_managed_won_sale_onboarding_portfolio(
  p_org_id uuid, p_limit integer default 100
)
returns table(
  opportunity_key text, opportunity_title text, client_name text,
  won_version bigint, decision_outcome public.won_sale_onboarding_outcome,
  sold_service_count integer, handoff_count integer,
  attention_code text, evaluated_count integer,
  is_truncated boolean, evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_actor record; v_count integer;
begin
  if p_limit not between 1 and 200 then
    raise exception using
      errcode = '22023', message = 'WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_actor from public.resolve_general_sales_actor_context(p_org_id);
  select pg_catalog.count(*)::integer into v_count
  from public.general_sales_opportunities opportunity
  join public.general_sales_won_client_linkages linkage
    on linkage.organization_id = opportunity.organization_id
    and linkage.opportunity_id = opportunity.id
    and linkage.client_id = opportunity.client_id
  left join public.won_sale_onboarding_decisions decision
    on decision.organization_id = opportunity.organization_id
    and decision.opportunity_id = opportunity.id
  where opportunity.organization_id = p_org_id and opportunity.stage = 'won'
    and public.won_sale_opportunity_is_visible(
      v_actor.effective_role, v_actor.is_managed,
      v_actor.actor_membership_id, v_actor.assignment_id,
      opportunity.owner_membership_id, opportunity.owner_assignment_id
    )
    and (decision.id is null or (decision.outcome = 'services_confirmed'
      and (select pg_catalog.count(*)
        from public.won_sale_onboarding_decision_services selected
        where selected.organization_id = p_org_id
          and selected.decision_id = decision.id)
      > (select pg_catalog.count(*)
        from public.won_sale_service_handoffs handoff
        where handoff.organization_id = p_org_id
          and handoff.decision_id = decision.id)));
  return query
  select public.general_sales_opportunity_key(
      v_actor.actor_user_id, opportunity.id, p_org_id
    ), public.command_center_safe_label(opportunity.title),
    public.command_center_safe_label(client.name), opportunity.version,
    decision.outcome,
    (select pg_catalog.count(*)::integer
      from public.won_sale_onboarding_decision_services selected
      where selected.organization_id = p_org_id
        and selected.decision_id = decision.id),
    (select pg_catalog.count(*)::integer
      from public.won_sale_service_handoffs handoff
      where handoff.organization_id = p_org_id
        and handoff.decision_id = decision.id),
    case when decision.id is null then 'decision_required'
      else 'service_handoff_required' end,
    v_count, v_count > p_limit, v_count <= p_limit
  from public.general_sales_opportunities opportunity
  join public.general_sales_won_client_linkages linkage
    on linkage.organization_id = opportunity.organization_id
    and linkage.opportunity_id = opportunity.id
    and linkage.client_id = opportunity.client_id
  join public.clients client on client.organization_id = opportunity.organization_id
    and client.id = opportunity.client_id and client.status = 'active'
  left join public.won_sale_onboarding_decisions decision
    on decision.organization_id = opportunity.organization_id
    and decision.opportunity_id = opportunity.id
  where opportunity.organization_id = p_org_id and opportunity.stage = 'won'
    and public.won_sale_opportunity_is_visible(
      v_actor.effective_role, v_actor.is_managed,
      v_actor.actor_membership_id, v_actor.assignment_id,
      opportunity.owner_membership_id, opportunity.owner_assignment_id
    )
    and (decision.id is null or (decision.outcome = 'services_confirmed'
      and (select pg_catalog.count(*)
        from public.won_sale_onboarding_decision_services selected
        where selected.organization_id = p_org_id
          and selected.decision_id = decision.id)
      > (select pg_catalog.count(*)
        from public.won_sale_service_handoffs handoff
        where handoff.organization_id = p_org_id
          and handoff.decision_id = decision.id)))
  order by linkage.created_at, opportunity.id limit p_limit;
  if not found then
    return query select null::text, null::text, null::text, null::bigint,
      null::public.won_sale_onboarding_outcome, 0, 0, null::text,
      v_count, false, true;
  end if;
end
$$;

create function public.get_client_sales_service_lineage(
  p_org_id uuid, p_client_key text, p_limit integer default 100
)
returns table(
  opportunity_key text, opportunity_title text, won_at timestamptz,
  decision_outcome public.won_sale_onboarding_outcome,
  service_code text, service_name text, was_suggested boolean,
  handoff_key text, handoff_completed_at timestamptz,
  evaluated_count integer, is_truncated boolean,
  evaluation_complete boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare v_sales record; v_delivery record; v_client public.clients; v_count integer;
begin
  if p_client_key is null or p_client_key !~ '^msp1_[0-9a-f]{64}$'
    or p_limit not between 1 and 200
  then
    raise exception using
      errcode = '22023', message = 'WON_SALE_ONBOARDING_INVALID_INPUT';
  end if;
  select * into v_sales from public.resolve_general_sales_actor_context(p_org_id);
  select * into v_delivery from public.resolve_client_service_actor_context(p_org_id);
  if v_delivery.actor_user_id <> v_sales.actor_user_id
    or v_delivery.actor_membership_id <> v_sales.actor_membership_id
    or v_delivery.actor_role not in ('owner', 'administrator')
  then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select client.* into v_client from public.clients client
  where client.organization_id = p_org_id and client.status = 'active'
    and public.service_delivery_playbook_client_key(
      v_sales.actor_user_id, client.id, p_org_id
    ) = p_client_key;
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select pg_catalog.count(*)::integer into v_count
  from public.general_sales_won_client_linkages linkage
  join public.general_sales_opportunities opportunity
    on opportunity.organization_id = linkage.organization_id
    and opportunity.id = linkage.opportunity_id
  left join public.won_sale_onboarding_decisions decision
    on decision.organization_id = linkage.organization_id
    and decision.opportunity_id = linkage.opportunity_id
  left join public.won_sale_onboarding_decision_services selected
    on selected.organization_id = decision.organization_id
    and selected.decision_id = decision.id
  where linkage.organization_id = p_org_id and linkage.client_id = v_client.id
    and public.won_sale_opportunity_is_visible(
      v_sales.effective_role, v_sales.is_managed,
      v_sales.actor_membership_id, v_sales.assignment_id,
      opportunity.owner_membership_id, opportunity.owner_assignment_id
    );
  return query select public.general_sales_opportunity_key(
      v_sales.actor_user_id, opportunity.id, p_org_id
    ), public.command_center_safe_label(opportunity.title), linkage.created_at,
    decision.outcome, selected.service_code_snapshot,
    selected.service_name_snapshot, selected.was_suggested,
    case when handoff.id is null then null
      else public.won_sale_service_handoff_key(
        v_sales.actor_user_id, handoff.id, p_org_id
      ) end,
    handoff.completed_at, v_count, v_count > p_limit, v_count <= p_limit
  from public.general_sales_won_client_linkages linkage
  join public.general_sales_opportunities opportunity
    on opportunity.organization_id = linkage.organization_id
    and opportunity.id = linkage.opportunity_id
  left join public.won_sale_onboarding_decisions decision
    on decision.organization_id = linkage.organization_id
    and decision.opportunity_id = linkage.opportunity_id
  left join public.won_sale_onboarding_decision_services selected
    on selected.organization_id = decision.organization_id
    and selected.decision_id = decision.id
  left join public.won_sale_service_handoffs handoff
    on handoff.organization_id = selected.organization_id
    and handoff.decision_id = selected.decision_id
    and handoff.service_definition_id = selected.service_definition_id
  where linkage.organization_id = p_org_id and linkage.client_id = v_client.id
    and public.won_sale_opportunity_is_visible(
      v_sales.effective_role, v_sales.is_managed,
      v_sales.actor_membership_id, v_sales.assignment_id,
      opportunity.owner_membership_id, opportunity.owner_assignment_id
    )
  order by linkage.created_at desc, opportunity.id, selected.service_code_snapshot
  limit p_limit;
end
$$;

alter function public.reject_won_sale_onboarding_evidence_mutation() owner to postgres;
alter function public.service_delivery_playbook_fingerprint(jsonb) owner to postgres;
alter function public.validate_won_sale_onboarding_service_count() owner to postgres;
alter function public.won_sale_onboarding_decision_key(uuid,uuid,uuid) owner to postgres;
alter function public.won_sale_service_handoff_key(uuid,uuid,uuid) owner to postgres;
alter function public.won_sale_onboarding_child_operation_id(uuid,text) owner to postgres;
alter function public.won_sale_opportunity_is_visible(
  public.organization_role,boolean,uuid,uuid,uuid,uuid
) owner to postgres;
alter function public.claim_won_sale_onboarding_operation(
  uuid,uuid,uuid,text,text
) owner to postgres;
alter function public.won_sale_onboarding_decision_result(jsonb,boolean) owner to postgres;
alter function public.won_sale_service_handoff_result(jsonb,boolean) owner to postgres;
alter function public.record_won_sale_onboarding_decision(
  uuid,text,uuid,bigint,text,text[]
) owner to postgres;
alter function public.get_won_sale_onboarding_status(uuid,text) owner to postgres;
alter function public.get_won_sale_service_handoff_options(
  uuid,text,text,integer
) owner to postgres;
alter function public.complete_won_sale_service_handoff(
  uuid,text,text,uuid,bigint,text,bigint,text,date
) owner to postgres;
alter function public.get_managed_won_sale_onboarding_portfolio(
  uuid,integer
) owner to postgres;
alter function public.get_client_sales_service_lineage(
  uuid,text,integer
) owner to postgres;

revoke all on function
  public.service_delivery_playbook_fingerprint(jsonb),
  public.reject_won_sale_onboarding_evidence_mutation(),
  public.validate_won_sale_onboarding_service_count(),
  public.won_sale_onboarding_decision_key(uuid,uuid,uuid),
  public.won_sale_service_handoff_key(uuid,uuid,uuid),
  public.won_sale_onboarding_child_operation_id(uuid,text),
  public.won_sale_opportunity_is_visible(
    public.organization_role,boolean,uuid,uuid,uuid,uuid
  ),
  public.claim_won_sale_onboarding_operation(uuid,uuid,uuid,text,text),
  public.won_sale_onboarding_decision_result(jsonb,boolean),
  public.won_sale_service_handoff_result(jsonb,boolean)
from public, anon, authenticated, service_role;

revoke all on function
  public.record_won_sale_onboarding_decision(
    uuid,text,uuid,bigint,text,text[]
  ),
  public.get_won_sale_onboarding_status(uuid,text),
  public.get_won_sale_service_handoff_options(uuid,text,text,integer),
  public.complete_won_sale_service_handoff(
    uuid,text,text,uuid,bigint,text,bigint,text,date
  ),
  public.get_managed_won_sale_onboarding_portfolio(uuid,integer),
  public.get_client_sales_service_lineage(uuid,text,integer)
from public, anon, service_role;

grant execute on function
  public.record_won_sale_onboarding_decision(
    uuid,text,uuid,bigint,text,text[]
  ),
  public.get_won_sale_onboarding_status(uuid,text),
  public.get_won_sale_service_handoff_options(uuid,text,text,integer),
  public.complete_won_sale_service_handoff(
    uuid,text,text,uuid,bigint,text,bigint,text,date
  ),
  public.get_managed_won_sale_onboarding_portfolio(uuid,integer),
  public.get_client_sales_service_lineage(uuid,text,integer)
to authenticated;

comment on table public.won_sale_onboarding_decisions is
  'Immutable one-time explicit post-Won onboarding decision; creates no operational Service state.';
comment on table public.won_sale_onboarding_decision_services is
  'Immutable explicitly sold Services; Opportunity interests are retained only as suggestion evidence.';
comment on table public.won_sale_service_handoffs is
  'Immutable exact Won Opportunity through Playbook application and Client Service lineage.';
comment on function public.complete_won_sale_service_handoff(
  uuid,text,text,uuid,bigint,text,bigint,text,date
) is 'Explicitly composes one selected sold Service with the existing atomic Playbook launch.';

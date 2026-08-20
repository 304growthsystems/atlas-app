-- Renewal Candidate V1 derives sales follow-up from immutable completed
-- Campaign history. Candidates remain derived; only a deliberate Opportunity
-- and its replay evidence are persisted.

alter table public.opportunities
  add column next_follow_up_on date,
  add column renewal_source_campaign_id uuid,
  add column renewal_source_placement_id uuid,
  add constraint opportunities_renewal_source_pair_check check (
    (renewal_source_campaign_id is null) = (renewal_source_placement_id is null)
  ),
  add constraint opportunities_renewal_source_campaign_fk
    foreign key (organization_id, renewal_source_campaign_id)
    references public.campaigns(organization_id, id),
  add constraint opportunities_renewal_source_placement_fk
    foreign key (organization_id, renewal_source_placement_id)
    references public.placements(organization_id, id);

create unique index opportunities_one_active_renewal_per_history_idx
  on public.opportunities(
    organization_id, renewal_source_campaign_id, advertiser_id
  )
  where renewal_source_campaign_id is not null
    and stage not in ('won', 'lost');

create index opportunities_renewal_follow_up_idx
  on public.opportunities(organization_id, next_follow_up_on, id)
  where renewal_source_campaign_id is not null
    and stage not in ('won', 'lost');

create function public.enforce_opportunity_renewal_lineage()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (
    new.renewal_source_campaign_id is distinct from old.renewal_source_campaign_id
    or new.renewal_source_placement_id is distinct from old.renewal_source_placement_id
  ) then
    raise exception using errcode = '55000', message = 'RENEWAL_LINEAGE_IMMUTABLE';
  end if;
  if new.renewal_source_placement_id is not null and not exists (
    select 1
    from public.placements as placement
    where placement.organization_id = new.organization_id
      and placement.id = new.renewal_source_placement_id
      and placement.campaign_id = new.renewal_source_campaign_id
      and placement.advertiser_id = new.advertiser_id
      and placement.status = 'completed'
  ) then
    raise exception using errcode = '55000', message = 'RENEWAL_LINEAGE_INVALID';
  end if;
  return new;
end
$$;

alter function public.enforce_opportunity_renewal_lineage() owner to postgres;
revoke all on function public.enforce_opportunity_renewal_lineage()
  from public, anon, authenticated, service_role;
create trigger opportunities_enforce_renewal_lineage
before insert or update on public.opportunities
for each row execute function public.enforce_opportunity_renewal_lineage();

create table public.renewal_opportunity_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  opportunity_id uuid not null,
  actor_membership_id uuid not null,
  candidate_key text not null,
  next_follow_up_on date not null,
  request_fingerprint_sha256_checksum text not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint renewal_opportunity_operations_pk
    primary key (organization_id, operation_id),
  constraint renewal_opportunity_operations_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint renewal_opportunity_operations_opportunity_fk
    foreign key (organization_id, opportunity_id)
    references public.opportunities(organization_id, id),
  constraint renewal_opportunity_operations_membership_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint renewal_opportunity_operations_opportunity_key
    unique (organization_id, opportunity_id),
  constraint renewal_opportunity_operations_candidate_check
    check (candidate_key ~ '^ccn1_[0-9a-f]{64}$'),
  constraint renewal_opportunity_operations_fingerprint_check
    check (request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$')
);

alter table public.renewal_opportunity_operations owner to postgres;
alter table public.renewal_opportunity_operations enable row level security;
revoke all on public.renewal_opportunity_operations
  from public, anon, authenticated, service_role;

create function public.reject_renewal_operation_mutation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  raise exception using errcode = '55000', message = 'RENEWAL_OPERATION_IMMUTABLE';
end
$$;

alter function public.reject_renewal_operation_mutation() owner to postgres;
revoke all on function public.reject_renewal_operation_mutation()
  from public, anon, authenticated, service_role;
create trigger renewal_opportunity_operations_reject_mutation
before update or delete on public.renewal_opportunity_operations
for each row execute function public.reject_renewal_operation_mutation();

create function public.get_campaign_renewal_candidates(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  candidate_key text,
  advertiser_name text,
  source_campaign_name text,
  completed_at timestamptz,
  suggested_owner_name text,
  queue_scope text,
  has_outstanding_receivable boolean,
  can_create boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_actor record;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'RENEWAL_CANDIDATE_INVALID';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator','sales_manager','salesperson') then
    return;
  end if;

  return query
  with ranked as (
    select
      placement.id as placement_id,
      placement.campaign_id,
      placement.advertiser_id,
      placement.assigned_membership_id,
      campaign.updated_at as completed_at,
      row_number() over (
        partition by placement.campaign_id, placement.advertiser_id
        order by placement.created_at, placement.id
      ) as candidate_rank
    from public.placements as placement
    join public.campaigns as campaign
      on campaign.organization_id = placement.organization_id
      and campaign.id = placement.campaign_id
      and campaign.status = 'completed'
    join public.advertisers as advertiser
      on advertiser.organization_id = placement.organization_id
      and advertiser.id = placement.advertiser_id
      and advertiser.status = 'active'
    where placement.organization_id = p_org_id
      and placement.status = 'completed'
  ), candidates as (
    select ranked.*
    from ranked
    where ranked.candidate_rank = 1
      and (
        v_actor.actor_role <> 'salesperson'
        or ranked.assigned_membership_id = v_actor.actor_membership_id
      )
      and not exists (
        select 1
        from public.opportunities as opportunity
        where opportunity.organization_id = p_org_id
          and opportunity.renewal_source_campaign_id = ranked.campaign_id
          and opportunity.advertiser_id = ranked.advertiser_id
          and opportunity.stage not in ('won','lost')
      )
  )
  select
    public.command_center_navigation_key(
      p_org_id, 'renewal_candidate', candidate.placement_id
    ),
    public.command_center_safe_label(advertiser.name),
    public.command_center_safe_label(campaign.name),
    candidate.completed_at,
    public.command_center_safe_label(coalesce(
      profile.display_name,
      pg_catalog.split_part(profile.normalized_email, '@', 1)
    )),
    case when v_actor.actor_role = 'salesperson'
      then 'personal' else 'organization' end,
    exists (
      select 1
      from public.placement_payment_requirements as requirement
      where requirement.organization_id = p_org_id
        and requirement.placement_id = candidate.placement_id
        and exists (
          select 1
          from public.calculate_placement_financial_clearance(
            p_org_id, candidate.placement_id
          ) as clearance
          where not clearance.requirement_satisfied
        )
    ),
    true
  from candidates as candidate
  join public.campaigns as campaign
    on campaign.organization_id = p_org_id and campaign.id = candidate.campaign_id
  join public.advertisers as advertiser
    on advertiser.organization_id = p_org_id and advertiser.id = candidate.advertiser_id
  join public.organization_memberships as membership
    on membership.organization_id = p_org_id
    and membership.id = candidate.assigned_membership_id
  join public.profiles as profile on profile.id = membership.user_id
  where public.command_center_safe_label(advertiser.name) is not null
    and public.command_center_safe_label(campaign.name) is not null
    and membership.status = 'active'
    and profile.status = 'active'
  order by candidate.completed_at, candidate.placement_id
  limit p_limit;
end
$$;

alter function public.get_campaign_renewal_candidates(uuid, integer)
  owner to postgres;
revoke all on function public.get_campaign_renewal_candidates(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_campaign_renewal_candidates(uuid, integer)
  to authenticated;

create function public.get_active_renewal_opportunities(
  p_org_id uuid,
  p_limit integer default 100
)
returns table(
  opportunity_key text,
  advertiser_name text,
  source_campaign_name text,
  stage public.opportunity_stage,
  next_follow_up_on date,
  assigned_owner_name text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_actor record;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'RENEWAL_PIPELINE_INVALID';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator','sales_manager','salesperson') then
    return;
  end if;
  return query
  select
    public.command_center_key(p_org_id, 'renewal_opportunity', opportunity.id::text),
    public.command_center_safe_label(advertiser.name),
    public.command_center_safe_label(campaign.name),
    opportunity.stage,
    opportunity.next_follow_up_on,
    public.command_center_safe_label(coalesce(
      profile.display_name,
      pg_catalog.split_part(profile.normalized_email, '@', 1)
    ))
  from public.opportunities as opportunity
  join public.advertisers as advertiser
    on advertiser.organization_id = opportunity.organization_id
    and advertiser.id = opportunity.advertiser_id
  join public.campaigns as campaign
    on campaign.organization_id = opportunity.organization_id
    and campaign.id = opportunity.renewal_source_campaign_id
  join public.organization_memberships as membership
    on membership.organization_id = opportunity.organization_id
    and membership.id = opportunity.assigned_membership_id
  join public.profiles as profile on profile.id = membership.user_id
  where opportunity.organization_id = p_org_id
    and opportunity.renewal_source_campaign_id is not null
    and opportunity.stage not in ('won','lost')
    and (
      v_actor.actor_role <> 'salesperson'
      or opportunity.assigned_membership_id = v_actor.actor_membership_id
    )
    and public.command_center_safe_label(advertiser.name) is not null
    and public.command_center_safe_label(campaign.name) is not null
  order by opportunity.next_follow_up_on, opportunity.created_at, opportunity.id
  limit p_limit;
end
$$;

alter function public.get_active_renewal_opportunities(uuid, integer)
  owner to postgres;
revoke all on function public.get_active_renewal_opportunities(uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_active_renewal_opportunities(uuid, integer)
  to authenticated;

create function public.create_campaign_renewal_opportunity(
  p_org_id uuid,
  p_candidate_key text,
  p_operation_id uuid,
  p_next_follow_up_on date
)
returns table(
  opportunity_key text,
  advertiser_name text,
  source_campaign_name text,
  next_follow_up_on date,
  assigned_owner_name text,
  replayed boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_candidate record;
  v_existing record;
  v_opportunity public.opportunities%rowtype;
  v_assignment uuid;
  v_today date;
  v_timezone text;
  v_fingerprint text;
begin
  if p_candidate_key is null or p_candidate_key !~ '^ccn1_[0-9a-f]{64}$'
    or p_operation_id is null or p_next_follow_up_on is null
  then raise exception using errcode = '22023', message = 'RENEWAL_OPPORTUNITY_INVALID'; end if;

  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  if v_actor.actor_role not in ('owner','administrator','sales_manager','salesperson') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select organization.timezone into v_timezone
  from public.organizations as organization where organization.id = p_org_id;
  if not exists (
    select 1 from pg_catalog.pg_timezone_names as accepted
    where accepted.name = v_timezone
  ) then raise exception using errcode = '22023', message = 'RENEWAL_OPPORTUNITY_INVALID'; end if;
  v_today := (pg_catalog.statement_timestamp() at time zone v_timezone)::date;
  if p_next_follow_up_on < v_today or p_next_follow_up_on > v_today + 365 then
    raise exception using errcode = '22023', message = 'RENEWAL_OPPORTUNITY_INVALID';
  end if;

  v_fingerprint := pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(pg_catalog.jsonb_build_array(
      'campaign-renewal-opportunity-v1', p_candidate_key, p_next_follow_up_on
    )::text, 'UTF8'), 'sha256'), 'hex');
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'renewal_opportunity_operation:' || p_org_id::text || ':' || p_operation_id::text, 0
  ));

  select operation.*, opportunity.* into v_existing
  from public.renewal_opportunity_operations as operation
  join public.opportunities as opportunity
    on opportunity.organization_id = operation.organization_id
    and opportunity.id = operation.opportunity_id
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id
  for update of operation;
  if found then
    if v_existing.candidate_key is distinct from p_candidate_key
      or v_existing.next_follow_up_on is distinct from p_next_follow_up_on
      or v_existing.request_fingerprint_sha256_checksum is distinct from v_fingerprint
    then raise exception using errcode = '55000', message = 'RENEWAL_OPERATION_CONFLICT'; end if;
    return query
    select public.command_center_key(p_org_id,'renewal_opportunity',v_existing.opportunity_id::text),
      public.command_center_safe_label(advertiser.name),
      public.command_center_safe_label(campaign.name),
      v_existing.next_follow_up_on,
      public.command_center_safe_label(coalesce(profile.display_name,
        pg_catalog.split_part(profile.normalized_email,'@',1))), true
    from public.advertisers as advertiser
    join public.campaigns as campaign
      on campaign.organization_id = p_org_id
      and campaign.id = v_existing.renewal_source_campaign_id
    join public.organization_memberships as membership
      on membership.organization_id = p_org_id
      and membership.id = v_existing.assigned_membership_id
    join public.profiles as profile on profile.id = membership.user_id
    where advertiser.organization_id = p_org_id
      and advertiser.id = v_existing.advertiser_id;
    return;
  end if;

  with ranked as (
    select placement.*,
      row_number() over (
        partition by placement.campaign_id, placement.advertiser_id
        order by placement.created_at, placement.id
      ) as candidate_rank
    from public.placements as placement
    join public.campaigns as campaign
      on campaign.organization_id = placement.organization_id
      and campaign.id = placement.campaign_id and campaign.status = 'completed'
    join public.advertisers as advertiser
      on advertiser.organization_id = placement.organization_id
      and advertiser.id = placement.advertiser_id and advertiser.status = 'active'
    where placement.organization_id = p_org_id and placement.status = 'completed'
  )
  select ranked.* into v_candidate from ranked
  where ranked.candidate_rank = 1
    and public.command_center_navigation_key(
      p_org_id, 'renewal_candidate', ranked.id
    ) = p_candidate_key
    and (v_actor.actor_role <> 'salesperson'
      or ranked.assigned_membership_id = v_actor.actor_membership_id)
  limit 1;
  if not found then raise exception using errcode = '42501', message = 'NOT_AUTHORIZED'; end if;

  perform 1 from public.placements as placement
  where placement.organization_id = p_org_id and placement.id = v_candidate.id
  for update;
  if exists (
    select 1 from public.opportunities as opportunity
    where opportunity.organization_id = p_org_id
      and opportunity.renewal_source_campaign_id = v_candidate.campaign_id
      and opportunity.advertiser_id = v_candidate.advertiser_id
      and opportunity.stage not in ('won','lost')
  ) then raise exception using errcode = '55000', message = 'RENEWAL_ALREADY_ACTIVE'; end if;

  select membership.id into v_assignment
  from public.organization_memberships as membership
  join public.profiles as profile on profile.id = membership.user_id
    and profile.status = 'active'
  where membership.organization_id = p_org_id
    and membership.id = v_candidate.assigned_membership_id
    and membership.status = 'active';
  if v_assignment is null then v_assignment := v_actor.actor_membership_id; end if;

  insert into public.opportunities(
    organization_id, advertiser_id, campaign_id, assigned_membership_id,
    stage, estimated_value_cents, next_follow_up_on,
    renewal_source_campaign_id, renewal_source_placement_id
  ) values (
    p_org_id, v_candidate.advertiser_id, null, v_assignment,
    'renewal_due', null, p_next_follow_up_on,
    v_candidate.campaign_id, v_candidate.id
  ) returning * into v_opportunity;

  insert into public.renewal_opportunity_operations(
    organization_id, operation_id, opportunity_id, actor_membership_id,
    candidate_key, next_follow_up_on, request_fingerprint_sha256_checksum
  ) values (
    p_org_id, p_operation_id, v_opportunity.id, v_actor.actor_membership_id,
    p_candidate_key, p_next_follow_up_on, v_fingerprint
  );
  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (
    p_org_id, auth.uid(), 'opportunity.renewal_created', 'opportunity',
    v_opportunity.id, pg_catalog.jsonb_build_object(
      'source_campaign_id', v_candidate.campaign_id,
      'source_placement_id', v_candidate.id,
      'next_follow_up_on', p_next_follow_up_on,
      'assigned_membership_id', v_assignment
    )
  );

  return query
  select public.command_center_key(p_org_id,'renewal_opportunity',v_opportunity.id::text),
    public.command_center_safe_label(advertiser.name),
    public.command_center_safe_label(campaign.name), p_next_follow_up_on,
    public.command_center_safe_label(coalesce(profile.display_name,
      pg_catalog.split_part(profile.normalized_email,'@',1))), false
  from public.advertisers as advertiser
  join public.campaigns as campaign
    on campaign.organization_id = p_org_id and campaign.id = v_candidate.campaign_id
  join public.organization_memberships as membership
    on membership.organization_id = p_org_id and membership.id = v_assignment
  join public.profiles as profile on profile.id = membership.user_id
  where advertiser.organization_id = p_org_id
    and advertiser.id = v_candidate.advertiser_id;
exception
  when unique_violation then
    raise exception using errcode = '55000', message = 'RENEWAL_ALREADY_ACTIVE';
  when serialization_failure or deadlock_detected then
    raise exception using errcode = '40001', message = 'RENEWAL_CONCURRENT_STATE_CHANGE';
end
$$;

alter function public.create_campaign_renewal_opportunity(uuid,text,uuid,date)
  owner to postgres;
revoke all on function public.create_campaign_renewal_opportunity(uuid,text,uuid,date)
  from public, anon, authenticated, service_role;
grant execute on function public.create_campaign_renewal_opportunity(uuid,text,uuid,date)
  to authenticated;

create or replace function public.command_center_attention_family_from_key(
  p_org_id uuid, p_subject_type text, p_subject_id uuid, p_attention_key text
)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare v_condition text; v_candidate_key text;
begin
  foreach v_condition in array array[
    'sales_inventory_overdue','sales_inventory_due_today','placement_confirmation_required',
    'artwork_request_overdue','artwork_request_due_today','artwork_submission_overdue',
    'artwork_submission_due_today','artwork_revision_overdue','artwork_revision_due_today',
    'artwork_uploaded_intake_waiting','artwork_review_required',
    'artwork_print_release_required','artwork_evidence_conflict',
    'financial_requirement_missing','financial_receipt_clearance_required',
    'financial_receipt_allocation_required','financial_payment_unsatisfied',
    'financial_evidence_conflict','financial_resolve','campaign_production_blocked',
    'campaign_release_required','production_package_required','printer_submission_required',
    'campaign_mailing_record_overdue','campaign_mailing_record_due_today',
    'campaign_mailing_record_upcoming','campaign_completion_required',
    'campaign_renewal_candidate'
  ] loop
    v_candidate_key := 'oa1_' || pg_catalog.encode(extensions.digest(
      pg_catalog.convert_to(pg_catalog.jsonb_build_array(
        'oa1',p_org_id::text,v_condition,p_subject_type,p_subject_id::text
      )::text,'UTF8'),'sha256'),'hex');
    if v_candidate_key = p_attention_key then
      return public.command_center_condition_family(v_condition);
    end if;
  end loop;
  return null;
end
$$;

alter function public.command_center_attention_family_from_key(uuid,text,uuid,text)
  owner to postgres;
revoke all on function public.command_center_attention_family_from_key(uuid,text,uuid,text)
  from public,anon,authenticated,service_role;

alter function public.get_command_center_operational_attention(uuid, integer)
  rename to get_command_center_operational_attention_pre_renewal_v1;
revoke all on function public.get_command_center_operational_attention_pre_renewal_v1(uuid,integer)
  from public,anon,authenticated,service_role;

create function public.get_command_center_operational_attention(
  p_org_id uuid, p_limit integer default 100
)
returns table(
  attention_key text, correlation_key text, navigation_key text,
  urgency_window text, condition_code text, kind text, severity text,
  queue_scope text, subject_type text, subject_id uuid, campaign_id uuid,
  display_title text, display_detail text, context_label text, due_on date,
  due_at timestamptz, days_until_due integer, action_code text, can_act boolean,
  has_active_task_handoff boolean, active_task_handoff_status text,
  active_task_handoff_title text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_actor record;
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode = '22023', message = 'OPERATIONAL_ATTENTION_INVALID';
  end if;
  select * into v_actor from public.resolve_task_reader_context(p_org_id);
  return query
  with base as materialized (
    select attention.*
    from public.get_command_center_operational_attention_pre_renewal_v1(
      p_org_id, 200
    ) as attention
  ), candidate_source as materialized (
    select candidate.*, placement.id as placement_id,
      placement.campaign_id as source_campaign_id
    from public.get_campaign_renewal_candidates(p_org_id, 200) as candidate
    join public.placements as placement
      on placement.organization_id = p_org_id
      and public.command_center_navigation_key(
        p_org_id,'renewal_candidate',placement.id
      ) = candidate.candidate_key
  ), renewal as (
    select
      'oa1_' || pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
        pg_catalog.jsonb_build_array('oa1',p_org_id::text,
          'campaign_renewal_candidate','placement',candidate.placement_id::text)::text,
        'UTF8'),'sha256'),'hex') as attention_key,
      public.command_center_key(p_org_id,'condition',
        'campaign_renewal_candidate:placement:' || candidate.placement_id::text),
      candidate.candidate_key,
      'immediate'::text,'campaign_renewal_candidate'::text,'sales'::text,
      'action_required'::text,candidate.queue_scope,'placement'::text,
      candidate.placement_id,candidate.source_campaign_id,
      'Renewal follow-up available'::text,
      'Completed campaign history is ready for deliberate sales follow-up.'::text,
      candidate.advertiser_name,null::date,null::timestamptz,null::integer,
      'renewal_opportunity_create'::text,candidate.can_create,
      handoff.id is not null,handoff.status,
      case when handoff.id is null then null
        when handoff.sensitivity = 'restricted'
          and v_actor.actor_role not in ('owner','administrator')
          and v_actor.actor_membership_id not in (
            handoff.created_by_membership_id,
            coalesce(handoff.assignee_membership_id,handoff.created_by_membership_id)
          ) then 'Restricted Task follow-up'
        else coalesce(public.command_center_safe_label(handoff.title),
          'Restricted Task follow-up') end
    from candidate_source as candidate
    left join public.tasks as handoff
      on handoff.organization_id = p_org_id
      and handoff.origin = 'from_attention'
      and handoff.related_entity_type = 'placement'
      and handoff.related_entity_id = candidate.placement_id
      and public.command_center_attention_family_from_key(
        p_org_id,handoff.related_entity_type,handoff.related_entity_id,
        handoff.source_attention_key
      ) = 'campaign_renewal_candidate'
      and handoff.status in ('open','in_progress')
  ), combined as (
    select * from base union all select * from renewal
  )
  select combined.* from combined
  order by case when combined.severity='critical' then 1
    when combined.condition_code like '%_overdue' then 2
    when combined.condition_code like '%_due_today' then 3
    when combined.urgency_window='immediate' then 4 else 5 end,
    combined.due_on asc nulls last,combined.due_at asc nulls last,
    combined.attention_key collate pg_catalog."C"
  limit p_limit;
end
$$;

alter function public.get_command_center_operational_attention(uuid,integer)
  owner to postgres;
revoke all on function public.get_command_center_operational_attention(uuid,integer)
  from public,anon,authenticated,service_role;
grant execute on function public.get_command_center_operational_attention(uuid,integer)
  to authenticated;

comment on function public.get_campaign_renewal_candidates(uuid,integer) is
  'Derived completed-Campaign renewal candidates with safe labels, opaque keys, role scope, and only a coarse receivable indicator.';
comment on function public.create_campaign_renewal_opportunity(uuid,text,uuid,date) is
  'Creates one replay-safe active Renewal Due Opportunity from authoritative completed history without copying production, Artwork, or payment evidence.';

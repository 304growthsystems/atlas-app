-- Phase F5 adds bounded, role-safe Task relation selectors and a normalized
-- immutable Task-history read model. F3B command authority remains unchanged.

create function public.task_safe_history_text(
  p_value text,
  p_maximum integer
)
returns boolean
language sql
immutable
security definer
set search_path = ''
as $$
  select p_value is not null
    and p_maximum between 1 and 1000
    and p_value = pg_catalog.btrim(p_value)
    and pg_catalog.char_length(p_value) between 1 and p_maximum
    and p_value !~ '[<>[:cntrl:]]'
    and p_value !~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
$$;

create function public.get_task_relation_options(
  p_org_id uuid,
  p_relation_type text,
  p_limit integer default 100
)
returns table(
  relation_type text,
  relation_id uuid,
  display_label text,
  secondary_label text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  if p_relation_type is null
    or p_relation_type not in (
      'campaign', 'advertiser', 'opportunity', 'placement',
      'artwork_package', 'payment_receipt', 'production_package',
      'printer_submission'
    )
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  -- Deny unsupported role/domain pairs before touching a domain table. This
  -- makes a forbidden type independent of hidden table cardinality.
  if not (case v_actor.actor_role
    when 'owner' then true
    when 'administrator' then true
    when 'finance' then p_relation_type in (
      'campaign', 'advertiser', 'opportunity', 'placement', 'payment_receipt'
    )
    when 'sales_manager' then p_relation_type in (
      'campaign', 'advertiser', 'opportunity', 'placement', 'artwork_package'
    )
    when 'designer' then p_relation_type in (
      'campaign', 'placement', 'artwork_package',
      'production_package', 'printer_submission'
    )
    when 'salesperson' then p_relation_type in (
      'campaign', 'advertiser', 'opportunity', 'placement', 'artwork_package'
    )
    else false
  end) then
    return;
  end if;

  if p_relation_type = 'campaign' then
    return query
    select 'campaign'::text, candidate.id, candidate.label, candidate.secondary
    from (
      select campaign.id,
        pg_catalog.btrim(campaign.name) as label,
        pg_catalog.btrim(campaign.territory) as secondary
      from public.campaigns as campaign
      where campaign.organization_id = p_org_id
        and (
          v_actor.actor_role in (
            'owner', 'administrator', 'sales_manager', 'finance', 'designer'
          )
          or (
            v_actor.actor_role = 'salesperson'
            and exists (
              select 1 from public.opportunities as opportunity
              where opportunity.organization_id = p_org_id
                and opportunity.campaign_id = campaign.id
                and opportunity.assigned_membership_id = v_actor.actor_membership_id
            )
          )
        )
    ) as candidate
    where public.task_safe_history_text(candidate.label, 500)
      and public.task_safe_history_text(candidate.secondary, 200)
    order by pg_catalog.lower(candidate.label) collate "C", candidate.id
    limit p_limit;
  elsif p_relation_type = 'advertiser' then
    return query
    select 'advertiser'::text, candidate.id, candidate.label, candidate.secondary
    from (
      select advertiser.id,
        pg_catalog.btrim(advertiser.name) as label,
        pg_catalog.btrim(advertiser.category) as secondary
      from public.advertisers as advertiser
      where advertiser.organization_id = p_org_id
        and advertiser.status = 'active'
        and (
          v_actor.actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
          or (
            v_actor.actor_role = 'salesperson'
            and exists (
              select 1 from public.opportunities as opportunity
              where opportunity.organization_id = p_org_id
                and opportunity.advertiser_id = advertiser.id
                and opportunity.assigned_membership_id = v_actor.actor_membership_id
            )
          )
        )
    ) as candidate
    where public.task_safe_history_text(candidate.label, 500)
      and public.task_safe_history_text(candidate.secondary, 200)
    order by pg_catalog.lower(candidate.label) collate "C", candidate.id
    limit p_limit;
  elsif p_relation_type = 'opportunity' then
    return query
    select 'opportunity'::text, candidate.id, candidate.label, null::text
    from (
      select opportunity.id,
        pg_catalog.btrim(advertiser.name) || ' — '
          || coalesce(pg_catalog.btrim(campaign.name), 'No campaign') as label
      from public.opportunities as opportunity
      join public.advertisers as advertiser
        on advertiser.organization_id = opportunity.organization_id
        and advertiser.id = opportunity.advertiser_id
      left join public.campaigns as campaign
        on campaign.organization_id = opportunity.organization_id
        and campaign.id = opportunity.campaign_id
      where opportunity.organization_id = p_org_id
        and opportunity.stage <> 'lost'
        and (
          v_actor.actor_role in ('owner', 'administrator', 'sales_manager', 'finance')
          or (
            v_actor.actor_role = 'salesperson'
            and opportunity.assigned_membership_id = v_actor.actor_membership_id
          )
        )
    ) as candidate
    where public.task_safe_history_text(candidate.label, 500)
    order by pg_catalog.lower(candidate.label) collate "C", candidate.id
    limit p_limit;
  elsif p_relation_type = 'placement' then
    return query
    select 'placement'::text, candidate.id, candidate.label, null::text
    from (
      select placement.id,
        pg_catalog.btrim(advertiser.name) || ' — '
          || pg_catalog.btrim(campaign.name) || ' — '
          || pg_catalog.btrim(slot.identifier) as label
      from public.placements as placement
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      join public.advertisers as advertiser
        on advertiser.organization_id = placement.organization_id
        and advertiser.id = placement.advertiser_id
      join public.campaigns as campaign
        on campaign.organization_id = placement.organization_id
        and campaign.id = placement.campaign_id
      join public.campaign_slots as slot
        on slot.organization_id = placement.organization_id
        and slot.id = placement.campaign_slot_id
      where placement.organization_id = p_org_id
        and placement.status <> 'canceled'
        and (
          v_actor.actor_role in (
            'owner', 'administrator', 'sales_manager', 'finance', 'designer'
          )
          or (
            v_actor.actor_role = 'salesperson'
            and v_actor.actor_membership_id in (
              placement.assigned_membership_id,
              opportunity.assigned_membership_id
            )
          )
        )
    ) as candidate
    where public.task_safe_history_text(candidate.label, 500)
    order by pg_catalog.lower(candidate.label) collate "C", candidate.id
    limit p_limit;
  elsif p_relation_type = 'artwork_package' then
    return query
    select 'artwork_package'::text, candidate.id, candidate.label, null::text
    from (
      select package.id,
        pg_catalog.btrim(campaign.name) || ' — '
          || pg_catalog.btrim(advertiser.name) || ' — Artwork package' as label
      from public.artwork_packages as package
      join public.placements as placement
        on placement.organization_id = package.organization_id
        and placement.id = package.placement_id
      join public.opportunities as opportunity
        on opportunity.organization_id = placement.organization_id
        and opportunity.id = placement.opportunity_id
      join public.campaigns as campaign
        on campaign.organization_id = placement.organization_id
        and campaign.id = placement.campaign_id
      join public.advertisers as advertiser
        on advertiser.organization_id = placement.organization_id
        and advertiser.id = placement.advertiser_id
      where package.organization_id = p_org_id
        and placement.status <> 'canceled'
        and (
          v_actor.actor_role in ('owner', 'administrator', 'sales_manager', 'designer')
          or (
            v_actor.actor_role = 'salesperson'
            and v_actor.actor_membership_id in (
              placement.assigned_membership_id,
              opportunity.assigned_membership_id
            )
          )
        )
    ) as candidate
    where public.task_safe_history_text(candidate.label, 500)
    order by pg_catalog.lower(candidate.label) collate "C", candidate.id
    limit p_limit;
  elsif p_relation_type = 'payment_receipt' then
    return query
    select 'payment_receipt'::text, candidate.id, candidate.label, candidate.secondary
    from (
      select receipt.id,
        pg_catalog.btrim(advertiser.name) || ' — Payment receipt' as label,
        pg_catalog.to_char(receipt.received_at at time zone 'UTC', 'YYYY-MM-DD') as secondary
      from public.payment_receipts as receipt
      join public.advertisers as advertiser
        on advertiser.organization_id = receipt.organization_id
        and advertiser.id = receipt.advertiser_id
      where receipt.organization_id = p_org_id
        and v_actor.actor_role in ('owner', 'administrator', 'finance')
      order by receipt.received_at desc, receipt.id
      limit p_limit
    ) as candidate
    where public.task_safe_history_text(candidate.label, 500)
      and public.task_safe_history_text(candidate.secondary, 200)
    order by pg_catalog.lower(candidate.label) collate "C", candidate.id
    limit p_limit;
  elsif p_relation_type = 'production_package' then
    return query
    select 'production_package'::text, candidate.id, candidate.label, candidate.secondary
    from (
      select package.id,
        pg_catalog.btrim(campaign.name) || ' — Production package' as label,
        'Version ' || package.package_version::text as secondary
      from public.campaign_production_packages as package
      join public.campaigns as campaign
        on campaign.organization_id = package.organization_id
        and campaign.id = package.campaign_id
      where package.organization_id = p_org_id
        and v_actor.actor_role in ('owner', 'administrator', 'designer')
      order by package.created_at desc, package.id
      limit p_limit
    ) as candidate
    where public.task_safe_history_text(candidate.label, 500)
      and public.task_safe_history_text(candidate.secondary, 200)
    order by pg_catalog.lower(candidate.label) collate "C", candidate.id
    limit p_limit;
  else
    return query
    select 'printer_submission'::text, candidate.id, candidate.label, candidate.secondary
    from (
      select submission.id,
        pg_catalog.btrim(campaign.name) || ' — Printer submission' as label,
        pg_catalog.btrim(submission.printer_name) as secondary
      from public.campaign_printer_submissions as submission
      join public.campaigns as campaign
        on campaign.organization_id = submission.organization_id
        and campaign.id = submission.campaign_id
      where submission.organization_id = p_org_id
        and v_actor.actor_role in ('owner', 'administrator', 'designer')
      order by submission.submitted_at desc, submission.id
      limit p_limit
    ) as candidate
    where public.task_safe_history_text(candidate.label, 500)
      and public.task_safe_history_text(candidate.secondary, 200)
    order by pg_catalog.lower(candidate.label) collate "C", candidate.id
    limit p_limit;
  end if;
end
$$;

create function public.task_history_relation_display(
  p_org_id uuid,
  p_actor_membership_id uuid,
  p_actor_role public.organization_role,
  p_relation_type text,
  p_relation_id_text text
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_relation_id uuid;
  v_label text;
begin
  if p_relation_type is null and p_relation_id_text is null then
    return 'No relation';
  end if;
  if p_relation_type not in (
      'campaign', 'advertiser', 'opportunity', 'placement',
      'artwork_package', 'payment_receipt', 'production_package',
      'printer_submission'
    )
    or p_relation_id_text is null
    or p_relation_id_text !~
      '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  then
    return null;
  end if;

  v_relation_id := p_relation_id_text::uuid;
  if not public.task_read_relation_permitted(
    p_org_id, p_actor_membership_id, p_actor_role,
    p_relation_type, v_relation_id
  ) then
    return null;
  end if;

  v_label := public.task_read_related_label(
    p_org_id, p_relation_type, v_relation_id
  );
  if not public.task_safe_history_text(v_label, 500) then
    return null;
  end if;

  return case p_relation_type
    when 'campaign' then 'Campaign: ' || v_label
    when 'advertiser' then 'Advertiser: ' || v_label
    when 'opportunity' then 'Opportunity: ' || v_label
    when 'placement' then 'Placement: ' || v_label
    when 'artwork_package' then 'Artwork package: ' || v_label
    when 'payment_receipt' then 'Payment receipt: ' || v_label
    when 'production_package' then 'Production package: ' || v_label
    else 'Printer submission: ' || v_label
  end;
end
$$;

create function public.get_task_history(
  p_org_id uuid,
  p_task_id uuid,
  p_limit integer default 100
)
returns table(
  event_type text,
  actor_display_name text,
  occurred_at timestamptz,
  summary_text text,
  field_name text,
  previous_display_value text,
  new_display_value text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_task public.tasks;
  v_relation_permitted boolean;
  v_access_permitted boolean;
begin
  if p_task_id is null
    or p_limit is null
    or p_limit not between 1 and 200
  then
    raise exception using errcode = '22023', message = 'TASK_INVALID_INPUT';
  end if;

  select * into v_actor
  from public.resolve_task_reader_context(p_org_id);

  select task.* into v_task
  from public.tasks as task
  where task.organization_id = p_org_id
    and task.id = p_task_id;

  if not found then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;

  v_relation_permitted := public.task_read_relation_permitted(
    p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
    v_task.related_entity_type, v_task.related_entity_id
  );
  v_access_permitted := case
    when v_actor.actor_role in ('owner', 'administrator') then true
    when v_actor.actor_role = 'salesperson'
      and v_actor.actor_membership_id not in (
        v_task.created_by_membership_id,
        coalesce(v_task.assignee_membership_id, v_task.created_by_membership_id)
      ) then false
    when v_task.related_entity_type is null then
      v_actor.actor_membership_id in (
        v_task.created_by_membership_id,
        coalesce(v_task.assignee_membership_id, v_task.created_by_membership_id)
      )
    else v_relation_permitted
  end;

  if not v_access_permitted then
    raise exception using errcode = '22023', message = 'TASK_NOT_FOUND';
  end if;

  return query
  with normalized as (
    select
      event.id as internal_event_id,
      event.event_type,
      case
        when public.task_safe_history_text(
          pg_catalog.btrim(actor_profile.display_name), 160
        ) then pg_catalog.btrim(actor_profile.display_name)
        else 'Unavailable member'
      end as actor_display_name,
      event.created_at as occurred_at,
      event.previous_values,
      event.new_values,
      case
        when previous_member.id is null then 'Unavailable member'
        when public.task_safe_history_text(
          pg_catalog.btrim(previous_profile.display_name), 160
        ) then pg_catalog.btrim(previous_profile.display_name)
        else 'Unavailable member'
      end as previous_assignee,
      case
        when new_member.id is null then 'Unavailable member'
        when public.task_safe_history_text(
          pg_catalog.btrim(new_profile.display_name), 160
        ) then pg_catalog.btrim(new_profile.display_name)
        else 'Unavailable member'
      end as new_assignee,
      public.task_history_relation_display(
        p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
        event.previous_values->>'related_entity_type',
        event.previous_values->>'related_entity_id'
      ) as previous_relation,
      public.task_history_relation_display(
        p_org_id, v_actor.actor_membership_id, v_actor.actor_role,
        event.new_values->>'related_entity_type',
        event.new_values->>'related_entity_id'
      ) as new_relation
    from public.task_events as event
    left join public.organization_memberships as actor_member
      on actor_member.organization_id = event.organization_id
      and actor_member.id = event.actor_membership_id
    left join public.profiles as actor_profile
      on actor_profile.id = actor_member.user_id
    left join public.organization_memberships as previous_member
      on previous_member.organization_id = event.organization_id
      and previous_member.id::text = event.previous_values->>'assignee_membership_id'
    left join public.profiles as previous_profile
      on previous_profile.id = previous_member.user_id
    left join public.organization_memberships as new_member
      on new_member.organization_id = event.organization_id
      and new_member.id::text = event.new_values->>'assignee_membership_id'
    left join public.profiles as new_profile
      on new_profile.id = new_member.user_id
    where event.organization_id = p_org_id
      and event.task_id = p_task_id
  )
  select
    event.event_type,
    event.actor_display_name,
    event.occurred_at,
    case event.event_type
      when 'created' then 'Task created.'
      when 'started' then 'Task moved to In Progress.'
      when 'returned_to_open' then 'Task returned to Open.'
      when 'completed' then 'Task completed.'
      when 'canceled' then 'Task canceled.'
      when 'reassigned' then case
        when event.previous_values->>'assignee_membership_id' is null
          and event.new_values->>'assignee_membership_id' is not null
          then 'Assigned to ' || event.new_assignee || '.'
        when event.previous_values->>'assignee_membership_id' is not null
          and event.new_values->>'assignee_membership_id' is null
          then 'Task unassigned.'
        else 'Reassigned from ' || event.previous_assignee
          || ' to ' || event.new_assignee || '.'
      end
      when 'due_date_changed' then 'Task due date updated.'
      when 'priority_changed' then 'Task priority updated.'
      when 'details_updated' then case
        when event.new_values ? 'title' and event.new_values ? 'description'
          then 'Task title and description updated.'
        when event.new_values ? 'title' then 'Task title updated.'
        else 'Task description updated.'
      end
      else 'Task relation changed.'
    end,
    case event.event_type
      when 'reassigned' then 'assignee'
      when 'due_date_changed' then 'due_date'
      when 'priority_changed' then 'priority'
      when 'details_updated' then 'details'
      when 'relation_changed' then 'relation'
      else null
    end,
    case event.event_type
      when 'reassigned' then case
        when event.previous_values->>'assignee_membership_id' is null
          then 'Unassigned' else event.previous_assignee end
      when 'due_date_changed' then case
        when event.previous_values->>'due_at' is null then 'Not set'
        when event.previous_values->>'due_at' ~
          '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?([+-][0-9]{2}:[0-9]{2}|Z)$'
          then pg_catalog.to_char(
            (event.previous_values->>'due_at')::timestamptz at time zone 'UTC',
            'YYYY-MM-DD HH24:MI UTC'
          )
        else 'Unavailable'
      end
      when 'priority_changed' then case event.previous_values->>'priority'
        when 'normal' then 'Normal' when 'high' then 'High'
        when 'urgent' then 'Urgent' else 'Unavailable' end
      when 'relation_changed' then event.previous_relation
      else null
    end,
    case event.event_type
      when 'reassigned' then case
        when event.new_values->>'assignee_membership_id' is null
          then 'Unassigned' else event.new_assignee end
      when 'due_date_changed' then case
        when event.new_values->>'due_at' is null then 'Not set'
        when event.new_values->>'due_at' ~
          '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?([+-][0-9]{2}:[0-9]{2}|Z)$'
          then pg_catalog.to_char(
            (event.new_values->>'due_at')::timestamptz at time zone 'UTC',
            'YYYY-MM-DD HH24:MI UTC'
          )
        else 'Unavailable'
      end
      when 'priority_changed' then case event.new_values->>'priority'
        when 'normal' then 'Normal' when 'high' then 'High'
        when 'urgent' then 'Urgent' else 'Unavailable' end
      when 'relation_changed' then event.new_relation
      else null
    end
  from normalized as event
  order by event.occurred_at desc, event.internal_event_id desc
  limit p_limit;
end
$$;

alter function public.task_safe_history_text(text, integer) owner to postgres;
alter function public.get_task_relation_options(uuid, text, integer) owner to postgres;
alter function public.task_history_relation_display(
  uuid, uuid, public.organization_role, text, text
) owner to postgres;
alter function public.get_task_history(uuid, uuid, integer) owner to postgres;

revoke all on function
  public.task_safe_history_text(text, integer),
  public.get_task_relation_options(uuid, text, integer),
  public.task_history_relation_display(
    uuid, uuid, public.organization_role, text, text
  ),
  public.get_task_history(uuid, uuid, integer)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_task_relation_options(uuid, text, integer),
  public.get_task_history(uuid, uuid, integer)
to authenticated;

comment on function public.get_task_relation_options(uuid, text, integer) is
  'Bounded role-safe options for one explicitly supported Task relation domain; no dynamic SQL or hidden identifiers beyond the controlled relation UUID.';
comment on function public.get_task_history(uuid, uuid, integer) is
  'Normalized immutable Task history constrained to current Task visibility, with no raw event JSON or internal identifiers.';

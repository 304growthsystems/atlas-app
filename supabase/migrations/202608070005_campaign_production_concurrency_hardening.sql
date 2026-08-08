-- Phase E6 makes protected generic-transition denials stable when the
-- dedicated workflow wins the Campaign lock first. The Campaign row remains
-- the only lifecycle serialization point; no new locks or workflows are added.

create or replace function public.transition_campaign_status(
  org_id uuid,
  campaign_id uuid,
  new_status public.campaign_status
)
returns table(
  authoritative_campaign_id uuid,
  status public.campaign_status
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  old_status public.campaign_status;
  actor_role public.organization_role;
begin
  if uid is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;

  select membership.role
  into actor_role
  from public.organization_memberships as membership
  join public.organizations as organization
    on organization.id = membership.organization_id
    and organization.status = 'active'
  join public.profiles as profile
    on profile.id = membership.user_id
    and profile.status = 'active'
    and profile.active_organization_id = membership.organization_id
  where membership.organization_id = org_id
    and membership.user_id = uid
    and membership.status = 'active';

  if actor_role is null then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  select campaign.status
  into old_status
  from public.campaigns as campaign
  where campaign.id = transition_campaign_status.campaign_id
    and campaign.organization_id = transition_campaign_status.org_id
  for update;

  if not found then
    raise exception using errcode = '22023', message = 'INVALID_CAMPAIGN';
  end if;

  -- A competing dedicated winner may already have established the protected
  -- target by the time this generic request acquires the Campaign lock. Keep
  -- the protected-path token deterministic for roles authorized on the
  -- original edge, without broadening authorization or mutating state.
  if new_status = 'ready_for_print'
    and old_status in ('proofing', 'ready_for_print')
    and actor_role in ('owner', 'administrator', 'designer')
  then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED';
  end if;

  if new_status = 'sent_to_printer'
    and old_status in ('ready_for_print', 'sent_to_printer')
    and actor_role in ('owner', 'administrator', 'designer')
  then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED';
  end if;

  if old_status in ('completed', 'canceled') then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_ALREADY_TERMINAL';
  end if;

  if new_status = 'canceled' then
    raise exception using
      errcode = '22023',
      message = 'INVALID_CAMPAIGN_TRANSITION';
  end if;

  if not (
    (old_status = 'draft' and new_status = 'selling')
    or (old_status = 'selling' and new_status = 'artwork_collection')
    or (old_status = 'artwork_collection' and new_status = 'proofing')
    or (old_status = 'proofing' and new_status = 'ready_for_print')
    or (old_status = 'ready_for_print' and new_status = 'sent_to_printer')
    or (old_status = 'sent_to_printer' and new_status = 'mailed_or_published')
    or (old_status = 'mailed_or_published' and new_status = 'completed')
  ) then
    raise exception using
      errcode = '55000',
      message = 'INVALID_CAMPAIGN_TRANSITION';
  end if;

  if not (
    actor_role in ('owner', 'administrator')
    or (
      actor_role = 'sales_manager'
      and old_status in ('draft', 'selling', 'artwork_collection')
    )
  ) then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED';
  end if;

  update public.campaigns as campaign
  set status = new_status
  where campaign.id = transition_campaign_status.campaign_id;

  insert into public.audit_events(
    organization_id,
    actor_user_id,
    event_type,
    entity_type,
    entity_id,
    details
  ) values (
    org_id,
    uid,
    'campaign.status_changed',
    'campaign',
    campaign_id,
    pg_catalog.jsonb_build_object(
      'old_status', old_status,
      'new_status', new_status
    )
  );

  return query
  select transition_campaign_status.campaign_id, new_status;
end
$$;

alter function public.transition_campaign_status(
  uuid,
  uuid,
  public.campaign_status
) owner to postgres;

revoke all on function public.transition_campaign_status(
  uuid,
  uuid,
  public.campaign_status
) from public, anon;

grant execute on function public.transition_campaign_status(
  uuid,
  uuid,
  public.campaign_status
) to authenticated;

comment on function public.transition_campaign_status(
  uuid,
  uuid,
  public.campaign_status
) is
  'Transitions ordinary Campaign lifecycle edges while deterministically denying Phase D release and Phase E printer edges in favor of their evidence-writing RPCs.';

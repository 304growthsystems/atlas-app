create table public.campaign_production_releases (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  operation_id uuid not null,
  source_status public.campaign_status not null,
  target_status public.campaign_status not null,
  released_at timestamptz not null default pg_catalog.transaction_timestamp(),
  releasing_membership_id uuid not null,
  constraint campaign_production_releases_organization_fk
    foreign key (organization_id)
    references public.organizations(id),
  constraint campaign_production_releases_campaign_fk
    foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id),
  constraint campaign_production_releases_membership_fk
    foreign key (organization_id, releasing_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint campaign_production_releases_campaign_key
    unique (organization_id, campaign_id),
  constraint campaign_production_releases_operation_key
    unique (organization_id, operation_id),
  constraint campaign_production_releases_source_status_check
    check (source_status = 'proofing'),
  constraint campaign_production_releases_target_status_check
    check (target_status = 'ready_for_print')
);

-- Supports parent membership deletion and key-update checks for the composite
-- tenant-safe membership foreign key. The campaign and replay lookup paths are
-- already covered by their exact unique constraint indexes.
create index campaign_production_releases_membership_idx
  on public.campaign_production_releases(
    organization_id,
    releasing_membership_id
  );

comment on index public.campaign_production_releases_pkey is
  'Primary-key identity and exact release-row lookup.';
comment on index public.campaign_production_releases_campaign_key is
  'Enforces one production release per organization and campaign; also supports the campaign foreign key and guard lookup.';
comment on index public.campaign_production_releases_operation_key is
  'Enforces organization-scoped operation replay identity and supports exact replay lookup.';
comment on index public.campaign_production_releases_membership_idx is
  'Supports tenant-safe releasing-membership foreign-key maintenance.';

create function public.reject_campaign_production_release_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000',
    message = 'CAMPAIGN_PRODUCTION_RELEASE_IMMUTABLE';
end
$$;

alter function public.reject_campaign_production_release_mutation()
  owner to postgres;
revoke all on function public.reject_campaign_production_release_mutation()
  from public, anon, authenticated, service_role;

create trigger campaign_production_releases_reject_mutation
before update or delete on public.campaign_production_releases
for each row
execute function public.reject_campaign_production_release_mutation();

alter table public.campaign_production_releases enable row level security;

-- Production-release evidence is internal-only. The future controlled release
-- workflow will insert through its own SECURITY DEFINER transaction boundary.
revoke all on public.campaign_production_releases
  from public, anon, authenticated, service_role;

create function public.require_campaign_production_release_evidence()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'proofing'
    and new.status = 'ready_for_print'
    and not exists (
      select 1
      from public.campaign_production_releases as release
      where release.organization_id = new.organization_id
        and release.campaign_id = new.id
        and release.source_status = 'proofing'
        and release.target_status = 'ready_for_print'
    )
  then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_RELEASE_REQUIRED';
  end if;

  return new;
end
$$;

alter function public.require_campaign_production_release_evidence()
  owner to postgres;
revoke all on function public.require_campaign_production_release_evidence()
  from public, anon, authenticated, service_role;

create trigger campaigns_require_production_release
before update on public.campaigns
for each row
execute function public.require_campaign_production_release_evidence();

-- The generic campaign transition RPC retains its established role matrix and
-- every unrelated accepted forward edge. Production release is reserved for
-- the future dedicated workflow even if evidence already exists.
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
    or (
      old_status = 'sent_to_printer'
      and new_status = 'mailed_or_published'
    )
    or (
      old_status = 'mailed_or_published'
      and new_status = 'completed'
    )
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
    or (
      actor_role = 'designer'
      and old_status in ('proofing', 'ready_for_print')
    )
  ) then
    raise exception using
      errcode = '42501',
      message = 'CAMPAIGN_TRANSITION_NOT_AUTHORIZED';
  end if;

  if old_status = 'proofing' and new_status = 'ready_for_print' then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED';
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
) from public, anon, authenticated, service_role;
grant execute on function public.transition_campaign_status(
  uuid,
  uuid,
  public.campaign_status
) to authenticated;

alter table public.placements
  add constraint placements_organization_id_id_key unique (organization_id, id);

create table public.artwork_packages (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  placement_id uuid not null,
  requirement_summary text not null
    check (length(trim(requirement_summary)) between 1 and 2000),
  required_asset_count integer not null
    check (required_asset_count between 1 and 50),
  due_at timestamptz not null,
  requested_at timestamptz not null default now(),
  requested_by_membership_id uuid not null,
  current_version_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint artwork_packages_organization_placement_fk
    foreign key (organization_id, placement_id)
    references public.placements(organization_id, id),
  constraint artwork_packages_organization_requester_fk
    foreign key (organization_id, requested_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint artwork_packages_organization_placement_key
    unique (organization_id, placement_id),
  constraint artwork_packages_organization_id_key
    unique (organization_id, id)
);

create table public.artwork_versions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  artwork_package_id uuid not null,
  version_number integer not null
    check (version_number >= 1),
  submission_source text not null
    check (submission_source in (
      'staff_entered',
      'advertiser_supplied',
      'designer_created'
    )),
  submitted_by_membership_id uuid not null,
  submitted_at timestamptz not null default now(),
  notes text
    check (notes is null or length(trim(notes)) between 1 and 2000),
  created_at timestamptz not null default now(),
  constraint artwork_versions_organization_package_fk
    foreign key (organization_id, artwork_package_id)
    references public.artwork_packages(organization_id, id),
  constraint artwork_versions_organization_submitter_fk
    foreign key (organization_id, submitted_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint artwork_versions_organization_package_number_key
    unique (organization_id, artwork_package_id, version_number),
  constraint artwork_versions_organization_id_key
    unique (organization_id, id),
  constraint artwork_versions_current_package_key
    unique (organization_id, id, artwork_package_id)
);

create table public.artwork_assets (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  artwork_version_id uuid not null,
  asset_role text not null
    check (asset_role ~ '^[a-z][a-z0-9_]{0,79}$'),
  storage_bucket text not null
    check (
      length(storage_bucket) between 1 and 63
      and storage_bucket ~ '^[a-z0-9][a-z0-9_-]{0,62}$'
    ),
  storage_object_path text not null
    check (
      length(trim(storage_object_path)) between 1 and 1024
      and storage_object_path !~ '^/'
      and storage_object_path !~ '//'
      and storage_object_path !~ '(^|/)\.\.(/|$)'
    ),
  original_filename text not null
    check (
      length(trim(original_filename)) between 1 and 255
      and position('/' in original_filename) = 0
      and position(E'\\' in original_filename) = 0
    ),
  mime_type text not null
    check (mime_type in (
      'image/png',
      'image/jpeg',
      'image/webp',
      'image/svg+xml',
      'application/pdf'
    )),
  byte_size bigint not null
    check (byte_size between 1 and 104857600),
  sha256_checksum text
    check (
      sha256_checksum is null
      or sha256_checksum ~ '^[0-9a-f]{64}$'
    ),
  metadata jsonb not null default '{}'::jsonb
    check (
      jsonb_typeof(metadata) = 'object'
      and metadata - array[
        'width_px',
        'height_px',
        'page_count',
        'color_space'
      ] = '{}'::jsonb
    ),
  created_at timestamptz not null default now(),
  constraint artwork_assets_organization_version_fk
    foreign key (organization_id, artwork_version_id)
    references public.artwork_versions(organization_id, id),
  constraint artwork_assets_organization_version_object_key
    unique (
      organization_id,
      artwork_version_id,
      storage_bucket,
      storage_object_path
    )
);

alter table public.artwork_packages
  add constraint artwork_packages_current_version_fk
  foreign key (organization_id, current_version_id, id)
  references public.artwork_versions(
    organization_id,
    id,
    artwork_package_id
  );

create index artwork_packages_organization_due_idx
  on public.artwork_packages(organization_id, due_at);

create index artwork_packages_current_version_idx
  on public.artwork_packages(current_version_id)
  where current_version_id is not null;

create index artwork_versions_organization_package_created_idx
  on public.artwork_versions(
    organization_id,
    artwork_package_id,
    created_at desc
  );

create index artwork_assets_organization_version_idx
  on public.artwork_assets(organization_id, artwork_version_id);

create trigger artwork_packages_set_updated_at
before update on public.artwork_packages
for each row execute function public.set_updated_at();

create function public.reject_artwork_immutable_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_table_name = 'artwork_versions' then
    raise exception using
      errcode = '55000',
      message = 'ARTWORK_VERSION_IMMUTABLE';
  end if;

  raise exception using
    errcode = '55000',
    message = 'ARTWORK_ASSET_IMMUTABLE';
end
$$;

revoke all on function public.reject_artwork_immutable_mutation()
  from public, anon, authenticated;

create trigger artwork_versions_reject_mutation
before update or delete on public.artwork_versions
for each row execute function public.reject_artwork_immutable_mutation();

create trigger artwork_assets_reject_mutation
before update or delete on public.artwork_assets
for each row execute function public.reject_artwork_immutable_mutation();

alter table public.artwork_packages enable row level security;
alter table public.artwork_versions enable row level security;
alter table public.artwork_assets enable row level security;

create policy artwork_packages_select_authorized
on public.artwork_packages
for select
to authenticated
using (
  exists (
    select 1
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    join public.placements as placement
      on placement.organization_id = membership.organization_id
      and placement.id = artwork_packages.placement_id
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where membership.organization_id = artwork_packages.organization_id
      and membership.user_id = auth.uid()
      and membership.status = 'active'
      and (
        membership.role in (
          'owner',
          'administrator',
          'sales_manager',
          'designer'
        )
        or (
          membership.role = 'salesperson'
          and (
            membership.id = placement.assigned_membership_id
            or membership.id = opportunity.assigned_membership_id
          )
        )
      )
  )
);

create policy artwork_versions_select_authorized
on public.artwork_versions
for select
to authenticated
using (
  exists (
    select 1
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    join public.artwork_packages as package
      on package.organization_id = membership.organization_id
      and package.id = artwork_versions.artwork_package_id
    join public.placements as placement
      on placement.organization_id = package.organization_id
      and placement.id = package.placement_id
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where membership.organization_id = artwork_versions.organization_id
      and membership.user_id = auth.uid()
      and membership.status = 'active'
      and (
        membership.role in (
          'owner',
          'administrator',
          'sales_manager',
          'designer'
        )
        or (
          membership.role = 'salesperson'
          and (
            membership.id = placement.assigned_membership_id
            or membership.id = opportunity.assigned_membership_id
          )
        )
      )
  )
);

create policy artwork_assets_select_authorized
on public.artwork_assets
for select
to authenticated
using (
  exists (
    select 1
    from public.organization_memberships as membership
    join public.organizations as organization
      on organization.id = membership.organization_id
      and organization.status = 'active'
    join public.profiles as profile
      on profile.id = membership.user_id
      and profile.status = 'active'
      and profile.active_organization_id = membership.organization_id
    join public.artwork_versions as version
      on version.organization_id = membership.organization_id
      and version.id = artwork_assets.artwork_version_id
    join public.artwork_packages as package
      on package.organization_id = version.organization_id
      and package.id = version.artwork_package_id
    join public.placements as placement
      on placement.organization_id = package.organization_id
      and placement.id = package.placement_id
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where membership.organization_id = artwork_assets.organization_id
      and membership.user_id = auth.uid()
      and membership.status = 'active'
      and (
        membership.role in (
          'owner',
          'administrator',
          'sales_manager',
          'designer'
        )
        or (
          membership.role = 'salesperson'
          and (
            membership.id = placement.assigned_membership_id
            or membership.id = opportunity.assigned_membership_id
          )
        )
      )
  )
);

revoke all on public.artwork_packages, public.artwork_versions,
  public.artwork_assets from public, anon, authenticated;

grant select on public.artwork_packages, public.artwork_versions,
  public.artwork_assets to authenticated;

-- Keep the Artwork presentation query available without exposing authoritative
-- Storage locators or server-side integrity evidence through PostgREST.
revoke select on table public.artwork_assets from authenticated;

revoke select (
  storage_bucket,
  storage_object_path,
  sha256_checksum,
  created_at
) on table public.artwork_assets from authenticated;

grant select (
  id,
  organization_id,
  artwork_version_id,
  asset_role,
  original_filename,
  mime_type,
  byte_size,
  metadata
) on table public.artwork_assets to authenticated;

-- The legacy-read cutover intentionally removed direct Placement and
-- Opportunity reads. Keep Artwork presentation policies on the same exact
-- selected-workspace role matrix without restoring either table privilege.
-- This predicate must remain non-locking because PostgREST evaluates SELECT
-- policies in read-only transactions.
create function public.can_read_artwork_placement(
  p_org_id uuid,
  p_placement_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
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
      and placement.id = p_placement_id
    join public.opportunities as opportunity
      on opportunity.organization_id = placement.organization_id
      and opportunity.id = placement.opportunity_id
    where membership.organization_id = p_org_id
      and membership.user_id = auth.uid()
      and membership.status = 'active'
      and (
        membership.role in (
          'owner', 'administrator', 'sales_manager', 'designer'
        )
        or (
          membership.role = 'salesperson'
          and membership.id in (
            placement.assigned_membership_id,
            opportunity.assigned_membership_id
          )
        )
      )
  )
$$;

alter function public.can_read_artwork_placement(uuid, uuid)
  owner to postgres;
revoke all on function public.can_read_artwork_placement(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.can_read_artwork_placement(uuid, uuid)
  to authenticated;

drop policy if exists artwork_packages_select_authorized
  on public.artwork_packages;
create policy artwork_packages_select_authorized
on public.artwork_packages
for select
to authenticated
using (
  public.can_read_artwork_placement(
    artwork_packages.organization_id,
    artwork_packages.placement_id
  )
);

drop policy if exists artwork_versions_select_authorized
  on public.artwork_versions;
create policy artwork_versions_select_authorized
on public.artwork_versions
for select
to authenticated
using (
  exists (
    select 1
    from public.artwork_packages as package
    where package.organization_id = artwork_versions.organization_id
      and package.id = artwork_versions.artwork_package_id
      and public.can_read_artwork_placement(
        package.organization_id,
        package.placement_id
      )
  )
);

drop policy if exists artwork_assets_select_authorized
  on public.artwork_assets;
create policy artwork_assets_select_authorized
on public.artwork_assets
for select
to authenticated
using (
  exists (
    select 1
    from public.artwork_versions as version
    join public.artwork_packages as package
      on package.organization_id = version.organization_id
      and package.id = version.artwork_package_id
    where version.organization_id = artwork_assets.organization_id
      and version.id = artwork_assets.artwork_version_id
      and public.can_read_artwork_placement(
        package.organization_id,
        package.placement_id
      )
  )
);

drop policy if exists artwork_review_decisions_select_authorized
  on public.artwork_review_decisions;
create policy artwork_review_decisions_select_authorized
on public.artwork_review_decisions
for select
to authenticated
using (
  public.can_read_artwork_placement(
    artwork_review_decisions.organization_id,
    artwork_review_decisions.placement_id
  )
);

drop policy if exists artwork_print_ready_releases_select_authorized
  on public.artwork_print_ready_releases;
create policy artwork_print_ready_releases_select_authorized
on public.artwork_print_ready_releases
for select
to authenticated
using (
  public.can_read_artwork_placement(
    artwork_print_ready_releases.organization_id,
    artwork_print_ready_releases.placement_id
  )
);

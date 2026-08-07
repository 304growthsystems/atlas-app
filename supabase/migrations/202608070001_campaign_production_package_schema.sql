-- Phase E production-package evidence is finalized once and remains internal.
-- The artwork key permits tenant-safe child linkage without weakening the
-- accepted immutable source table.
alter table public.artwork_assets
  add constraint artwork_assets_organization_id_key
  unique (organization_id, id);

create table public.campaign_production_packages (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  campaign_production_release_id uuid not null,
  operation_id uuid not null,
  package_version integer not null,
  manifest_version text not null,
  manifest_json jsonb not null,
  manifest_sha256_checksum text not null,
  package_fingerprint_sha256_checksum text not null,
  asset_count integer not null,
  total_asset_bytes bigint not null,
  created_at timestamptz not null
    default pg_catalog.transaction_timestamp(),
  creating_membership_id uuid not null,
  constraint campaign_production_packages_organization_fk
    foreign key (organization_id)
    references public.organizations(id),
  constraint campaign_production_packages_release_campaign_fk
    foreign key (organization_id, campaign_id)
    references public.campaign_production_releases(
      organization_id,
      campaign_id
    ),
  constraint campaign_production_packages_release_id_fk
    foreign key (campaign_production_release_id)
    references public.campaign_production_releases(id),
  constraint campaign_production_packages_membership_fk
    foreign key (organization_id, creating_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint campaign_production_packages_release_key
    unique (organization_id, campaign_production_release_id),
  constraint campaign_production_packages_operation_key
    unique (organization_id, operation_id),
  constraint campaign_production_packages_organization_id_key
    unique (organization_id, id),
  constraint campaign_production_packages_package_version_check
    check (package_version = 1),
  constraint campaign_production_packages_manifest_version_check
    check (manifest_version = 'atlas.production-manifest.v1'),
  constraint campaign_production_packages_manifest_object_check
    check (pg_catalog.jsonb_typeof(manifest_json) = 'object'),
  constraint campaign_production_packages_manifest_checksum_check
    check (manifest_sha256_checksum ~ '^[0-9a-f]{64}$'),
  constraint campaign_production_packages_fingerprint_checksum_check
    check (package_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'),
  constraint campaign_production_packages_asset_count_check
    check (asset_count between 1 and 25000),
  constraint campaign_production_packages_total_asset_bytes_check
    check (total_asset_bytes > 0)
);

create table public.campaign_production_package_assets (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  campaign_production_package_id uuid not null,
  source_artwork_asset_id uuid not null,
  storage_object_id uuid not null,
  storage_object_version text not null,
  slot_sequence integer not null,
  asset_sequence integer not null,
  package_path text not null,
  sha256_checksum text not null,
  constraint campaign_production_package_assets_package_fk
    foreign key (organization_id, campaign_production_package_id)
    references public.campaign_production_packages(organization_id, id),
  constraint campaign_production_package_assets_source_asset_fk
    foreign key (organization_id, source_artwork_asset_id)
    references public.artwork_assets(organization_id, id),
  constraint campaign_production_package_assets_source_key
    unique (
      organization_id,
      campaign_production_package_id,
      source_artwork_asset_id
    ),
  constraint campaign_production_package_assets_path_key
    unique (
      organization_id,
      campaign_production_package_id,
      package_path
    ),
  constraint campaign_production_package_assets_sequence_key
    unique (
      organization_id,
      campaign_production_package_id,
      slot_sequence,
      asset_sequence
    ),
  constraint campaign_production_package_assets_storage_version_check
    check (
      storage_object_version = pg_catalog.btrim(storage_object_version)
      and pg_catalog.length(storage_object_version) between 1 and 255
    ),
  constraint campaign_production_package_assets_slot_sequence_check
    check (slot_sequence between 1 and 500),
  constraint campaign_production_package_assets_asset_sequence_check
    check (asset_sequence between 1 and 50),
  constraint campaign_production_package_assets_package_path_check
    check (
      package_path = pg_catalog.btrim(package_path)
      and pg_catalog.length(package_path) between 1 and 1024
      and package_path !~ '^/'
      and package_path !~ '//'
      and package_path !~ '(^|/)\.\.(/|$)'
      and package_path !~ '[[:cntrl:]]'
      and position(E'\\' in package_path) = 0
    ),
  constraint campaign_production_package_assets_checksum_check
    check (sha256_checksum ~ '^[0-9a-f]{64}$')
);

-- Future deterministic slot order: campaign_slots.identifier COLLATE "C".
-- Future deterministic order inside a slot:
-- artwork_assets.asset_role COLLATE "C", artwork_assets.id.
comment on column public.campaign_production_package_assets.slot_sequence is
  'Immutable future sequence from campaign_slots.identifier COLLATE "C".';
comment on column public.campaign_production_package_assets.asset_sequence is
  'Immutable future sequence from artwork_assets.asset_role COLLATE "C", then artwork_assets.id.';
comment on column public.campaign_production_package_assets.storage_object_version is
  'Exact opaque Storage objects.version observed at finalization; 255 characters accommodates the runtime text identifier without coupling to storage internals.';
comment on column public.campaign_production_package_assets.package_path is
  'Export-safe logical package path only; never the source Storage bucket or object path.';

create index campaign_production_packages_campaign_release_idx
  on public.campaign_production_packages(
    organization_id,
    campaign_id,
    campaign_production_release_id
  );

create index campaign_production_packages_membership_idx
  on public.campaign_production_packages(
    organization_id,
    creating_membership_id
  );

create index campaign_production_packages_release_id_idx
  on public.campaign_production_packages(campaign_production_release_id);

create index campaign_production_package_assets_source_asset_idx
  on public.campaign_production_package_assets(
    organization_id,
    source_artwork_asset_id
  );

comment on index public.campaign_production_packages_pkey is
  'Primary-key identity and exact production-package lookup.';
comment on index public.campaign_production_packages_release_key is
  'Enforces exactly one immutable package for an organization production release.';
comment on index public.campaign_production_packages_operation_key is
  'Enforces organization-scoped operation replay identity.';
comment on index public.campaign_production_packages_organization_id_key is
  'Provides the tenant-safe parent key used by package-asset evidence.';
comment on index public.campaign_production_packages_campaign_release_idx is
  'Supports organization campaign and release lookup plus release-FK maintenance.';
comment on index public.campaign_production_packages_membership_idx is
  'Supports tenant-safe creating-membership foreign-key maintenance.';
comment on index public.campaign_production_packages_release_id_idx is
  'Supports immutable production-release identity foreign-key maintenance.';
comment on index public.campaign_production_package_assets_pkey is
  'Primary-key identity and exact package-asset lookup.';
comment on index public.campaign_production_package_assets_source_key is
  'Prevents a source artwork asset from appearing twice in one package.';
comment on index public.campaign_production_package_assets_path_key is
  'Enforces package-local logical path uniqueness.';
comment on index public.campaign_production_package_assets_sequence_key is
  'Enforces and serves immutable package order by slot and asset sequence.';
comment on index public.campaign_production_package_assets_source_asset_idx is
  'Supports tenant-safe source-artwork foreign-key maintenance and lookup.';

-- Phase D already exposes a unique tenant-safe (organization_id, campaign_id)
-- release key and a UUID primary key. This insert guard binds those two FK
-- identities to the same immutable row without changing Phase D's frozen
-- unique/index inventory.
create function public.require_campaign_production_package_release_link()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from public.campaign_production_releases as release
    where release.organization_id = new.organization_id
      and release.campaign_id = new.campaign_id
      and release.id = new.campaign_production_release_id
  ) then
    raise exception using
      errcode = '23503',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_RELEASE_MISMATCH';
  end if;

  return new;
end
$$;

alter function public.require_campaign_production_package_release_link()
  owner to postgres;
revoke all on function public.require_campaign_production_package_release_link()
  from public, anon, authenticated, service_role;

create trigger campaign_production_packages_require_release_link
before insert on public.campaign_production_packages
for each row
execute function public.require_campaign_production_package_release_link();

create function public.reject_campaign_production_package_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_table_name = 'campaign_production_packages' then
    raise exception using
      errcode = '55000',
      message = 'CAMPAIGN_PRODUCTION_PACKAGE_IMMUTABLE';
  end if;

  raise exception using
    errcode = '55000',
    message = 'CAMPAIGN_PRODUCTION_PACKAGE_ASSET_IMMUTABLE';
end
$$;

alter function public.reject_campaign_production_package_mutation()
  owner to postgres;
revoke all on function public.reject_campaign_production_package_mutation()
  from public, anon, authenticated, service_role;

create trigger campaign_production_packages_reject_mutation
before update or delete on public.campaign_production_packages
for each row
execute function public.reject_campaign_production_package_mutation();

create trigger campaign_production_package_assets_reject_mutation
before update or delete on public.campaign_production_package_assets
for each row
execute function public.reject_campaign_production_package_mutation();

alter table public.campaign_production_packages owner to postgres;
alter table public.campaign_production_package_assets owner to postgres;
alter table public.campaign_production_packages enable row level security;
alter table public.campaign_production_package_assets enable row level security;

revoke all on public.campaign_production_packages,
  public.campaign_production_package_assets
from public, anon, authenticated, service_role;

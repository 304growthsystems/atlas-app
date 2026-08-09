-- Phase G1C makes Contact and Location Client-owned resources while retaining
-- the historical advertiser_* physical row stores for advertising compatibility.

alter table public.advertiser_contacts
  alter column advertiser_id drop not null,
  drop constraint advertiser_contacts_client_advertiser_match_check,
  add constraint advertiser_contacts_client_advertiser_match_check
    check (advertiser_id is null or advertiser_id = client_id),
  add constraint advertiser_contacts_organization_client_id_key
    unique (organization_id, client_id, id),
  add constraint advertiser_contacts_name_canonical_check check (
    name = pg_catalog.btrim(pg_catalog.normalize(name, 'NFKC'))
    and pg_catalog.char_length(name) between 1 and 160
    and name !~ '[<>[:cntrl:]]'
  ),
  add constraint advertiser_contacts_email_canonical_check check (
    email is null or (
      email = pg_catalog.btrim(email)
      and pg_catalog.char_length(email) between 3 and 254
      and email !~ '[<>[:cntrl:][:space:]]'
      and pg_catalog.char_length(email)
        - pg_catalog.char_length(pg_catalog.replace(email, '@', '')) = 1
    )
  ),
  add constraint advertiser_contacts_phone_canonical_check check (
    phone is null or (
      phone = pg_catalog.btrim(pg_catalog.normalize(phone, 'NFKC'))
      and pg_catalog.char_length(phone) between 1 and 40
      and phone !~ '[<>[:cntrl:]]'
    )
  );

alter table public.advertiser_locations
  alter column advertiser_id drop not null,
  drop constraint advertiser_locations_client_advertiser_match_check,
  add constraint advertiser_locations_client_advertiser_match_check
    check (advertiser_id is null or advertiser_id = client_id),
  add constraint advertiser_locations_organization_client_id_key
    unique (organization_id, client_id, id),
  add constraint advertiser_locations_address_canonical_check check (
    address_line_1 = pg_catalog.btrim(
      pg_catalog.normalize(address_line_1, 'NFKC')
    )
    and pg_catalog.char_length(address_line_1) between 1 and 200
    and address_line_1 !~ '[<>[:cntrl:]]'
    and (
      address_line_2 is null or (
        address_line_2 = pg_catalog.btrim(
          pg_catalog.normalize(address_line_2, 'NFKC')
        )
        and pg_catalog.char_length(address_line_2) between 1 and 200
        and address_line_2 !~ '[<>[:cntrl:]]'
      )
    )
    and city = pg_catalog.btrim(pg_catalog.normalize(city, 'NFKC'))
    and pg_catalog.char_length(city) between 1 and 100
    and city !~ '[<>[:cntrl:]]'
    and state = pg_catalog.btrim(pg_catalog.normalize(state, 'NFKC'))
    and pg_catalog.char_length(state) between 1 and 100
    and state !~ '[<>[:cntrl:]]'
    and postal_code = pg_catalog.btrim(
      pg_catalog.normalize(postal_code, 'NFKC')
    )
    and pg_catalog.char_length(postal_code) between 1 and 20
    and postal_code !~ '[<>[:cntrl:]]'
  );

drop index public.one_primary_contact;
create unique index one_primary_client_contact
  on public.advertiser_contacts(organization_id, client_id)
  where is_primary and status = 'active';
create index advertiser_contacts_client_active_idx
  on public.advertiser_contacts(organization_id, client_id, status, id);

drop index public.one_primary_location;
create unique index one_primary_client_location
  on public.advertiser_locations(organization_id, client_id)
  where is_primary and status = 'active';
create index advertiser_locations_client_active_idx
  on public.advertiser_locations(organization_id, client_id, status, id);

create table public.client_contact_purposes (
  organization_id uuid not null,
  client_id uuid not null,
  contact_id uuid not null,
  purpose text not null,
  added_by_membership_id uuid,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_contact_purposes_pkey
    primary key (organization_id, contact_id, purpose),
  constraint client_contact_purposes_contact_fk
    foreign key (organization_id, client_id, contact_id)
    references public.advertiser_contacts(organization_id, client_id, id),
  constraint client_contact_purposes_actor_fk
    foreign key (organization_id, added_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_contact_purposes_taxonomy_check check (
    purpose in ('primary', 'billing', 'service', 'advertising')
  )
);

create unique index one_primary_contact_purpose_per_client
  on public.client_contact_purposes(organization_id, client_id)
  where purpose = 'primary';
create index client_contact_purposes_client_purpose_idx
  on public.client_contact_purposes(
    organization_id, client_id, purpose, contact_id
  );

create table public.client_location_purposes (
  organization_id uuid not null,
  client_id uuid not null,
  location_id uuid not null,
  purpose text not null,
  added_by_membership_id uuid,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_location_purposes_pkey
    primary key (organization_id, location_id, purpose),
  constraint client_location_purposes_location_fk
    foreign key (organization_id, client_id, location_id)
    references public.advertiser_locations(organization_id, client_id, id),
  constraint client_location_purposes_actor_fk
    foreign key (organization_id, added_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_location_purposes_taxonomy_check check (
    purpose in ('primary', 'billing', 'mailing', 'service')
  )
);

create unique index one_primary_location_purpose_per_client
  on public.client_location_purposes(organization_id, client_id)
  where purpose = 'primary';
create index client_location_purposes_client_purpose_idx
  on public.client_location_purposes(
    organization_id, client_id, purpose, location_id
  );

comment on table public.client_contact_purposes is
  'Closed, normalized current purposes for Client-owned Contacts. A null actor is reserved for the G1C legacy-primary backfill.';
comment on table public.client_location_purposes is
  'Closed, normalized current purposes for Client-owned Locations. A null actor is reserved for the G1C legacy-primary backfill.';

insert into public.client_contact_purposes(
  organization_id, client_id, contact_id, purpose
)
select organization_id, client_id, id, 'primary'
from public.advertiser_contacts
where is_primary and status = 'active'
on conflict do nothing;

insert into public.client_location_purposes(
  organization_id, client_id, location_id, purpose
)
select organization_id, client_id, id, 'primary'
from public.advertiser_locations
where is_primary and status = 'active'
on conflict do nothing;

create table public.client_contact_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  client_id uuid not null,
  contact_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null,
  previous_values jsonb,
  new_values jsonb,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_contact_events_client_fk
    foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint client_contact_events_contact_fk
    foreign key (organization_id, client_id, contact_id)
    references public.advertiser_contacts(organization_id, client_id, id),
  constraint client_contact_events_actor_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_contact_events_lineage_key
    unique (organization_id, client_id, contact_id, id),
  constraint client_contact_events_type_check check (
    event_type in (
      'created', 'updated', 'purpose_added', 'purpose_removed',
      'primary_changed', 'archived'
    )
  ),
  constraint client_contact_events_values_check check (
    (previous_values is null
      or pg_catalog.jsonb_typeof(previous_values) = 'object')
    and (new_values is null
      or pg_catalog.jsonb_typeof(new_values) = 'object')
  )
);

create table public.client_contact_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  client_id uuid not null,
  contact_id uuid not null,
  operation_type text not null,
  request_fingerprint_sha256_checksum text not null,
  contact_event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_contact_operations_pkey
    primary key (organization_id, operation_id),
  constraint client_contact_operations_contact_fk
    foreign key (organization_id, client_id, contact_id)
    references public.advertiser_contacts(organization_id, client_id, id),
  constraint client_contact_operations_event_fk
    foreign key (organization_id, client_id, contact_id, contact_event_id)
    references public.client_contact_events(
      organization_id, client_id, contact_id, id
    ),
  constraint client_contact_operations_type_check check (
    operation_type in (
      'create_contact', 'update_contact', 'archive_contact',
      'add_contact_purpose', 'remove_contact_purpose',
      'set_primary_contact'
    )
  ),
  constraint client_contact_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint client_contact_operations_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  )
);

create unique index client_contact_operations_event_key
  on public.client_contact_operations(contact_event_id);
create index client_contact_events_client_created_idx
  on public.client_contact_events(organization_id, client_id, created_at, id);
create index client_contact_operations_client_created_idx
  on public.client_contact_operations(organization_id, client_id, created_at);

create table public.client_location_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  client_id uuid not null,
  location_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null,
  previous_values jsonb,
  new_values jsonb,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_location_events_client_fk
    foreign key (organization_id, client_id)
    references public.clients(organization_id, id),
  constraint client_location_events_location_fk
    foreign key (organization_id, client_id, location_id)
    references public.advertiser_locations(organization_id, client_id, id),
  constraint client_location_events_actor_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint client_location_events_lineage_key
    unique (organization_id, client_id, location_id, id),
  constraint client_location_events_type_check check (
    event_type in (
      'created', 'updated', 'purpose_added', 'purpose_removed',
      'primary_changed', 'archived'
    )
  ),
  constraint client_location_events_values_check check (
    (previous_values is null
      or pg_catalog.jsonb_typeof(previous_values) = 'object')
    and (new_values is null
      or pg_catalog.jsonb_typeof(new_values) = 'object')
  )
);

create table public.client_location_operations (
  organization_id uuid not null,
  operation_id uuid not null,
  client_id uuid not null,
  location_id uuid not null,
  operation_type text not null,
  request_fingerprint_sha256_checksum text not null,
  location_event_id uuid not null,
  result_snapshot jsonb not null,
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint client_location_operations_pkey
    primary key (organization_id, operation_id),
  constraint client_location_operations_location_fk
    foreign key (organization_id, client_id, location_id)
    references public.advertiser_locations(organization_id, client_id, id),
  constraint client_location_operations_event_fk
    foreign key (organization_id, client_id, location_id, location_event_id)
    references public.client_location_events(
      organization_id, client_id, location_id, id
    ),
  constraint client_location_operations_type_check check (
    operation_type in (
      'create_location', 'update_location', 'archive_location',
      'add_location_purpose', 'remove_location_purpose',
      'set_primary_location'
    )
  ),
  constraint client_location_operations_fingerprint_check check (
    request_fingerprint_sha256_checksum ~ '^[0-9a-f]{64}$'
  ),
  constraint client_location_operations_snapshot_check check (
    pg_catalog.jsonb_typeof(result_snapshot) = 'object'
  )
);

create unique index client_location_operations_event_key
  on public.client_location_operations(location_event_id);
create index client_location_events_client_created_idx
  on public.client_location_events(organization_id, client_id, created_at, id);
create index client_location_operations_client_created_idx
  on public.client_location_operations(organization_id, client_id, created_at);

create function public.reject_client_resource_evidence_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000', message = 'CLIENT_RESOURCE_EVIDENCE_IMMUTABLE';
end
$$;

create trigger client_contact_events_reject_mutation
before update or delete on public.client_contact_events
for each row execute function public.reject_client_resource_evidence_mutation();
create trigger client_contact_operations_reject_mutation
before update or delete on public.client_contact_operations
for each row execute function public.reject_client_resource_evidence_mutation();
create trigger client_location_events_reject_mutation
before update or delete on public.client_location_events
for each row execute function public.reject_client_resource_evidence_mutation();
create trigger client_location_operations_reject_mutation
before update or delete on public.client_location_operations
for each row execute function public.reject_client_resource_evidence_mutation();

alter table public.client_contact_purposes owner to postgres;
alter table public.client_location_purposes owner to postgres;
alter table public.client_contact_events owner to postgres;
alter table public.client_contact_operations owner to postgres;
alter table public.client_location_events owner to postgres;
alter table public.client_location_operations owner to postgres;

alter table public.client_contact_purposes enable row level security;
alter table public.client_location_purposes enable row level security;
alter table public.client_contact_events enable row level security;
alter table public.client_contact_operations enable row level security;
alter table public.client_location_events enable row level security;
alter table public.client_location_operations enable row level security;

revoke all on table
  public.advertisers,
  public.advertiser_contacts,
  public.advertiser_locations,
  public.opportunities,
  public.client_contact_purposes,
  public.client_location_purposes,
  public.client_contact_events,
  public.client_contact_operations,
  public.client_location_events,
  public.client_location_operations
from public, anon, authenticated, service_role;

create function public.canonical_client_contact_name(p_value text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_value text := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
begin
  if v_value is null
    or pg_catalog.char_length(v_value) not between 1 and 160
    or v_value ~ '[<>[:cntrl:]]'
  then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

create function public.canonical_client_contact_email(p_value text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_value text := pg_catalog.btrim(p_value);
  v_local text;
  v_domain text;
begin
  if v_value is null or v_value = '' then return null; end if;
  if pg_catalog.char_length(v_value) > 254
    or v_value ~ '[<>[:cntrl:][:space:]]'
    or pg_catalog.char_length(v_value)
      - pg_catalog.char_length(pg_catalog.replace(v_value, '@', '')) <> 1
  then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_EMAIL';
  end if;
  v_local := pg_catalog.split_part(v_value, '@', 1);
  v_domain := pg_catalog.split_part(v_value, '@', 2);
  if pg_catalog.char_length(v_local) not between 1 and 64
    or pg_catalog.char_length(v_domain) not between 1 and 253
    or v_local like '.%' or v_local like '%.' or v_local like '%..%'
    or position('.' in v_domain) = 0
    or exists (
      select 1
      from pg_catalog.unnest(pg_catalog.string_to_array(v_domain, '.')) as label
      where pg_catalog.char_length(label) not between 1 and 63
        or label !~ '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$'
    )
  then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_EMAIL';
  end if;
  return v_value;
end
$$;

create function public.canonical_client_contact_phone(p_value text)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_value text := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
begin
  if v_value is null or v_value = '' then return null; end if;
  if pg_catalog.char_length(v_value) > 40 or v_value ~ '[<>[:cntrl:]]' then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_PHONE';
  end if;
  return v_value;
end
$$;

create function public.canonical_client_location_text(
  p_value text,
  p_maximum integer,
  p_nullable boolean default false
)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_value text := pg_catalog.btrim(pg_catalog.normalize(p_value, 'NFKC'));
begin
  if v_value is null or v_value = '' then
    if p_nullable then return null; end if;
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  if p_maximum is null or p_maximum < 1
    or pg_catalog.char_length(v_value) > p_maximum
    or v_value ~ '[<>[:cntrl:]]'
  then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  return v_value;
end
$$;

create function public.canonical_client_contact_purposes(p_purposes text[])
returns text[]
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_result text[];
begin
  if p_purposes is null
    or exists (
      select 1 from pg_catalog.unnest(p_purposes) as purpose
      where purpose is null
        or purpose not in ('primary', 'billing', 'service', 'advertising')
    )
    or pg_catalog.cardinality(p_purposes) <> (
      select pg_catalog.count(distinct purpose)
      from pg_catalog.unnest(p_purposes) as purpose
    )
  then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_PURPOSE_INVALID';
  end if;
  select coalesce(pg_catalog.array_agg(purpose order by ordering), '{}'::text[])
  into v_result
  from (
    select purpose, case purpose
      when 'primary' then 1 when 'billing' then 2
      when 'service' then 3 else 4 end as ordering
    from pg_catalog.unnest(p_purposes) as purpose
  ) as ordered;
  return v_result;
end
$$;

create function public.canonical_client_location_purposes(p_purposes text[])
returns text[]
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_result text[];
begin
  if p_purposes is null
    or exists (
      select 1 from pg_catalog.unnest(p_purposes) as purpose
      where purpose is null
        or purpose not in ('primary', 'billing', 'mailing', 'service')
    )
    or pg_catalog.cardinality(p_purposes) <> (
      select pg_catalog.count(distinct purpose)
      from pg_catalog.unnest(p_purposes) as purpose
    )
  then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_PURPOSE_INVALID';
  end if;
  select coalesce(pg_catalog.array_agg(purpose order by ordering), '{}'::text[])
  into v_result
  from (
    select purpose, case purpose
      when 'primary' then 1 when 'billing' then 2
      when 'mailing' then 3 else 4 end as ordering
    from pg_catalog.unnest(p_purposes) as purpose
  ) as ordered;
  return v_result;
end
$$;

create function public.client_contact_result_snapshot(
  p_org_id uuid, p_client_id uuid, p_contact_id uuid
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'contact_id', contact.id,
    'status', contact.status,
    'purposes', coalesce((
      select pg_catalog.jsonb_agg(purpose.purpose order by case purpose.purpose
        when 'primary' then 1 when 'billing' then 2
        when 'service' then 3 else 4 end)
      from public.client_contact_purposes as purpose
      where purpose.organization_id = contact.organization_id
        and purpose.client_id = contact.client_id
        and purpose.contact_id = contact.id
    ), '[]'::jsonb),
    'is_primary', contact.is_primary,
    'updated_at', contact.updated_at
  )
  from public.advertiser_contacts as contact
  where contact.organization_id = p_org_id
    and contact.client_id = p_client_id
    and contact.id = p_contact_id
$$;

create function public.client_location_result_snapshot(
  p_org_id uuid, p_client_id uuid, p_location_id uuid
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'location_id', location.id,
    'status', location.status,
    'purposes', coalesce((
      select pg_catalog.jsonb_agg(purpose.purpose order by case purpose.purpose
        when 'primary' then 1 when 'billing' then 2
        when 'mailing' then 3 else 4 end)
      from public.client_location_purposes as purpose
      where purpose.organization_id = location.organization_id
        and purpose.client_id = location.client_id
        and purpose.location_id = location.id
    ), '[]'::jsonb),
    'is_primary', location.is_primary,
    'updated_at', location.updated_at
  )
  from public.advertiser_locations as location
  where location.organization_id = p_org_id
    and location.client_id = p_client_id
    and location.id = p_location_id
$$;

create function public.client_contact_result_from_snapshot(
  p_snapshot jsonb, p_replayed boolean
)
returns table(
  contact_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language sql
immutable
security definer
set search_path = ''
as $$
  select
    (p_snapshot ->> 'contact_id')::uuid,
    p_snapshot ->> 'status',
    coalesce(array(
      select value from pg_catalog.jsonb_array_elements_text(
        p_snapshot -> 'purposes'
      ) as value
    ), '{}'::text[]),
    (p_snapshot ->> 'is_primary')::boolean,
    (p_snapshot ->> 'updated_at')::timestamptz,
    p_replayed
$$;

create function public.client_location_result_from_snapshot(
  p_snapshot jsonb, p_replayed boolean
)
returns table(
  location_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language sql
immutable
security definer
set search_path = ''
as $$
  select
    (p_snapshot ->> 'location_id')::uuid,
    p_snapshot ->> 'status',
    coalesce(array(
      select value from pg_catalog.jsonb_array_elements_text(
        p_snapshot -> 'purposes'
      ) as value
    ), '{}'::text[]),
    (p_snapshot ->> 'is_primary')::boolean,
    (p_snapshot ->> 'updated_at')::timestamptz,
    p_replayed
$$;

create function public.claim_client_contact_operation(
  p_org_id uuid, p_operation_id uuid, p_operation_type text,
  p_request_fingerprint text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operation public.client_contact_operations;
begin
  if p_operation_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'atlas_client_contact_operation:' || p_org_id::text || ':'
      || p_operation_id::text, 0
  ));
  select operation.* into v_operation
  from public.client_contact_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;
  if found then
    if v_operation.operation_type is distinct from p_operation_type
      or v_operation.request_fingerprint_sha256_checksum
        is distinct from p_request_fingerprint
    then
      raise exception using
        errcode = '55000', message = 'CLIENT_CONTACT_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.claim_client_location_operation(
  p_org_id uuid, p_operation_id uuid, p_operation_type text,
  p_request_fingerprint text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operation public.client_location_operations;
begin
  if p_operation_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'atlas_client_location_operation:' || p_org_id::text || ':'
      || p_operation_id::text, 0
  ));
  select operation.* into v_operation
  from public.client_location_operations as operation
  where operation.organization_id = p_org_id
    and operation.operation_id = p_operation_id;
  if found then
    if v_operation.operation_type is distinct from p_operation_type
      or v_operation.request_fingerprint_sha256_checksum
        is distinct from p_request_fingerprint
    then
      raise exception using
        errcode = '55000', message = 'CLIENT_LOCATION_OPERATION_CONFLICT';
    end if;
    return v_operation.result_snapshot;
  end if;
  return null;
end
$$;

create function public.finish_client_contact_operation(
  p_org_id uuid, p_operation_id uuid, p_operation_type text,
  p_request_fingerprint text, p_client_id uuid, p_contact_id uuid,
  p_actor_membership_id uuid, p_event_type text,
  p_previous_values jsonb, p_new_values jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_id uuid;
  v_snapshot jsonb;
begin
  insert into public.client_contact_events(
    organization_id, client_id, contact_id, actor_membership_id,
    event_type, previous_values, new_values
  ) values (
    p_org_id, p_client_id, p_contact_id, p_actor_membership_id,
    p_event_type, p_previous_values, p_new_values
  ) returning id into v_event_id;
  v_snapshot := public.client_contact_result_snapshot(
    p_org_id, p_client_id, p_contact_id
  );
  insert into public.client_contact_operations(
    organization_id, operation_id, client_id, contact_id, operation_type,
    request_fingerprint_sha256_checksum, contact_event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, p_client_id, p_contact_id, p_operation_type,
    p_request_fingerprint, v_event_id, v_snapshot
  );
  return v_snapshot;
end
$$;

create function public.finish_client_location_operation(
  p_org_id uuid, p_operation_id uuid, p_operation_type text,
  p_request_fingerprint text, p_client_id uuid, p_location_id uuid,
  p_actor_membership_id uuid, p_event_type text,
  p_previous_values jsonb, p_new_values jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_id uuid;
  v_snapshot jsonb;
begin
  insert into public.client_location_events(
    organization_id, client_id, location_id, actor_membership_id,
    event_type, previous_values, new_values
  ) values (
    p_org_id, p_client_id, p_location_id, p_actor_membership_id,
    p_event_type, p_previous_values, p_new_values
  ) returning id into v_event_id;
  v_snapshot := public.client_location_result_snapshot(
    p_org_id, p_client_id, p_location_id
  );
  insert into public.client_location_operations(
    organization_id, operation_id, client_id, location_id, operation_type,
    request_fingerprint_sha256_checksum, location_event_id, result_snapshot
  ) values (
    p_org_id, p_operation_id, p_client_id, p_location_id, p_operation_type,
    p_request_fingerprint, v_event_id, v_snapshot
  );
  return v_snapshot;
end
$$;

create function public.create_client_contact(
  p_org_id uuid,
  p_client_id uuid,
  p_operation_id uuid,
  p_name text,
  p_email text default null,
  p_phone text default null,
  p_purposes text[] default '{}'::text[]
)
returns table(
  contact_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_name text;
  v_email text;
  v_phone text;
  v_purposes text[];
  v_fingerprint text;
  v_snapshot jsonb;
  v_contact_id uuid;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  v_name := public.canonical_client_contact_name(p_name);
  v_email := public.canonical_client_contact_email(p_email);
  v_phone := public.canonical_client_contact_phone(p_phone);
  v_purposes := public.canonical_client_contact_purposes(p_purposes);
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-contact-command.v1', 'create_contact', p_client_id,
      v_name, v_email, v_phone, pg_catalog.to_jsonb(v_purposes)
    )
  );
  v_snapshot := public.claim_client_contact_operation(
    p_org_id, p_operation_id, 'create_contact', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_contact_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client
  from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_CLIENT_NOT_ACTIVE';
  end if;
  insert into public.advertiser_contacts(
    organization_id, client_id, advertiser_id, name, email, phone, is_primary
  ) values (
    p_org_id, p_client_id, null, v_name, v_email, v_phone,
    'primary' = any(v_purposes)
  ) returning id into v_contact_id;
  insert into public.client_contact_purposes(
    organization_id, client_id, contact_id, purpose, added_by_membership_id
  )
  select p_org_id, p_client_id, v_contact_id, purpose,
    v_actor.actor_membership_id
  from pg_catalog.unnest(v_purposes) as purpose;
  v_snapshot := public.finish_client_contact_operation(
    p_org_id, p_operation_id, 'create_contact', v_fingerprint,
    p_client_id, v_contact_id, v_actor.actor_membership_id, 'created', null,
    pg_catalog.jsonb_build_object(
      'name', v_name, 'email', v_email, 'phone', v_phone,
      'purposes', pg_catalog.to_jsonb(v_purposes)
    )
  );
  return query select *
  from public.client_contact_result_from_snapshot(v_snapshot, false);
exception
  when unique_violation then
    raise exception using
      errcode = '23505', message = 'CLIENT_CONTACT_PRIMARY_CONFLICT';
end
$$;

create function public.update_client_contact(
  p_org_id uuid,
  p_client_id uuid,
  p_contact_id uuid,
  p_operation_id uuid,
  p_name text,
  p_email text default null,
  p_phone text default null
)
returns table(
  contact_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_contact public.advertiser_contacts;
  v_name text;
  v_email text;
  v_phone text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_contact_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  v_name := public.canonical_client_contact_name(p_name);
  v_email := public.canonical_client_contact_email(p_email);
  v_phone := public.canonical_client_contact_phone(p_phone);
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-contact-command.v1', 'update_contact', p_client_id,
      p_contact_id, v_name, v_email, v_phone
    )
  );
  v_snapshot := public.claim_client_contact_operation(
    p_org_id, p_operation_id, 'update_contact', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_contact_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_CLIENT_NOT_ACTIVE';
  end if;
  select contact.* into v_contact from public.advertiser_contacts as contact
  where contact.organization_id = p_org_id
    and contact.client_id = p_client_id and contact.id = p_contact_id
    and contact.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_NOT_FOUND';
  end if;
  if (v_contact.name, v_contact.email, v_contact.phone)
      is not distinct from (v_name, v_email, v_phone)
  then
    raise exception using errcode = '55000', message = 'CLIENT_CONTACT_NO_CHANGE';
  end if;
  update public.advertiser_contacts as contact
  set name = v_name, email = v_email, phone = v_phone
  where contact.id = p_contact_id;
  v_snapshot := public.finish_client_contact_operation(
    p_org_id, p_operation_id, 'update_contact', v_fingerprint,
    p_client_id, p_contact_id, v_actor.actor_membership_id, 'updated',
    pg_catalog.jsonb_build_object(
      'name', v_contact.name, 'email', v_contact.email,
      'phone', v_contact.phone
    ),
    pg_catalog.jsonb_build_object(
      'name', v_name, 'email', v_email, 'phone', v_phone
    )
  );
  return query select *
  from public.client_contact_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.add_client_contact_purpose(
  p_org_id uuid, p_client_id uuid, p_contact_id uuid,
  p_operation_id uuid, p_purpose text
)
returns table(
  contact_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_contact public.advertiser_contacts;
  v_purpose text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_contact_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  v_purpose := (public.canonical_client_contact_purposes(array[p_purpose]))[1];
  if v_purpose = 'primary' then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_PRIMARY_COMMAND_REQUIRED';
  end if;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-contact-command.v1', 'add_contact_purpose',
      p_client_id, p_contact_id, v_purpose
    )
  );
  v_snapshot := public.claim_client_contact_operation(
    p_org_id, p_operation_id, 'add_contact_purpose', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_contact_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_CLIENT_NOT_ACTIVE';
  end if;
  select contact.* into v_contact from public.advertiser_contacts as contact
  where contact.organization_id = p_org_id
    and contact.client_id = p_client_id and contact.id = p_contact_id
    and contact.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_NOT_FOUND';
  end if;
  if exists (
    select 1 from public.client_contact_purposes as purpose
    where purpose.organization_id = p_org_id
      and purpose.contact_id = p_contact_id and purpose.purpose = v_purpose
  ) then
    raise exception using errcode = '55000', message = 'CLIENT_CONTACT_NO_CHANGE';
  end if;
  insert into public.client_contact_purposes(
    organization_id, client_id, contact_id, purpose, added_by_membership_id
  ) values (
    p_org_id, p_client_id, p_contact_id, v_purpose,
    v_actor.actor_membership_id
  );
  v_snapshot := public.finish_client_contact_operation(
    p_org_id, p_operation_id, 'add_contact_purpose', v_fingerprint,
    p_client_id, p_contact_id, v_actor.actor_membership_id, 'purpose_added',
    null, pg_catalog.jsonb_build_object('purpose', v_purpose)
  );
  return query select *
  from public.client_contact_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.remove_client_contact_purpose(
  p_org_id uuid, p_client_id uuid, p_contact_id uuid,
  p_operation_id uuid, p_purpose text
)
returns table(
  contact_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_contact public.advertiser_contacts;
  v_purpose text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_contact_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  v_purpose := (public.canonical_client_contact_purposes(array[p_purpose]))[1];
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-contact-command.v1', 'remove_contact_purpose',
      p_client_id, p_contact_id, v_purpose
    )
  );
  v_snapshot := public.claim_client_contact_operation(
    p_org_id, p_operation_id, 'remove_contact_purpose', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_contact_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_CLIENT_NOT_ACTIVE';
  end if;
  select contact.* into v_contact from public.advertiser_contacts as contact
  where contact.organization_id = p_org_id
    and contact.client_id = p_client_id and contact.id = p_contact_id
    and contact.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_NOT_FOUND';
  end if;
  if v_purpose = 'primary' and exists (
    select 1 from public.advertisers as advertiser
    where advertiser.organization_id = p_org_id and advertiser.id = p_client_id
  ) then
    raise exception using
      errcode = '55000', message = 'CLIENT_CONTACT_PRIMARY_COMPATIBILITY_BLOCK';
  end if;
  delete from public.client_contact_purposes as purpose
  where purpose.organization_id = p_org_id
    and purpose.contact_id = p_contact_id and purpose.purpose = v_purpose;
  if not found then
    raise exception using errcode = '55000', message = 'CLIENT_CONTACT_NO_CHANGE';
  end if;
  if v_purpose = 'primary' then
    update public.advertiser_contacts as contact set is_primary = false
    where contact.id = p_contact_id;
  end if;
  v_snapshot := public.finish_client_contact_operation(
    p_org_id, p_operation_id, 'remove_contact_purpose', v_fingerprint,
    p_client_id, p_contact_id, v_actor.actor_membership_id, 'purpose_removed',
    pg_catalog.jsonb_build_object('purpose', v_purpose), null
  );
  return query select *
  from public.client_contact_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.set_client_primary_contact(
  p_org_id uuid, p_client_id uuid, p_contact_id uuid, p_operation_id uuid
)
returns table(
  contact_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_target public.advertiser_contacts;
  v_previous_id uuid;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_contact_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-contact-command.v1', 'set_primary_contact',
      p_client_id, p_contact_id
    )
  );
  v_snapshot := public.claim_client_contact_operation(
    p_org_id, p_operation_id, 'set_primary_contact', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_contact_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_CLIENT_NOT_ACTIVE';
  end if;
  select contact.* into v_target from public.advertiser_contacts as contact
  where contact.organization_id = p_org_id
    and contact.client_id = p_client_id and contact.id = p_contact_id
    and contact.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_NOT_FOUND';
  end if;
  if v_target.advertiser_id is null and exists (
    select 1 from public.advertisers as advertiser
    where advertiser.organization_id = p_org_id and advertiser.id = p_client_id
  ) then
    raise exception using
      errcode = '55000', message = 'CLIENT_CONTACT_PRIMARY_COMPATIBILITY_BLOCK';
  end if;
  select contact.id into v_previous_id
  from public.advertiser_contacts as contact
  where contact.organization_id = p_org_id
    and contact.client_id = p_client_id and contact.is_primary
    and contact.status = 'active'
  for update;
  if v_previous_id = p_contact_id then
    raise exception using errcode = '55000', message = 'CLIENT_CONTACT_NO_CHANGE';
  end if;
  if v_previous_id is not null then
    update public.advertiser_contacts as contact set is_primary = false
    where contact.id = v_previous_id;
    delete from public.client_contact_purposes as purpose
    where purpose.organization_id = p_org_id
      and purpose.contact_id = v_previous_id and purpose.purpose = 'primary';
  end if;
  update public.advertiser_contacts as contact set is_primary = true
  where contact.id = p_contact_id;
  insert into public.client_contact_purposes(
    organization_id, client_id, contact_id, purpose, added_by_membership_id
  ) values (
    p_org_id, p_client_id, p_contact_id, 'primary',
    v_actor.actor_membership_id
  );
  v_snapshot := public.finish_client_contact_operation(
    p_org_id, p_operation_id, 'set_primary_contact', v_fingerprint,
    p_client_id, p_contact_id, v_actor.actor_membership_id, 'primary_changed',
    pg_catalog.jsonb_build_object('primary_contact_id', v_previous_id),
    pg_catalog.jsonb_build_object('primary_contact_id', p_contact_id)
  );
  return query select *
  from public.client_contact_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.archive_client_contact(
  p_org_id uuid, p_client_id uuid, p_contact_id uuid, p_operation_id uuid
)
returns table(
  contact_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_contact public.advertiser_contacts;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_contact_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-contact-command.v1', 'archive_contact',
      p_client_id, p_contact_id
    )
  );
  v_snapshot := public.claim_client_contact_operation(
    p_org_id, p_operation_id, 'archive_contact', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_contact_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_CLIENT_NOT_ACTIVE';
  end if;
  select contact.* into v_contact from public.advertiser_contacts as contact
  where contact.organization_id = p_org_id
    and contact.client_id = p_client_id and contact.id = p_contact_id
    and contact.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_NOT_FOUND';
  end if;
  if v_contact.is_primary then
    raise exception using
      errcode = '55000', message = 'CLIENT_CONTACT_PRIMARY_ARCHIVE_BLOCK';
  end if;
  update public.advertiser_contacts as contact set status = 'archived'
  where contact.id = p_contact_id;
  v_snapshot := public.finish_client_contact_operation(
    p_org_id, p_operation_id, 'archive_contact', v_fingerprint,
    p_client_id, p_contact_id, v_actor.actor_membership_id, 'archived',
    pg_catalog.jsonb_build_object('status', 'active'),
    pg_catalog.jsonb_build_object('status', 'archived')
  );
  return query select *
  from public.client_contact_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.create_client_location(
  p_org_id uuid,
  p_client_id uuid,
  p_operation_id uuid,
  p_address_line_1 text,
  p_address_line_2 text,
  p_city text,
  p_state text,
  p_postal_code text,
  p_purposes text[] default '{}'::text[]
)
returns table(
  location_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_address_line_1 text;
  v_address_line_2 text;
  v_city text;
  v_state text;
  v_postal_code text;
  v_purposes text[];
  v_fingerprint text;
  v_snapshot jsonb;
  v_location_id uuid;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  v_address_line_1 := public.canonical_client_location_text(
    p_address_line_1, 200
  );
  v_address_line_2 := public.canonical_client_location_text(
    p_address_line_2, 200, true
  );
  v_city := public.canonical_client_location_text(p_city, 100);
  v_state := public.canonical_client_location_text(p_state, 100);
  v_postal_code := public.canonical_client_location_text(p_postal_code, 20);
  v_purposes := public.canonical_client_location_purposes(p_purposes);
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-location-command.v1', 'create_location', p_client_id,
      v_address_line_1, v_address_line_2, v_city, v_state, v_postal_code,
      pg_catalog.to_jsonb(v_purposes)
    )
  );
  v_snapshot := public.claim_client_location_operation(
    p_org_id, p_operation_id, 'create_location', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_location_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_CLIENT_NOT_ACTIVE';
  end if;
  insert into public.advertiser_locations(
    organization_id, client_id, advertiser_id, address_line_1,
    address_line_2, city, state, postal_code, is_primary
  ) values (
    p_org_id, p_client_id, null, v_address_line_1, v_address_line_2,
    v_city, v_state, v_postal_code, 'primary' = any(v_purposes)
  ) returning id into v_location_id;
  insert into public.client_location_purposes(
    organization_id, client_id, location_id, purpose, added_by_membership_id
  )
  select p_org_id, p_client_id, v_location_id, purpose,
    v_actor.actor_membership_id
  from pg_catalog.unnest(v_purposes) as purpose;
  v_snapshot := public.finish_client_location_operation(
    p_org_id, p_operation_id, 'create_location', v_fingerprint,
    p_client_id, v_location_id, v_actor.actor_membership_id, 'created', null,
    pg_catalog.jsonb_build_object(
      'address_line_1', v_address_line_1,
      'address_line_2', v_address_line_2,
      'city', v_city, 'state', v_state, 'postal_code', v_postal_code,
      'purposes', pg_catalog.to_jsonb(v_purposes)
    )
  );
  return query select *
  from public.client_location_result_from_snapshot(v_snapshot, false);
exception
  when unique_violation then
    raise exception using
      errcode = '23505', message = 'CLIENT_LOCATION_PRIMARY_CONFLICT';
end
$$;

create function public.update_client_location(
  p_org_id uuid,
  p_client_id uuid,
  p_location_id uuid,
  p_operation_id uuid,
  p_address_line_1 text,
  p_address_line_2 text,
  p_city text,
  p_state text,
  p_postal_code text
)
returns table(
  location_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_location public.advertiser_locations;
  v_address_line_1 text;
  v_address_line_2 text;
  v_city text;
  v_state text;
  v_postal_code text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_location_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  v_address_line_1 := public.canonical_client_location_text(
    p_address_line_1, 200
  );
  v_address_line_2 := public.canonical_client_location_text(
    p_address_line_2, 200, true
  );
  v_city := public.canonical_client_location_text(p_city, 100);
  v_state := public.canonical_client_location_text(p_state, 100);
  v_postal_code := public.canonical_client_location_text(p_postal_code, 20);
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-location-command.v1', 'update_location', p_client_id,
      p_location_id, v_address_line_1, v_address_line_2, v_city, v_state,
      v_postal_code
    )
  );
  v_snapshot := public.claim_client_location_operation(
    p_org_id, p_operation_id, 'update_location', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_location_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_CLIENT_NOT_ACTIVE';
  end if;
  select location.* into v_location from public.advertiser_locations as location
  where location.organization_id = p_org_id
    and location.client_id = p_client_id and location.id = p_location_id
    and location.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_NOT_FOUND';
  end if;
  if (
    v_location.address_line_1, v_location.address_line_2, v_location.city,
    v_location.state, v_location.postal_code
  ) is not distinct from (
    v_address_line_1, v_address_line_2, v_city, v_state, v_postal_code
  ) then
    raise exception using errcode = '55000', message = 'CLIENT_LOCATION_NO_CHANGE';
  end if;
  update public.advertiser_locations as location set
    address_line_1 = v_address_line_1,
    address_line_2 = v_address_line_2,
    city = v_city, state = v_state, postal_code = v_postal_code
  where location.id = p_location_id;
  v_snapshot := public.finish_client_location_operation(
    p_org_id, p_operation_id, 'update_location', v_fingerprint,
    p_client_id, p_location_id, v_actor.actor_membership_id, 'updated',
    pg_catalog.jsonb_build_object(
      'address_line_1', v_location.address_line_1,
      'address_line_2', v_location.address_line_2,
      'city', v_location.city, 'state', v_location.state,
      'postal_code', v_location.postal_code
    ),
    pg_catalog.jsonb_build_object(
      'address_line_1', v_address_line_1,
      'address_line_2', v_address_line_2,
      'city', v_city, 'state', v_state, 'postal_code', v_postal_code
    )
  );
  return query select *
  from public.client_location_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.add_client_location_purpose(
  p_org_id uuid, p_client_id uuid, p_location_id uuid,
  p_operation_id uuid, p_purpose text
)
returns table(
  location_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_location public.advertiser_locations;
  v_purpose text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_location_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  v_purpose := (public.canonical_client_location_purposes(array[p_purpose]))[1];
  if v_purpose = 'primary' then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_PRIMARY_COMMAND_REQUIRED';
  end if;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-location-command.v1', 'add_location_purpose',
      p_client_id, p_location_id, v_purpose
    )
  );
  v_snapshot := public.claim_client_location_operation(
    p_org_id, p_operation_id, 'add_location_purpose', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_location_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_CLIENT_NOT_ACTIVE';
  end if;
  select location.* into v_location from public.advertiser_locations as location
  where location.organization_id = p_org_id
    and location.client_id = p_client_id and location.id = p_location_id
    and location.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_NOT_FOUND';
  end if;
  if exists (
    select 1 from public.client_location_purposes as purpose
    where purpose.organization_id = p_org_id
      and purpose.location_id = p_location_id and purpose.purpose = v_purpose
  ) then
    raise exception using errcode = '55000', message = 'CLIENT_LOCATION_NO_CHANGE';
  end if;
  insert into public.client_location_purposes(
    organization_id, client_id, location_id, purpose, added_by_membership_id
  ) values (
    p_org_id, p_client_id, p_location_id, v_purpose,
    v_actor.actor_membership_id
  );
  v_snapshot := public.finish_client_location_operation(
    p_org_id, p_operation_id, 'add_location_purpose', v_fingerprint,
    p_client_id, p_location_id, v_actor.actor_membership_id, 'purpose_added',
    null, pg_catalog.jsonb_build_object('purpose', v_purpose)
  );
  return query select *
  from public.client_location_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.remove_client_location_purpose(
  p_org_id uuid, p_client_id uuid, p_location_id uuid,
  p_operation_id uuid, p_purpose text
)
returns table(
  location_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_location public.advertiser_locations;
  v_purpose text;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_location_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  v_purpose := (public.canonical_client_location_purposes(array[p_purpose]))[1];
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-location-command.v1', 'remove_location_purpose',
      p_client_id, p_location_id, v_purpose
    )
  );
  v_snapshot := public.claim_client_location_operation(
    p_org_id, p_operation_id, 'remove_location_purpose', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_location_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_CLIENT_NOT_ACTIVE';
  end if;
  select location.* into v_location from public.advertiser_locations as location
  where location.organization_id = p_org_id
    and location.client_id = p_client_id and location.id = p_location_id
    and location.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_NOT_FOUND';
  end if;
  if v_purpose = 'primary' and exists (
    select 1 from public.advertisers as advertiser
    where advertiser.organization_id = p_org_id and advertiser.id = p_client_id
  ) then
    raise exception using
      errcode = '55000', message = 'CLIENT_LOCATION_PRIMARY_COMPATIBILITY_BLOCK';
  end if;
  delete from public.client_location_purposes as purpose
  where purpose.organization_id = p_org_id
    and purpose.location_id = p_location_id and purpose.purpose = v_purpose;
  if not found then
    raise exception using errcode = '55000', message = 'CLIENT_LOCATION_NO_CHANGE';
  end if;
  if v_purpose = 'primary' then
    update public.advertiser_locations as location set is_primary = false
    where location.id = p_location_id;
  end if;
  v_snapshot := public.finish_client_location_operation(
    p_org_id, p_operation_id, 'remove_location_purpose', v_fingerprint,
    p_client_id, p_location_id, v_actor.actor_membership_id, 'purpose_removed',
    pg_catalog.jsonb_build_object('purpose', v_purpose), null
  );
  return query select *
  from public.client_location_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.set_client_primary_location(
  p_org_id uuid, p_client_id uuid, p_location_id uuid, p_operation_id uuid
)
returns table(
  location_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_target public.advertiser_locations;
  v_previous_id uuid;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_location_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-location-command.v1', 'set_primary_location',
      p_client_id, p_location_id
    )
  );
  v_snapshot := public.claim_client_location_operation(
    p_org_id, p_operation_id, 'set_primary_location', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_location_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_CLIENT_NOT_ACTIVE';
  end if;
  select location.* into v_target from public.advertiser_locations as location
  where location.organization_id = p_org_id
    and location.client_id = p_client_id and location.id = p_location_id
    and location.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_NOT_FOUND';
  end if;
  if v_target.advertiser_id is null and exists (
    select 1 from public.advertisers as advertiser
    where advertiser.organization_id = p_org_id and advertiser.id = p_client_id
  ) then
    raise exception using
      errcode = '55000', message = 'CLIENT_LOCATION_PRIMARY_COMPATIBILITY_BLOCK';
  end if;
  select location.id into v_previous_id
  from public.advertiser_locations as location
  where location.organization_id = p_org_id
    and location.client_id = p_client_id and location.is_primary
    and location.status = 'active'
  for update;
  if v_previous_id = p_location_id then
    raise exception using errcode = '55000', message = 'CLIENT_LOCATION_NO_CHANGE';
  end if;
  if v_previous_id is not null then
    update public.advertiser_locations as location set is_primary = false
    where location.id = v_previous_id;
    delete from public.client_location_purposes as purpose
    where purpose.organization_id = p_org_id
      and purpose.location_id = v_previous_id and purpose.purpose = 'primary';
  end if;
  update public.advertiser_locations as location set is_primary = true
  where location.id = p_location_id;
  insert into public.client_location_purposes(
    organization_id, client_id, location_id, purpose, added_by_membership_id
  ) values (
    p_org_id, p_client_id, p_location_id, 'primary',
    v_actor.actor_membership_id
  );
  v_snapshot := public.finish_client_location_operation(
    p_org_id, p_operation_id, 'set_primary_location', v_fingerprint,
    p_client_id, p_location_id, v_actor.actor_membership_id, 'primary_changed',
    pg_catalog.jsonb_build_object('primary_location_id', v_previous_id),
    pg_catalog.jsonb_build_object('primary_location_id', p_location_id)
  );
  return query select *
  from public.client_location_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.archive_client_location(
  p_org_id uuid, p_client_id uuid, p_location_id uuid, p_operation_id uuid
)
returns table(
  location_id uuid, status text, purposes text[], is_primary boolean,
  updated_at timestamptz, replayed boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor record;
  v_client public.clients;
  v_location public.advertiser_locations;
  v_fingerprint text;
  v_snapshot jsonb;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if v_actor.actor_role not in ('owner', 'administrator', 'sales_manager') then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if p_client_id is null or p_location_id is null then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  v_fingerprint := public.client_request_fingerprint(
    pg_catalog.jsonb_build_array(
      'atlas.client-location-command.v1', 'archive_location',
      p_client_id, p_location_id
    )
  );
  v_snapshot := public.claim_client_location_operation(
    p_org_id, p_operation_id, 'archive_location', v_fingerprint
  );
  if v_snapshot is not null then
    return query select *
    from public.client_location_result_from_snapshot(v_snapshot, true);
    return;
  end if;
  select client.* into v_client from public.clients as client
  where client.organization_id = p_org_id and client.id = p_client_id
  for update;
  if not found or v_client.status <> 'active' then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_CLIENT_NOT_ACTIVE';
  end if;
  select location.* into v_location from public.advertiser_locations as location
  where location.organization_id = p_org_id
    and location.client_id = p_client_id and location.id = p_location_id
    and location.status = 'active'
  for update;
  if not found then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_NOT_FOUND';
  end if;
  if v_location.is_primary then
    raise exception using
      errcode = '55000', message = 'CLIENT_LOCATION_PRIMARY_ARCHIVE_BLOCK';
  end if;
  update public.advertiser_locations as location set status = 'archived'
  where location.id = p_location_id;
  v_snapshot := public.finish_client_location_operation(
    p_org_id, p_operation_id, 'archive_location', v_fingerprint,
    p_client_id, p_location_id, v_actor.actor_membership_id, 'archived',
    pg_catalog.jsonb_build_object('status', 'active'),
    pg_catalog.jsonb_build_object('status', 'archived')
  );
  return query select *
  from public.client_location_result_from_snapshot(v_snapshot, false);
end
$$;

create function public.get_client_contacts(
  p_org_id uuid,
  p_client_id uuid,
  p_limit integer default 100
)
returns table(
  contact_id uuid,
  name text,
  email text,
  phone text,
  purposes text[],
  is_primary boolean,
  can_edit boolean,
  can_delete boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if p_client_id is null or p_limit is null or p_limit not between 1 and 200 then
    raise exception using
      errcode = '22023', message = 'CLIENT_CONTACT_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;

  return query
  select
    contact.id,
    contact.name,
    contact.email,
    contact.phone,
    array(
      select purpose.purpose
      from public.client_contact_purposes as purpose
      where purpose.organization_id = contact.organization_id
        and purpose.client_id = contact.client_id
        and purpose.contact_id = contact.id
        and (
          v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
          or (v_actor.actor_role = 'finance' and purpose.purpose = 'billing')
          or (v_actor.actor_role = 'designer'
            and purpose.purpose in ('service', 'advertising'))
          or (v_actor.actor_role = 'salesperson'
            and purpose.purpose in ('primary', 'advertising'))
        )
      order by case purpose.purpose
        when 'primary' then 1 when 'billing' then 2
        when 'service' then 3 else 4 end
    ),
    contact.is_primary,
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      and client.status = 'active' and not contact.is_primary
  from public.advertiser_contacts as contact
  join public.clients as client
    on client.organization_id = contact.organization_id
    and client.id = contact.client_id
  where contact.organization_id = p_org_id
    and contact.client_id = p_client_id
    and contact.status = 'active'
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'finance'
        and exists (
          select 1 from public.client_contact_purposes as purpose
          where purpose.organization_id = p_org_id
            and purpose.contact_id = contact.id and purpose.purpose = 'billing'
        )
      )
      or (
        v_actor.actor_role = 'designer'
        and exists (
          select 1 from public.client_contact_purposes as purpose
          where purpose.organization_id = p_org_id
            and purpose.contact_id = contact.id
            and purpose.purpose in ('service', 'advertising')
        )
        and exists (
          select 1 from public.placements as placement
          where placement.organization_id = p_org_id
            and placement.advertiser_id = p_client_id
        )
      )
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id
          = v_actor.actor_membership_id
        and exists (
          select 1 from public.client_contact_purposes as purpose
          where purpose.organization_id = p_org_id
            and purpose.contact_id = contact.id
            and purpose.purpose in ('primary', 'advertising')
        )
      )
    )
  order by contact.is_primary desc, pg_catalog.lower(contact.name), contact.id
  limit p_limit;
end
$$;

create function public.get_client_locations(
  p_org_id uuid,
  p_client_id uuid,
  p_limit integer default 100
)
returns table(
  location_id uuid,
  address_line_1 text,
  address_line_2 text,
  city text,
  state text,
  postal_code text,
  purposes text[],
  is_primary boolean,
  can_edit boolean,
  can_delete boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor record;
begin
  select * into v_actor from public.resolve_client_actor_context(p_org_id);
  if p_client_id is null or p_limit is null or p_limit not between 1 and 200 then
    raise exception using
      errcode = '22023', message = 'CLIENT_LOCATION_INVALID_INPUT';
  end if;
  if v_actor.actor_role = 'advertiser' then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if v_actor.actor_role = 'designer' then return; end if;

  return query
  select
    location.id,
    location.address_line_1,
    location.address_line_2,
    location.city,
    location.state,
    location.postal_code,
    array(
      select purpose.purpose
      from public.client_location_purposes as purpose
      where purpose.organization_id = location.organization_id
        and purpose.client_id = location.client_id
        and purpose.location_id = location.id
        and (
          v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
          or (v_actor.actor_role = 'finance' and purpose.purpose = 'billing')
          or (v_actor.actor_role = 'salesperson'
            and purpose.purpose in ('primary', 'mailing'))
        )
      order by case purpose.purpose
        when 'primary' then 1 when 'billing' then 2
        when 'mailing' then 3 else 4 end
    ),
    location.is_primary,
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      and client.status = 'active',
    v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      and client.status = 'active' and not location.is_primary
  from public.advertiser_locations as location
  join public.clients as client
    on client.organization_id = location.organization_id
    and client.id = location.client_id
  where location.organization_id = p_org_id
    and location.client_id = p_client_id
    and location.status = 'active'
    and (
      v_actor.actor_role in ('owner', 'administrator', 'sales_manager')
      or (
        v_actor.actor_role = 'finance'
        and exists (
          select 1 from public.client_location_purposes as purpose
          where purpose.organization_id = p_org_id
            and purpose.location_id = location.id and purpose.purpose = 'billing'
        )
      )
      or (
        v_actor.actor_role = 'salesperson'
        and client.primary_account_owner_membership_id
          = v_actor.actor_membership_id
        and exists (
          select 1 from public.client_location_purposes as purpose
          where purpose.organization_id = p_org_id
            and purpose.location_id = location.id
            and purpose.purpose in ('primary', 'mailing')
        )
      )
    )
  order by location.is_primary desc, location.city, location.address_line_1,
    location.id
  limit p_limit;
end
$$;

create or replace function public.create_advertiser_with_details(
  org_id uuid,
  payload jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  aid uuid := pg_catalog.gen_random_uuid();
  v_actor record;
  clean_name text;
  normalized text;
  contact_name text;
  contact_email text;
  contact_phone text;
  email_local text;
  email_domain text;
  address1 text;
  address2 text;
  location_city text;
  location_state text;
  location_postal_code text;
  v_contact_id uuid;
  v_location_id uuid;
begin
  if uid is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if not public.has_org_role(
    org_id,
    array['owner','administrator','sales_manager']::public.organization_role[]
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select membership.id as actor_membership_id into v_actor
  from public.organization_memberships as membership
  where membership.organization_id = org_id
    and membership.user_id = uid and membership.status = 'active';
  if not found then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  if payload is null or pg_catalog.jsonb_typeof(payload) <> 'object' then
    raise exception using errcode = '22023', message = 'INVALID_ADVERTISER';
  end if;
  clean_name := pg_catalog.btrim(pg_catalog.normalize(payload ->> 'name', 'NFKC'));
  normalized := pg_catalog.lower(clean_name);
  contact_name := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'contact_name', 'NFKC')
  );
  contact_email := pg_catalog.btrim(payload ->> 'email');
  contact_phone := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'phone', 'NFKC')
  );
  address1 := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'address_line_1', 'NFKC')
  );
  address2 := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'address_line_2', 'NFKC')
  );
  location_city := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'city', 'NFKC')
  );
  location_state := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'state', 'NFKC')
  );
  location_postal_code := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'postal_code', 'NFKC')
  );
  if clean_name is null
    or pg_catalog.char_length(clean_name) not between 1 and 160
    or pg_catalog.char_length(normalized) > 160
    or clean_name ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(pg_catalog.btrim(payload ->> 'category'))
      not between 1 and 80
  then
    raise exception using errcode = '22023', message = 'INVALID_ADVERTISER';
  end if;
  if exists (
    select 1 from public.clients
    where organization_id = org_id and normalized_name = normalized
  ) then
    raise exception using errcode = '23505', message = 'DUPLICATE_ADVERTISER';
  end if;
  if contact_name is null
    or pg_catalog.char_length(contact_name) not between 1 and 160
    or contact_name ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(coalesce(contact_phone, '')) > 40
    or coalesce(contact_phone, '') ~ '[<>[:cntrl:]]'
  then
    raise exception using errcode = '22023', message = 'INVALID_CONTACT';
  end if;
  if contact_email is not null and contact_email <> '' then
    if pg_catalog.char_length(contact_email) > 254
      or contact_email ~ '[<>[:cntrl:][:space:]]'
      or pg_catalog.char_length(contact_email)
        - pg_catalog.char_length(pg_catalog.replace(contact_email, '@', '')) <> 1
    then
      raise exception using
        errcode = '22023', message = 'INVALID_CONTACT_EMAIL';
    end if;
    email_local := pg_catalog.split_part(contact_email, '@', 1);
    email_domain := pg_catalog.split_part(contact_email, '@', 2);
    if pg_catalog.char_length(email_local) not between 1 and 64
      or pg_catalog.char_length(email_domain) not between 1 and 253
      or email_local like '.%' or email_local like '%.'
      or email_local like '%..%' or position('.' in email_domain) = 0
      or exists (
        select 1
        from pg_catalog.unnest(
          pg_catalog.string_to_array(email_domain, '.')
        ) as label
        where pg_catalog.char_length(label) not between 1 and 63
          or label !~ '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$'
      )
    then
      raise exception using
        errcode = '22023', message = 'INVALID_CONTACT_EMAIL';
    end if;
  end if;
  if address1 is null or pg_catalog.char_length(address1) not between 1 and 200
    or address1 ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(coalesce(address2, '')) > 200
    or coalesce(address2, '') ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(location_city) not between 1 and 100
    or location_city ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(location_state) not between 1 and 100
    or location_state ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(location_postal_code) not between 1 and 20
    or location_postal_code ~ '[<>[:cntrl:]]'
  then
    raise exception using errcode = '22023', message = 'INVALID_LOCATION';
  end if;

  insert into public.clients(id, organization_id, name, normalized_name, status)
  values (aid, org_id, clean_name, normalized, 'active');
  insert into public.advertisers(
    id, organization_id, name, normalized_name, category
  ) values (
    aid, org_id, clean_name, normalized,
    pg_catalog.btrim(payload ->> 'category')
  );
  insert into public.advertiser_contacts(
    organization_id, advertiser_id, client_id, name, email, phone, is_primary
  ) values (
    org_id, aid, aid, contact_name, nullif(contact_email, ''),
    nullif(contact_phone, ''), true
  ) returning id into v_contact_id;
  insert into public.client_contact_purposes(
    organization_id, client_id, contact_id, purpose, added_by_membership_id
  ) values (
    org_id, aid, v_contact_id, 'primary', v_actor.actor_membership_id
  );
  insert into public.client_contact_events(
    organization_id, client_id, contact_id, actor_membership_id,
    event_type, new_values
  ) values (
    org_id, aid, v_contact_id, v_actor.actor_membership_id, 'created',
    pg_catalog.jsonb_build_object(
      'name', contact_name, 'email', nullif(contact_email, ''),
      'phone', nullif(contact_phone, ''), 'purposes',
      pg_catalog.jsonb_build_array('primary')
    )
  );
  insert into public.advertiser_locations(
    organization_id, advertiser_id, client_id, address_line_1,
    address_line_2, city, state, postal_code, is_primary
  ) values (
    org_id, aid, aid, address1, nullif(address2, ''), location_city,
    location_state, location_postal_code, true
  ) returning id into v_location_id;
  insert into public.client_location_purposes(
    organization_id, client_id, location_id, purpose, added_by_membership_id
  ) values (
    org_id, aid, v_location_id, 'primary', v_actor.actor_membership_id
  );
  insert into public.client_location_events(
    organization_id, client_id, location_id, actor_membership_id,
    event_type, new_values
  ) values (
    org_id, aid, v_location_id, v_actor.actor_membership_id, 'created',
    pg_catalog.jsonb_build_object(
      'address_line_1', address1, 'address_line_2', nullif(address2, ''),
      'city', location_city, 'state', location_state,
      'postal_code', location_postal_code, 'purposes',
      pg_catalog.jsonb_build_array('primary')
    )
  );
  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (
    org_id, uid, 'advertiser.created', 'advertiser', aid,
    pg_catalog.jsonb_build_object(
      'primary_contact_created', true, 'primary_location_created', true
    )
  );
  return aid;
end
$$;

create or replace function public.update_advertiser_with_details(
  org_id uuid,
  advertiser_id uuid,
  payload jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  v_actor record;
  a public.advertisers;
  v_contact public.advertiser_contacts;
  v_location public.advertiser_locations;
  clean_name text;
  normalized text;
  contact_name text;
  contact_email text;
  contact_phone text;
  local_part text;
  domain_part text;
  address1 text;
  address2 text;
  location_city text;
  location_state text;
  location_postal_code text;
begin
  if uid is null then
    raise exception using errcode = '28000', message = 'AUTH_REQUIRED';
  end if;
  if not public.has_org_role(
    org_id,
    array['owner','administrator','sales_manager']::public.organization_role[]
  ) or not exists (
    select 1 from public.profiles as profile
    where profile.id = uid and profile.status = 'active'
      and profile.active_organization_id = org_id
  ) then
    raise exception using errcode = '42501', message = 'NOT_AUTHORIZED';
  end if;
  select * into v_actor from public.resolve_client_actor_context(org_id);
  select existing.* into a from public.advertisers as existing
  where existing.id = update_advertiser_with_details.advertiser_id
    and existing.organization_id = update_advertiser_with_details.org_id
  for update;
  if not found then
    raise exception using errcode = '22023', message = 'INVALID_ADVERTISER';
  end if;
  if a.status <> 'active' then
    raise exception using errcode = '55000', message = 'ADVERTISER_NOT_EDITABLE';
  end if;
  if payload is null or pg_catalog.jsonb_typeof(payload) <> 'object' then
    raise exception using errcode = '22023', message = 'INVALID_ADVERTISER';
  end if;
  clean_name := pg_catalog.btrim(pg_catalog.normalize(payload ->> 'name', 'NFKC'));
  normalized := pg_catalog.lower(clean_name);
  contact_name := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'contact_name', 'NFKC')
  );
  contact_email := pg_catalog.btrim(payload ->> 'email');
  contact_phone := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'phone', 'NFKC')
  );
  address1 := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'address_line_1', 'NFKC')
  );
  address2 := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'address_line_2', 'NFKC')
  );
  location_city := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'city', 'NFKC')
  );
  location_state := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'state', 'NFKC')
  );
  location_postal_code := pg_catalog.btrim(
    pg_catalog.normalize(payload ->> 'postal_code', 'NFKC')
  );
  if clean_name is null or pg_catalog.char_length(clean_name) not between 1 and 160
    or pg_catalog.char_length(normalized) > 160 or clean_name ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(pg_catalog.btrim(payload ->> 'category'))
      not between 1 and 80
    or pg_catalog.char_length(contact_name) not between 1 and 160
    or contact_name ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(coalesce(contact_phone, '')) > 40
    or coalesce(contact_phone, '') ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(address1) not between 1 and 200
    or address1 ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(coalesce(address2, '')) > 200
    or coalesce(address2, '') ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(location_city) not between 1 and 100
    or location_city ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(location_state) not between 1 and 100
    or location_state ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(location_postal_code) not between 1 and 20
    or location_postal_code ~ '[<>[:cntrl:]]'
  then
    raise exception using errcode = '22023', message = 'INVALID_ADVERTISER';
  end if;
  if contact_email <> '' then
    if pg_catalog.char_length(contact_email) > 254
      or contact_email ~ '[<>[:cntrl:][:space:]]'
      or pg_catalog.char_length(contact_email)
        - pg_catalog.char_length(pg_catalog.replace(contact_email, '@', '')) <> 1
    then
      raise exception using
        errcode = '22023', message = 'INVALID_CONTACT_EMAIL';
    end if;
    local_part := pg_catalog.split_part(contact_email, '@', 1);
    domain_part := pg_catalog.split_part(contact_email, '@', 2);
    if pg_catalog.char_length(local_part) not between 1 and 64
      or pg_catalog.char_length(domain_part) not between 1 and 253
      or local_part like '.%' or local_part like '%.' or local_part like '%..%'
      or position('.' in domain_part) = 0
      or exists (
        select 1 from pg_catalog.unnest(
          pg_catalog.string_to_array(domain_part, '.')
        ) as label
        where pg_catalog.char_length(label) not between 1 and 63
          or label !~ '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$'
      )
    then
      raise exception using
        errcode = '22023', message = 'INVALID_CONTACT_EMAIL';
    end if;
  end if;
  if exists (
    select 1 from public.clients as client
    where client.organization_id = update_advertiser_with_details.org_id
      and client.normalized_name = normalized
      and client.id <> update_advertiser_with_details.advertiser_id
  ) then
    raise exception using errcode = '23505', message = 'DUPLICATE_ADVERTISER';
  end if;
  select contact.* into v_contact from public.advertiser_contacts as contact
  where contact.organization_id = update_advertiser_with_details.org_id
    and contact.advertiser_id = update_advertiser_with_details.advertiser_id
    and contact.is_primary and contact.status = 'active'
  for update;
  if not found then
    raise exception using errcode = '55000', message = 'PRIMARY_CONTACT_REQUIRED';
  end if;
  select location.* into v_location from public.advertiser_locations as location
  where location.organization_id = update_advertiser_with_details.org_id
    and location.advertiser_id = update_advertiser_with_details.advertiser_id
    and location.is_primary and location.status = 'active'
  for update;
  if not found then
    raise exception using errcode = '55000', message = 'PRIMARY_LOCATION_REQUIRED';
  end if;

  update public.advertisers as existing
  set name = clean_name, normalized_name = normalized,
    category = pg_catalog.btrim(payload ->> 'category')
  where existing.id = update_advertiser_with_details.advertiser_id;
  if (v_contact.name, v_contact.email, v_contact.phone) is distinct from (
    contact_name, nullif(contact_email, ''), nullif(contact_phone, '')
  ) then
    update public.advertiser_contacts as contact
    set name = contact_name, email = nullif(contact_email, ''),
      phone = nullif(contact_phone, '')
    where contact.id = v_contact.id;
    insert into public.client_contact_events(
      organization_id, client_id, contact_id, actor_membership_id,
      event_type, previous_values, new_values
    ) values (
      org_id, advertiser_id, v_contact.id, v_actor.actor_membership_id,
      'updated',
      pg_catalog.jsonb_build_object(
        'name', v_contact.name, 'email', v_contact.email,
        'phone', v_contact.phone
      ),
      pg_catalog.jsonb_build_object(
        'name', contact_name, 'email', nullif(contact_email, ''),
        'phone', nullif(contact_phone, '')
      )
    );
  end if;
  if (
    v_location.address_line_1, v_location.address_line_2, v_location.city,
    v_location.state, v_location.postal_code
  ) is distinct from (
    address1, nullif(address2, ''), location_city, location_state,
    location_postal_code
  ) then
    update public.advertiser_locations as location set
      address_line_1 = address1, address_line_2 = nullif(address2, ''),
      city = location_city, state = location_state,
      postal_code = location_postal_code
    where location.id = v_location.id;
    insert into public.client_location_events(
      organization_id, client_id, location_id, actor_membership_id,
      event_type, previous_values, new_values
    ) values (
      org_id, advertiser_id, v_location.id, v_actor.actor_membership_id,
      'updated',
      pg_catalog.jsonb_build_object(
        'address_line_1', v_location.address_line_1,
        'address_line_2', v_location.address_line_2,
        'city', v_location.city, 'state', v_location.state,
        'postal_code', v_location.postal_code
      ),
      pg_catalog.jsonb_build_object(
        'address_line_1', address1, 'address_line_2', nullif(address2, ''),
        'city', location_city, 'state', location_state,
        'postal_code', location_postal_code
      )
    );
  end if;
  insert into public.audit_events(
    organization_id, actor_user_id, event_type, entity_type, entity_id, details
  ) values (
    org_id, uid, 'advertiser.updated', 'advertiser', advertiser_id,
    pg_catalog.jsonb_build_object('name', clean_name)
  );
  return advertiser_id;
end
$$;

alter function public.reject_client_resource_evidence_mutation() owner to postgres;
alter function public.canonical_client_contact_name(text) owner to postgres;
alter function public.canonical_client_contact_email(text) owner to postgres;
alter function public.canonical_client_contact_phone(text) owner to postgres;
alter function public.canonical_client_location_text(text, integer, boolean)
  owner to postgres;
alter function public.canonical_client_contact_purposes(text[]) owner to postgres;
alter function public.canonical_client_location_purposes(text[]) owner to postgres;
alter function public.client_contact_result_snapshot(uuid, uuid, uuid)
  owner to postgres;
alter function public.client_location_result_snapshot(uuid, uuid, uuid)
  owner to postgres;
alter function public.client_contact_result_from_snapshot(jsonb, boolean)
  owner to postgres;
alter function public.client_location_result_from_snapshot(jsonb, boolean)
  owner to postgres;
alter function public.claim_client_contact_operation(uuid, uuid, text, text)
  owner to postgres;
alter function public.claim_client_location_operation(uuid, uuid, text, text)
  owner to postgres;
alter function public.finish_client_contact_operation(
  uuid, uuid, text, text, uuid, uuid, uuid, text, jsonb, jsonb
) owner to postgres;
alter function public.finish_client_location_operation(
  uuid, uuid, text, text, uuid, uuid, uuid, text, jsonb, jsonb
) owner to postgres;

revoke all on function
  public.reject_client_resource_evidence_mutation(),
  public.canonical_client_contact_name(text),
  public.canonical_client_contact_email(text),
  public.canonical_client_contact_phone(text),
  public.canonical_client_location_text(text, integer, boolean),
  public.canonical_client_contact_purposes(text[]),
  public.canonical_client_location_purposes(text[]),
  public.client_contact_result_snapshot(uuid, uuid, uuid),
  public.client_location_result_snapshot(uuid, uuid, uuid),
  public.client_contact_result_from_snapshot(jsonb, boolean),
  public.client_location_result_from_snapshot(jsonb, boolean),
  public.claim_client_contact_operation(uuid, uuid, text, text),
  public.claim_client_location_operation(uuid, uuid, text, text),
  public.finish_client_contact_operation(
    uuid, uuid, text, text, uuid, uuid, uuid, text, jsonb, jsonb
  ),
  public.finish_client_location_operation(
    uuid, uuid, text, text, uuid, uuid, uuid, text, jsonb, jsonb
  )
from public, anon, authenticated, service_role;

alter function public.get_client_contacts(uuid, uuid, integer) owner to postgres;
alter function public.get_client_locations(uuid, uuid, integer) owner to postgres;
alter function public.create_client_contact(
  uuid, uuid, uuid, text, text, text, text[]
) owner to postgres;
alter function public.update_client_contact(
  uuid, uuid, uuid, uuid, text, text, text
) owner to postgres;
alter function public.add_client_contact_purpose(
  uuid, uuid, uuid, uuid, text
) owner to postgres;
alter function public.remove_client_contact_purpose(
  uuid, uuid, uuid, uuid, text
) owner to postgres;
alter function public.set_client_primary_contact(uuid, uuid, uuid, uuid)
  owner to postgres;
alter function public.archive_client_contact(uuid, uuid, uuid, uuid)
  owner to postgres;
alter function public.create_client_location(
  uuid, uuid, uuid, text, text, text, text, text, text[]
) owner to postgres;
alter function public.update_client_location(
  uuid, uuid, uuid, uuid, text, text, text, text, text
) owner to postgres;
alter function public.add_client_location_purpose(
  uuid, uuid, uuid, uuid, text
) owner to postgres;
alter function public.remove_client_location_purpose(
  uuid, uuid, uuid, uuid, text
) owner to postgres;
alter function public.set_client_primary_location(uuid, uuid, uuid, uuid)
  owner to postgres;
alter function public.archive_client_location(uuid, uuid, uuid, uuid)
  owner to postgres;

revoke all on function
  public.get_client_contacts(uuid, uuid, integer),
  public.get_client_locations(uuid, uuid, integer),
  public.create_client_contact(
    uuid, uuid, uuid, text, text, text, text[]
  ),
  public.update_client_contact(
    uuid, uuid, uuid, uuid, text, text, text
  ),
  public.add_client_contact_purpose(uuid, uuid, uuid, uuid, text),
  public.remove_client_contact_purpose(uuid, uuid, uuid, uuid, text),
  public.set_client_primary_contact(uuid, uuid, uuid, uuid),
  public.archive_client_contact(uuid, uuid, uuid, uuid),
  public.create_client_location(
    uuid, uuid, uuid, text, text, text, text, text, text[]
  ),
  public.update_client_location(
    uuid, uuid, uuid, uuid, text, text, text, text, text
  ),
  public.add_client_location_purpose(uuid, uuid, uuid, uuid, text),
  public.remove_client_location_purpose(uuid, uuid, uuid, uuid, text),
  public.set_client_primary_location(uuid, uuid, uuid, uuid),
  public.archive_client_location(uuid, uuid, uuid, uuid),
  public.create_advertiser_with_details(uuid, jsonb),
  public.update_advertiser_with_details(uuid, uuid, jsonb)
from public, anon, authenticated, service_role;

grant execute on function
  public.get_client_contacts(uuid, uuid, integer),
  public.get_client_locations(uuid, uuid, integer),
  public.create_client_contact(
    uuid, uuid, uuid, text, text, text, text[]
  ),
  public.update_client_contact(
    uuid, uuid, uuid, uuid, text, text, text
  ),
  public.add_client_contact_purpose(uuid, uuid, uuid, uuid, text),
  public.remove_client_contact_purpose(uuid, uuid, uuid, uuid, text),
  public.set_client_primary_contact(uuid, uuid, uuid, uuid),
  public.archive_client_contact(uuid, uuid, uuid, uuid),
  public.create_client_location(
    uuid, uuid, uuid, text, text, text, text, text, text[]
  ),
  public.update_client_location(
    uuid, uuid, uuid, uuid, text, text, text, text, text
  ),
  public.add_client_location_purpose(uuid, uuid, uuid, uuid, text),
  public.remove_client_location_purpose(uuid, uuid, uuid, uuid, text),
  public.set_client_primary_location(uuid, uuid, uuid, uuid),
  public.archive_client_location(uuid, uuid, uuid, uuid),
  public.create_advertiser_with_details(uuid, jsonb),
  public.update_advertiser_with_details(uuid, uuid, jsonb)
to authenticated;

do $$
begin
  if exists (
    select 1 from public.advertiser_contacts as contact
    left join public.client_contact_purposes as purpose
      on purpose.organization_id = contact.organization_id
      and purpose.client_id = contact.client_id
      and purpose.contact_id = contact.id and purpose.purpose = 'primary'
    where contact.is_primary and contact.status = 'active'
      and purpose.contact_id is null
  ) or exists (
    select 1 from public.client_contact_purposes as purpose
    join public.advertiser_contacts as contact
      on contact.organization_id = purpose.organization_id
      and contact.client_id = purpose.client_id and contact.id = purpose.contact_id
    where purpose.purpose = 'primary'
      and (not contact.is_primary or contact.status <> 'active')
  ) then
    raise exception using
      errcode = '23514', message = 'CLIENT_CONTACT_PRIMARY_BACKFILL_DRIFT';
  end if;
  if exists (
    select 1 from public.advertiser_locations as location
    left join public.client_location_purposes as purpose
      on purpose.organization_id = location.organization_id
      and purpose.client_id = location.client_id
      and purpose.location_id = location.id and purpose.purpose = 'primary'
    where location.is_primary and location.status = 'active'
      and purpose.location_id is null
  ) or exists (
    select 1 from public.client_location_purposes as purpose
    join public.advertiser_locations as location
      on location.organization_id = purpose.organization_id
      and location.client_id = purpose.client_id
      and location.id = purpose.location_id
    where purpose.purpose = 'primary'
      and (not location.is_primary or location.status <> 'active')
  ) then
    raise exception using
      errcode = '23514', message = 'CLIENT_LOCATION_PRIMARY_BACKFILL_DRIFT';
  end if;
end
$$;

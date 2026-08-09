-- Phase G1A establishes Client as the broad business identity while preserving
-- Advertiser as the unchanged advertising-participation identity.

create table public.clients (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  name text not null,
  normalized_name text not null,
  status public.record_status not null default 'active',
  created_at timestamptz not null default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null default pg_catalog.transaction_timestamp(),
  constraint clients_organization_fk
    foreign key (organization_id) references public.organizations(id),
  constraint clients_organization_id_key unique (organization_id, id),
  constraint clients_organization_normalized_name_key
    unique (organization_id, normalized_name),
  constraint clients_name_check check (
    name = pg_catalog.btrim(pg_catalog.normalize(name, 'NFKC'))
    and pg_catalog.char_length(name) between 1 and 160
    and name !~ '[<>[:cntrl:]]'
  ),
  constraint clients_normalized_name_check check (
    normalized_name = pg_catalog.lower(name)
    and pg_catalog.char_length(normalized_name) between 1 and 160
  )
);

alter table public.clients owner to postgres;
comment on table public.clients is
  'Broad tenant-owned business identity. Advertiser is an optional same-ID advertising subtype.';
comment on column public.clients.status is
  'Independent Client lifecycle. Advertiser status changes never update this value.';

alter table public.clients enable row level security;
revoke all on table public.clients from public, anon, authenticated, service_role;

create trigger clients_set_updated_at
before update on public.clients
for each row execute function public.set_updated_at();

-- Refuse unsafe legacy identity values and NFKC collisions instead of silently
-- manufacturing unrelated Client identities or dropping meaningful characters.
do $$
begin
  if exists (
    select 1
    from public.advertisers as advertiser
    cross join lateral (
      select pg_catalog.btrim(
        pg_catalog.normalize(advertiser.name, 'NFKC')
      ) as canonical_name
    ) as identity
    where pg_catalog.char_length(identity.canonical_name) not between 1 and 160
      or identity.canonical_name ~ '[<>[:cntrl:]]'
      or pg_catalog.char_length(
        pg_catalog.lower(identity.canonical_name)
      ) > 160
  ) then
    raise exception using
      errcode = '23514',
      message = 'CLIENT_BACKFILL_INVALID_ADVERTISER_NAME';
  end if;

  if exists (
    select 1
    from public.advertisers as advertiser
    group by
      advertiser.organization_id,
      pg_catalog.lower(
        pg_catalog.btrim(pg_catalog.normalize(advertiser.name, 'NFKC'))
      )
    having pg_catalog.count(*) > 1
  ) then
    raise exception using
      errcode = '23505',
      message = 'CLIENT_BACKFILL_NAME_COLLISION';
  end if;
end
$$;

update public.advertisers as advertiser
set
  name = pg_catalog.btrim(pg_catalog.normalize(advertiser.name, 'NFKC')),
  normalized_name = pg_catalog.lower(
    pg_catalog.btrim(pg_catalog.normalize(advertiser.name, 'NFKC'))
  );

insert into public.clients(
  id, organization_id, name, normalized_name, status, created_at, updated_at
)
select
  advertiser.id,
  advertiser.organization_id,
  advertiser.name,
  advertiser.normalized_name,
  'active'::public.record_status,
  advertiser.created_at,
  advertiser.updated_at
from public.advertisers as advertiser;

alter table public.advertisers
  add constraint advertisers_client_subtype_fk
  foreign key (organization_id, id)
  references public.clients(organization_id, id);

alter table public.advertiser_contacts add column client_id uuid;
update public.advertiser_contacts set client_id = advertiser_id;
alter table public.advertiser_contacts alter column client_id set not null;
alter table public.advertiser_contacts
  add constraint advertiser_contacts_client_fk
  foreign key (organization_id, client_id)
  references public.clients(organization_id, id),
  add constraint advertiser_contacts_client_advertiser_match_check
  check (client_id = advertiser_id);
create index advertiser_contacts_client_id_idx
  on public.advertiser_contacts(organization_id, client_id);

alter table public.advertiser_locations add column client_id uuid;
update public.advertiser_locations set client_id = advertiser_id;
alter table public.advertiser_locations alter column client_id set not null;
alter table public.advertiser_locations
  add constraint advertiser_locations_client_fk
  foreign key (organization_id, client_id)
  references public.clients(organization_id, id),
  add constraint advertiser_locations_client_advertiser_match_check
  check (client_id = advertiser_id);
create index advertiser_locations_client_id_idx
  on public.advertiser_locations(organization_id, client_id);

create function public.protect_linked_client_identity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if pg_catalog.pg_trigger_depth() = 1
    and (
      new.id is distinct from old.id
      or new.organization_id is distinct from old.organization_id
      or new.name is distinct from old.name
      or new.normalized_name is distinct from old.normalized_name
    )
    and exists (
      select 1
      from public.advertisers as advertiser
      where advertiser.id = old.id
        and advertiser.organization_id = old.organization_id
    )
  then
    raise exception using
      errcode = '55000',
      message = 'CLIENT_IDENTITY_UPDATE_RPC_REQUIRED';
  end if;
  return new;
end
$$;

create function public.synchronize_advertiser_client_identity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_client public.clients;
  v_canonical_name text;
begin
  if tg_op = 'UPDATE'
    and (
      new.id is distinct from old.id
      or new.organization_id is distinct from old.organization_id
    )
  then
    raise exception using
      errcode = '55000',
      message = 'ADVERTISER_IDENTITY_IMMUTABLE';
  end if;

  v_canonical_name := pg_catalog.btrim(
    pg_catalog.normalize(new.name, 'NFKC')
  );
  if v_canonical_name is null
    or pg_catalog.char_length(v_canonical_name) not between 1 and 160
    or v_canonical_name ~ '[<>[:cntrl:]]'
    or pg_catalog.char_length(pg_catalog.lower(v_canonical_name)) > 160
  then
    raise exception using errcode = '23514', message = 'INVALID_ADVERTISER_NAME';
  end if;

  new.name := v_canonical_name;
  new.normalized_name := pg_catalog.lower(v_canonical_name);

  if tg_op = 'INSERT' then
    select client.* into v_client
    from public.clients as client
    where client.id = new.id;

    if found then
      if v_client.organization_id is distinct from new.organization_id then
        raise exception using
          errcode = '23503',
          message = 'ADVERTISER_CLIENT_TENANT_MISMATCH';
      end if;
      -- A pre-existing Client is canonical when advertising participation is
      -- added later.
      new.name := v_client.name;
      new.normalized_name := v_client.normalized_name;
    else
      insert into public.clients(
        id, organization_id, name, normalized_name, status,
        created_at, updated_at
      ) values (
        new.id, new.organization_id, new.name, new.normalized_name, 'active',
        new.created_at, new.updated_at
      );
    end if;
  elsif new.name is distinct from old.name
    or new.normalized_name is distinct from old.normalized_name
  then
    update public.clients as client
    set name = new.name, normalized_name = new.normalized_name
    where client.id = new.id
      and client.organization_id = new.organization_id;
    if not found then
      -- Phase F evidence tests deliberately synthesize historical rows with
      -- session_replication_role=replica. Repair that legacy/import shape on
      -- its first identity write; ordinary writes cannot bypass the FK.
      insert into public.clients(
        id, organization_id, name, normalized_name, status,
        created_at, updated_at
      ) values (
        new.id, new.organization_id, new.name, new.normalized_name, 'active',
        new.created_at, new.updated_at
      );
    end if;
  end if;

  return new;
end
$$;

create function public.default_advertiser_client_owner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.client_id is null then
    new.client_id := new.advertiser_id;
  end if;
  return new;
end
$$;

alter function public.protect_linked_client_identity() owner to postgres;
alter function public.synchronize_advertiser_client_identity() owner to postgres;
alter function public.default_advertiser_client_owner() owner to postgres;
revoke all on function public.protect_linked_client_identity(),
  public.synchronize_advertiser_client_identity(),
  public.default_advertiser_client_owner()
from public, anon, authenticated, service_role;

create trigger clients_protect_linked_identity
before update on public.clients
for each row execute function public.protect_linked_client_identity();

create trigger advertisers_synchronize_client_identity
before insert or update on public.advertisers
for each row execute function public.synchronize_advertiser_client_identity();

create trigger advertiser_contacts_default_client_owner
before insert or update on public.advertiser_contacts
for each row execute function public.default_advertiser_client_owner();

create trigger advertiser_locations_default_client_owner
before insert or update on public.advertiser_locations
for each row execute function public.default_advertiser_client_owner();

-- Existing creation remains one atomic aggregate operation and returns the
-- unchanged same-ID Advertiser identity.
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
  clean_name text;
  normalized text;
  contact_name text;
  address1 text;
  contact_email text;
  email_local text;
  email_domain text;
begin
  if uid is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
  if not public.has_org_role(org_id,array['owner','administrator','sales_manager']::public.organization_role[]) then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
  if payload is null or jsonb_typeof(payload)<>'object' then raise exception using errcode='22023',message='INVALID_ADVERTISER'; end if;
  clean_name := pg_catalog.btrim(pg_catalog.normalize(payload->>'name', 'NFKC'));
  normalized := pg_catalog.lower(clean_name);
  contact_name:=trim(payload->>'contact_name'); address1:=trim(payload->>'address_line_1'); contact_email:=trim(payload->>'email');
  if clean_name is null or pg_catalog.char_length(clean_name) not between 1 and 160 or pg_catalog.char_length(normalized)>160 or clean_name ~ '[<>[:cntrl:]]' or length(trim(payload->>'category')) not between 1 and 80 then raise exception using errcode='22023',message='INVALID_ADVERTISER'; end if;
  if exists(select 1 from public.clients where organization_id=org_id and normalized_name=normalized) then raise exception using errcode='23505',message='DUPLICATE_ADVERTISER'; end if;
  if contact_name is null or contact_name='' or length(contact_name)>160 or length(coalesce(payload->>'phone',''))>40 then raise exception using errcode='22023',message='INVALID_CONTACT'; end if;
  if contact_email is not null and contact_email<>'' then
    if length(contact_email)>254 or contact_email ~ '[[:space:]]' or length(contact_email)-length(replace(contact_email,'@',''))<>1 then raise exception using errcode='22023',message='INVALID_CONTACT_EMAIL'; end if;
    email_local:=split_part(contact_email,'@',1); email_domain:=split_part(contact_email,'@',2);
    if length(email_local) not between 1 and 64 or length(email_domain) not between 1 and 253 or email_local like '.%' or email_local like '%.' or email_local like '%..%' or position('.' in email_domain)=0 or exists(select 1 from unnest(string_to_array(email_domain,'.')) label where length(label) not between 1 and 63 or label !~ '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$') then raise exception using errcode='22023',message='INVALID_CONTACT_EMAIL'; end if;
  end if;
  if address1 is null or address1='' or length(address1)>200 or coalesce(length(trim(payload->>'city')) between 1 and 100,false)=false or coalesce(length(trim(payload->>'state')) between 1 and 100,false)=false or coalesce(length(trim(payload->>'postal_code')) between 1 and 20,false)=false then raise exception using errcode='22023',message='INVALID_LOCATION'; end if;

  insert into public.clients(id,organization_id,name,normalized_name,status)
  values(aid,org_id,clean_name,normalized,'active');
  insert into public.advertisers(id,organization_id,name,normalized_name,category)
  values(aid,org_id,clean_name,normalized,trim(payload->>'category'));
  insert into public.advertiser_contacts(organization_id,advertiser_id,client_id,name,email,phone,is_primary)
  values(org_id,aid,aid,contact_name,nullif(trim(payload->>'email'),''),nullif(trim(payload->>'phone'),''),true);
  insert into public.advertiser_locations(organization_id,advertiser_id,client_id,address_line_1,address_line_2,city,state,postal_code,is_primary)
  values(org_id,aid,aid,address1,nullif(trim(payload->>'address_line_2'),''),trim(payload->>'city'),trim(payload->>'state'),trim(payload->>'postal_code'),true);
  insert into public.audit_events(organization_id,actor_user_id,event_type,entity_type,entity_id,details)
  values(org_id,uid,'advertiser.created','advertiser',aid,jsonb_build_object('primary_contact_created',true,'primary_location_created',true));
  return aid;
end
$$;

-- Client is the canonical shared identity. The advertiser compatibility trigger
-- updates it in the same transaction before the retained mirror row is stored.
create or replace function public.update_advertiser_with_details(org_id uuid, advertiser_id uuid, payload jsonb)
returns uuid language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); a public.advertisers; clean_name text; normalized text; contact_email text; local_part text; domain_part text;
begin
 if uid is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_org_role(org_id,array['owner','administrator','sales_manager']::public.organization_role[]) or not exists(select 1 from public.profiles p where p.id=uid and p.status='active' and p.active_organization_id=org_id) then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;
 select x.* into a from public.advertisers x where x.id=update_advertiser_with_details.advertiser_id and x.organization_id=update_advertiser_with_details.org_id for update;
 if not found then raise exception using errcode='22023',message='INVALID_ADVERTISER'; end if;
 if a.status<>'active' then raise exception using errcode='55000',message='ADVERTISER_NOT_EDITABLE'; end if;
 if payload is null or jsonb_typeof(payload)<>'object' then raise exception using errcode='22023',message='INVALID_ADVERTISER'; end if;
 clean_name:=pg_catalog.btrim(pg_catalog.normalize(payload->>'name', 'NFKC')); normalized:=pg_catalog.lower(clean_name); contact_email:=trim(payload->>'email');
 if clean_name is null or pg_catalog.char_length(clean_name) not between 1 and 160 or pg_catalog.char_length(normalized)>160 or clean_name ~ '[<>[:cntrl:]]' or length(trim(payload->>'category')) not between 1 and 80
   or length(trim(payload->>'contact_name')) not between 1 and 160 or length(coalesce(trim(payload->>'phone'),''))>40
   or length(trim(payload->>'address_line_1')) not between 1 and 200 or length(coalesce(trim(payload->>'address_line_2'),''))>200
   or length(trim(payload->>'city')) not between 1 and 100 or length(trim(payload->>'state')) not between 1 and 100 or length(trim(payload->>'postal_code')) not between 1 and 20
 then raise exception using errcode='22023',message='INVALID_ADVERTISER'; end if;
 if contact_email<>'' then
  if length(contact_email)>254 or contact_email ~ '[[:space:]]' or length(contact_email)-length(replace(contact_email,'@',''))<>1 then raise exception using errcode='22023',message='INVALID_CONTACT_EMAIL'; end if;
  local_part:=split_part(contact_email,'@',1); domain_part:=split_part(contact_email,'@',2);
  if length(local_part) not between 1 and 64 or length(domain_part) not between 1 and 253 or local_part like '.%' or local_part like '%.' or local_part like '%..%' or position('.' in domain_part)=0
    or exists(select 1 from unnest(string_to_array(domain_part,'.')) label where length(label) not between 1 and 63 or label !~ '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$')
  then raise exception using errcode='22023',message='INVALID_CONTACT_EMAIL'; end if;
 end if;
 if exists(select 1 from public.clients x where x.organization_id=update_advertiser_with_details.org_id and x.normalized_name=normalized and x.id<>update_advertiser_with_details.advertiser_id) then raise exception using errcode='23505',message='DUPLICATE_ADVERTISER'; end if;
 update public.advertisers x set name=clean_name,normalized_name=normalized,category=trim(payload->>'category') where x.id=update_advertiser_with_details.advertiser_id;
 update public.advertiser_contacts x set name=trim(payload->>'contact_name'),email=nullif(contact_email,''),phone=nullif(trim(payload->>'phone'),'') where x.organization_id=update_advertiser_with_details.org_id and x.advertiser_id=update_advertiser_with_details.advertiser_id and x.is_primary and x.status='active';
 if not found then raise exception using errcode='55000',message='PRIMARY_CONTACT_REQUIRED'; end if;
 update public.advertiser_locations x set address_line_1=trim(payload->>'address_line_1'),address_line_2=nullif(trim(payload->>'address_line_2'),''),city=trim(payload->>'city'),state=trim(payload->>'state'),postal_code=trim(payload->>'postal_code') where x.organization_id=update_advertiser_with_details.org_id and x.advertiser_id=update_advertiser_with_details.advertiser_id and x.is_primary and x.status='active';
 if not found then raise exception using errcode='55000',message='PRIMARY_LOCATION_REQUIRED'; end if;
 insert into public.audit_events(organization_id,actor_user_id,event_type,entity_type,entity_id,details) values(org_id,uid,'advertiser.updated','advertiser',advertiser_id,jsonb_build_object('name',clean_name));
 return advertiser_id;
end $$;

-- Reassert the unchanged public command grants after replacement and keep every
-- internal compatibility trigger function non-callable.
revoke execute on function public.create_advertiser_with_details(uuid,jsonb),
  public.update_advertiser_with_details(uuid,uuid,jsonb)
from public, anon, service_role;
grant execute on function public.create_advertiser_with_details(uuid,jsonb),
  public.update_advertiser_with_details(uuid,uuid,jsonb)
to authenticated;

do $$
begin
  if exists (
    select 1
    from public.advertisers as advertiser
    left join public.clients as client
      on client.organization_id = advertiser.organization_id
      and client.id = advertiser.id
    where client.id is null
      or client.name is distinct from advertiser.name
      or client.normalized_name is distinct from advertiser.normalized_name
  ) then
    raise exception using errcode = '23514', message = 'CLIENT_BACKFILL_DRIFT';
  end if;
  if (select pg_catalog.count(*) from public.clients)
    <> (select pg_catalog.count(*) from public.advertisers)
  then
    raise exception using errcode = '23514', message = 'CLIENT_BACKFILL_COUNT_MISMATCH';
  end if;
end
$$;

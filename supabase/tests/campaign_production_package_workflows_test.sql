begin;
create extension if not exists pgtap;
select no_plan();

-- Exact internal RPC security contract.
select has_function(
  'public', 'resolve_campaign_production_package_source',
  array['uuid','uuid','uuid','uuid'], 'source resolver exists'
);
select has_function(
  'public', 'finalize_campaign_production_package',
  array['uuid','uuid','uuid','uuid','jsonb','text','text','jsonb'],
  'atomic finalizer exists'
);
select is_definer(
  'public', 'resolve_campaign_production_package_source',
  array['uuid','uuid','uuid','uuid'], 'source resolver is SECURITY DEFINER'
);
select is_definer(
  'public', 'finalize_campaign_production_package',
  array['uuid','uuid','uuid','uuid','jsonb','text','text','jsonb'],
  'finalizer is SECURITY DEFINER'
);
select is(
  (select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc
   where oid = 'public.resolve_campaign_production_package_source(uuid,uuid,uuid,uuid)'::regprocedure),
  'postgres', 'resolver owner is postgres'
);
select is(
  (select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc
   where oid = 'public.finalize_campaign_production_package(uuid,uuid,uuid,uuid,jsonb,text,text,jsonb)'::regprocedure),
  'postgres', 'finalizer owner is postgres'
);
select is(
  (select proconfig from pg_catalog.pg_proc
   where oid = 'public.resolve_campaign_production_package_source(uuid,uuid,uuid,uuid)'::regprocedure),
  array['search_path=""']::text[], 'resolver search path is empty'
);
select is(
  (select proconfig from pg_catalog.pg_proc
   where oid = 'public.finalize_campaign_production_package(uuid,uuid,uuid,uuid,jsonb,text,text,jsonb)'::regprocedure),
  array['search_path=""']::text[], 'finalizer search path is empty'
);
select is(
  (select pg_catalog.count(*)::integer from pg_catalog.pg_proc
   where pronamespace = 'public'::regnamespace
     and proname = 'resolve_campaign_production_package_source'),
  1, 'resolver has exactly one overload'
);
select is(
  (select pg_catalog.count(*)::integer from pg_catalog.pg_proc
   where pronamespace = 'public'::regnamespace
     and proname = 'finalize_campaign_production_package'),
  1, 'finalizer has exactly one overload'
);
select function_privs_are(
  'public', 'resolve_campaign_production_package_source',
  array['uuid','uuid','uuid','uuid'], 'service_role', array['EXECUTE'],
  'only narrow resolver execution is granted to service role'
);
select function_privs_are(
  'public', 'finalize_campaign_production_package',
  array['uuid','uuid','uuid','uuid','jsonb','text','text','jsonb'],
  'service_role', array['EXECUTE'],
  'only narrow finalizer execution is granted to service role'
);
select function_privs_are(
  'public', 'resolve_campaign_production_package_source',
  array['uuid','uuid','uuid','uuid'], 'authenticated', array[]::text[],
  'authenticated cannot execute resolver'
);
select function_privs_are(
  'public', 'finalize_campaign_production_package',
  array['uuid','uuid','uuid','uuid','jsonb','text','text','jsonb'],
  'authenticated', array[]::text[],
  'authenticated cannot execute finalizer'
);
select ok(not pg_catalog.has_function_privilege(
  'public',
  'public.resolve_campaign_production_package_source(uuid,uuid,uuid,uuid)',
  'EXECUTE'
), 'PUBLIC cannot execute resolver');
select ok(not pg_catalog.has_function_privilege(
  'public',
  'public.finalize_campaign_production_package(uuid,uuid,uuid,uuid,jsonb,text,text,jsonb)',
  'EXECUTE'
), 'PUBLIC cannot execute finalizer');
select table_privs_are(
  'public', 'campaign_production_packages', 'service_role', array[]::text[],
  'service role retains zero parent table privileges'
);
select table_privs_are(
  'public', 'campaign_production_package_assets', 'service_role',
  array[]::text[], 'service role retains zero child table privileges'
);
select policies_are(
  'storage', 'objects', array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory is unchanged'
);

-- Trusted rolled-back fixtures.
insert into storage.buckets(id, name, public)
values ('artwork-assets', 'artwork-assets', false)
on conflict (id) do nothing;

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
  ('e2000000-0000-0000-0000-000000000001','e2-owner@example.com','x','{}',now(),now()),
  ('e2000000-0000-0000-0000-000000000002','e2-admin@example.com','x','{}',now(),now()),
  ('e2000000-0000-0000-0000-000000000003','e2-designer@example.com','x','{}',now(),now()),
  ('e2000000-0000-0000-0000-000000000004','e2-finance@example.com','x','{}',now(),now()),
  ('e2000000-0000-0000-0000-000000000005','e2-manager@example.com','x','{}',now(),now()),
  ('e2000000-0000-0000-0000-000000000006','e2-sales@example.com','x','{}',now(),now()),
  ('e2000000-0000-0000-0000-000000000007','e2-advertiser@example.com','x','{}',now(),now()),
  ('e2000000-0000-0000-0000-000000000008','e2-inactive@example.com','x','{}',now(),now()),
  ('e2000000-0000-0000-0000-000000000009','e2-foreign@example.com','x','{}',now(),now());

insert into public.organizations(id,name,status) values
  ('e2100000-0000-0000-0000-000000000001','E2 Primary','active'),
  ('e2100000-0000-0000-0000-000000000002','E2 Foreign','active');

insert into public.organization_memberships(
  id,organization_id,user_id,role,status
) values
  ('e2200000-0000-0000-0000-000000000001','e2100000-0000-0000-0000-000000000001','e2000000-0000-0000-0000-000000000001','owner','active'),
  ('e2200000-0000-0000-0000-000000000002','e2100000-0000-0000-0000-000000000001','e2000000-0000-0000-0000-000000000002','administrator','active'),
  ('e2200000-0000-0000-0000-000000000003','e2100000-0000-0000-0000-000000000001','e2000000-0000-0000-0000-000000000003','designer','active'),
  ('e2200000-0000-0000-0000-000000000004','e2100000-0000-0000-0000-000000000001','e2000000-0000-0000-0000-000000000004','finance','active'),
  ('e2200000-0000-0000-0000-000000000005','e2100000-0000-0000-0000-000000000001','e2000000-0000-0000-0000-000000000005','sales_manager','active'),
  ('e2200000-0000-0000-0000-000000000006','e2100000-0000-0000-0000-000000000001','e2000000-0000-0000-0000-000000000006','salesperson','active'),
  ('e2200000-0000-0000-0000-000000000007','e2100000-0000-0000-0000-000000000001','e2000000-0000-0000-0000-000000000007','advertiser','active'),
  ('e2200000-0000-0000-0000-000000000008','e2100000-0000-0000-0000-000000000001','e2000000-0000-0000-0000-000000000008','owner','archived'),
  ('e2200000-0000-0000-0000-000000000009','e2100000-0000-0000-0000-000000000002','e2000000-0000-0000-0000-000000000009','owner','active');

insert into public.profiles(id,normalized_email,active_organization_id,status)
select id, email, case when id='e2000000-0000-0000-0000-000000000009'
  then 'e2100000-0000-0000-0000-000000000002'::uuid
  else 'e2100000-0000-0000-0000-000000000001'::uuid end, 'active'
from auth.users where id::text like 'e2000000-%';

create temporary table e2_campaigns(
  label text primary key,
  campaign_id uuid not null,
  operation_id uuid not null,
  actor_user_id uuid not null
);

create function pg_temp.e2_make_campaign(
  p_label text,
  p_actor_user_id uuid,
  p_slot_count integer default 1,
  p_assets_per_slot integer default 1,
  p_status public.campaign_status default 'ready_for_print'
)
returns uuid
language plpgsql
as $$
declare
  v_campaign_id uuid := pg_catalog.gen_random_uuid();
  v_release_id uuid := pg_catalog.gen_random_uuid();
  v_operation_id uuid := pg_catalog.gen_random_uuid();
  v_slot_id uuid;
  v_advertiser_id uuid;
  v_opportunity_id uuid;
  v_placement_id uuid;
  v_package_id uuid;
  v_version_id uuid;
  v_review_id uuid;
  v_asset_id uuid;
  v_index integer;
  v_asset_index integer;
  v_identifier text;
  v_role text;
  v_mime text;
  v_size bigint;
  v_membership_id uuid;
begin
  select id into v_membership_id from public.organization_memberships
  where organization_id='e2100000-0000-0000-0000-000000000001'
    and user_id=p_actor_user_id;

  insert into public.campaigns(
    id,organization_id,name,territory,product_type,currency,
    publication_date,sales_deadline,artwork_deadline,proof_deadline,
    print_deadline,mailing_quantity,estimated_printing_cost_cents,
    estimated_postage_cost_cents,configured_slot_count,
    standard_slot_price_cents,category_exclusivity_enabled,status
  ) values (
    v_campaign_id,'e2100000-0000-0000-0000-000000000001',
    'E2 '||p_label,'North','Postcard','USD','2028-12-31','2028-12-01',
    '2028-12-05','2028-12-10','2028-12-15',5000,10000,5000,
    p_slot_count,25000,false,p_status
  );

  for v_index in 1..p_slot_count loop
    v_slot_id := pg_catalog.gen_random_uuid();
    v_advertiser_id := pg_catalog.gen_random_uuid();
    v_opportunity_id := pg_catalog.gen_random_uuid();
    v_placement_id := pg_catalog.gen_random_uuid();
    v_package_id := pg_catalog.gen_random_uuid();
    v_version_id := pg_catalog.gen_random_uuid();
    v_review_id := pg_catalog.gen_random_uuid();
    v_identifier := case when p_slot_count=2 and v_index=1 then 'B-Slot'
      when p_slot_count=2 and v_index=2 then 'A-Slot'
      else 'Slot-'||v_index end;

    insert into public.advertisers(id,organization_id,name,normalized_name,category)
    values(v_advertiser_id,'e2100000-0000-0000-0000-000000000001',
      'Advertiser '||p_label||' '||v_index,
      pg_catalog.lower(v_advertiser_id::text),'services');
    insert into public.campaign_slots(
      id,organization_id,campaign_id,identifier,side_or_section,status,
      standard_price_cents,currency
    ) values(v_slot_id,'e2100000-0000-0000-0000-000000000001',
      v_campaign_id,v_identifier,'Section '||v_index,'sold',25000,'USD');
    insert into public.opportunities(
      id,organization_id,advertiser_id,campaign_id,assigned_membership_id,
      stage,estimated_value_cents
    ) values(v_opportunity_id,'e2100000-0000-0000-0000-000000000001',
      v_advertiser_id,v_campaign_id,v_membership_id,'won',25000);
    insert into public.placements(
      id,organization_id,campaign_id,campaign_slot_id,advertiser_id,
      opportunity_id,assigned_membership_id,status,sale_price_cents,currency,
      category,artwork_status
    ) values(v_placement_id,'e2100000-0000-0000-0000-000000000001',
      v_campaign_id,v_slot_id,v_advertiser_id,v_opportunity_id,v_membership_id,
      'confirmed',25000,'USD','services','print_ready');
    insert into public.artwork_packages(
      id,organization_id,placement_id,requirement_summary,required_asset_count,
      due_at,requested_by_membership_id
    ) values(v_package_id,'e2100000-0000-0000-0000-000000000001',
      v_placement_id,'Production artwork',p_assets_per_slot,
      now()+interval '1 day',v_membership_id);
    insert into public.artwork_versions(
      id,organization_id,artwork_package_id,version_number,submission_source,
      submitted_by_membership_id
    ) values(v_version_id,'e2100000-0000-0000-0000-000000000001',
      v_package_id,1,'designer_created',v_membership_id);
    update public.artwork_packages set current_version_id=v_version_id
    where id=v_package_id;
    insert into public.artwork_review_decisions(
      id,organization_id,placement_id,artwork_package_id,artwork_version_id,
      reviewing_membership_id,decision
    ) values(v_review_id,'e2100000-0000-0000-0000-000000000001',
      v_placement_id,v_package_id,v_version_id,v_membership_id,'approve');

    for v_asset_index in 1..p_assets_per_slot loop
      v_asset_id := pg_catalog.gen_random_uuid();
      v_role := case
        when p_assets_per_slot = 5 then case v_asset_index
          when 1 then 'asset_pdf' when 2 then 'asset_jpeg'
          when 3 then 'asset_png' when 4 then 'asset_svg' else 'asset_webp' end
        else case v_asset_index when 1 then 'front' else 'print_ready' end
      end;
      v_mime := case
        when p_assets_per_slot = 5 then case v_asset_index
          when 1 then 'application/pdf' when 2 then 'image/jpeg'
          when 3 then 'image/png' when 4 then 'image/svg+xml' else 'image/webp' end
        else case v_asset_index when 1 then 'application/pdf' else 'image/png' end
      end;
      v_size := 100 + v_index * 10 + v_asset_index;
      insert into public.artwork_assets(
        id,organization_id,artwork_version_id,asset_role,storage_bucket,
        storage_object_path,original_filename,mime_type,byte_size,metadata
      ) values(v_asset_id,'e2100000-0000-0000-0000-000000000001',
        v_version_id,v_role,'artwork-assets','e2/'||v_asset_id::text,
        'source.bin',v_mime,v_size,'{}');
      insert into storage.objects(id,bucket_id,name,metadata,version)
      values(pg_catalog.gen_random_uuid(),'artwork-assets','e2/'||v_asset_id::text,
        pg_catalog.jsonb_build_object('size',v_size::text,'mimetype',v_mime),
        'version-'||v_asset_id::text);
    end loop;

    insert into public.artwork_print_ready_releases(
      organization_id,placement_id,artwork_package_id,artwork_version_id,
      approval_review_decision_id,releasing_membership_id
    ) values('e2100000-0000-0000-0000-000000000001',v_placement_id,
      v_package_id,v_version_id,v_review_id,v_membership_id);
  end loop;

  insert into public.campaign_production_releases(
    id,organization_id,campaign_id,operation_id,source_status,target_status,
    released_at,releasing_membership_id
  ) values(v_release_id,'e2100000-0000-0000-0000-000000000001',
    v_campaign_id,pg_catalog.gen_random_uuid(),'proofing','ready_for_print',
    '2028-12-10 15:30:00+00',v_membership_id);
  insert into e2_campaigns(label,campaign_id,operation_id,actor_user_id)
  values(p_label,v_campaign_id,v_operation_id,p_actor_user_id);
  return v_campaign_id;
end
$$;

set local session_replication_role = replica;
select pg_temp.e2_make_campaign('owner','e2000000-0000-0000-0000-000000000001',2,2);
select pg_temp.e2_make_campaign('admin','e2000000-0000-0000-0000-000000000002');
select pg_temp.e2_make_campaign('designer','e2000000-0000-0000-0000-000000000003');
select pg_temp.e2_make_campaign('retry','e2000000-0000-0000-0000-000000000001');
select pg_temp.e2_make_campaign('other','e2000000-0000-0000-0000-000000000001');
select pg_temp.e2_make_campaign('mimes','e2000000-0000-0000-0000-000000000001',1,5);
select pg_temp.e2_make_campaign('wrong_status','e2000000-0000-0000-0000-000000000001',1,1,'proofing');
select pg_temp.e2_make_campaign('status_draft','e2000000-0000-0000-0000-000000000001',1,1,'draft');
select pg_temp.e2_make_campaign('status_selling','e2000000-0000-0000-0000-000000000001',1,1,'selling');
select pg_temp.e2_make_campaign('status_artwork_collection','e2000000-0000-0000-0000-000000000001',1,1,'artwork_collection');
select pg_temp.e2_make_campaign('status_proofing','e2000000-0000-0000-0000-000000000001',1,1,'proofing');
select pg_temp.e2_make_campaign('status_sent_to_printer','e2000000-0000-0000-0000-000000000001',1,1,'sent_to_printer');
select pg_temp.e2_make_campaign('status_mailed_or_published','e2000000-0000-0000-0000-000000000001',1,1,'mailed_or_published');
select pg_temp.e2_make_campaign('status_completed','e2000000-0000-0000-0000-000000000001',1,1,'completed');
select pg_temp.e2_make_campaign('status_canceled','e2000000-0000-0000-0000-000000000001',1,1,'canceled');
set local session_replication_role = origin;

create temporary table e2_payloads(
  label text primary key,
  campaign_id uuid not null,
  operation_id uuid not null,
  actor_user_id uuid not null,
  manifest jsonb not null,
  manifest_digest text not null,
  fingerprint text not null,
  preflight jsonb not null
);

create function pg_temp.e2_prepare_payload(p_label text, p_width text default '9')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_fixture record;
  v_source jsonb;
  v_preflight jsonb := '[]'::jsonb;
  v_manifest_slots jsonb := '[]'::jsonb;
  v_fingerprint_assets jsonb := '[]'::jsonb;
  v_slot jsonb;
  v_asset jsonb;
  v_item jsonb;
  v_artwork jsonb;
  v_manifest jsonb;
  v_digest text;
  v_fingerprint text;
begin
  select * into v_fixture from pg_temp.e2_campaigns where label=p_label;
  v_source := public.build_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',v_fixture.campaign_id,true
  );
  for v_slot in select value from pg_catalog.jsonb_array_elements(v_source->'slots') loop
    v_artwork := '[]'::jsonb;
    for v_asset in select value from pg_catalog.jsonb_array_elements(v_slot->'assets') loop
      v_item := pg_catalog.jsonb_build_object(
        'source_artwork_asset_id',v_asset->>'source_artwork_asset_id',
        'storage_object_id',v_asset->>'storage_object_id',
        'storage_object_version',v_asset->>'storage_object_version',
        'slot_sequence',(v_slot->>'slot_sequence')::integer,
        'asset_sequence',(v_asset->>'asset_sequence')::integer,
        'package_path',public.campaign_production_package_path(
          (v_slot->>'slot_sequence')::integer,v_slot->>'identifier',
          (v_asset->>'asset_sequence')::integer,v_asset->>'asset_role',
          v_asset->>'mime_type'),
        'mime_type',v_asset->>'mime_type','byte_size',v_asset->>'byte_size',
        'sha256_checksum',pg_catalog.repeat(
          case (v_asset->>'asset_sequence')::integer when 1 then '1' else '2' end,64),
        'advertiser_name',v_slot->>'advertiser_name'
      );
      v_preflight := v_preflight || pg_catalog.jsonb_build_array(v_item);
      v_artwork := v_artwork || pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'sequence',(v_asset->>'asset_sequence')::integer,
          'role',v_asset->>'asset_role','path',v_item->>'package_path',
          'media_type',v_asset->>'mime_type',
          'bytes',(v_asset->>'byte_size')::bigint,
          'sha256',v_item->>'sha256_checksum'));
      v_fingerprint_assets := v_fingerprint_assets || pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'path',v_item->>'package_path','sha256',v_item->>'sha256_checksum',
          'storage_object_id',v_item->>'storage_object_id',
          'storage_object_version',v_item->>'storage_object_version'));
    end loop;
    v_manifest_slots := v_manifest_slots || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'sequence',(v_slot->>'slot_sequence')::integer,
        'label',v_slot->>'identifier','section',v_slot->>'side_or_section',
        'advertiser_name',v_slot->>'advertiser_name','artwork',v_artwork));
  end loop;
  v_manifest := pg_catalog.jsonb_build_object(
    'schema','atlas.production-manifest.v1',
    'campaign',pg_catalog.jsonb_build_object(
      'name',v_source->'campaign'->>'name','territory',v_source->'campaign'->>'territory',
      'product_type',v_source->'campaign'->>'product_type',
      'publication_date',v_source->'campaign'->>'publication_date',
      'print_deadline',v_source->'campaign'->>'print_deadline',
      'mailing_quantity',(v_source->'campaign'->>'mailing_quantity')::integer,
      'slot_count',(v_source->'campaign'->>'slot_count')::integer),
    'production',pg_catalog.jsonb_build_object(
      'finished_width',p_width,'finished_height','12','dimension_unit','in',
      'bleed','0.125','safe_margin','0.25','printed_sides',2,
      'color_mode','CMYK','minimum_resolution_dpi',300,
      'stock_substrate','100# Gloss Cover','finish_coating','Aqueous',
      'output_profile','GRACoL 2013','preferred_print_method','Offset',
      'proof_type','Contract proof','quantity_tolerance_percent','5',
      'notes','Keep grain direction consistent.'),
    'release',pg_catalog.jsonb_build_object(
      'released_at',v_source->'campaign'->>'released_at'),
    'slots',v_manifest_slots);
  v_digest := pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
    public.canonicalize_campaign_production_json(v_manifest),'UTF8'),'sha256'),'hex');
  v_fingerprint := pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
    public.canonicalize_campaign_production_json(pg_catalog.jsonb_build_object(
      'manifest_sha256',v_digest,'assets',v_fingerprint_assets
    )),'UTF8'),'sha256'),'hex');
  insert into pg_temp.e2_payloads values(
    p_label,v_fixture.campaign_id,v_fixture.operation_id,v_fixture.actor_user_id,
    v_manifest,v_digest,v_fingerprint,v_preflight);
end
$$;

create function pg_temp.e2_manifest_digest(p_manifest jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
    public.canonicalize_campaign_production_json(p_manifest),'UTF8'
  ),'sha256'),'hex')
$$;

create function pg_temp.e2_package_fingerprint(
  p_manifest jsonb,
  p_preflight jsonb
)
returns text
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
    public.canonicalize_campaign_production_json(pg_catalog.jsonb_build_object(
      'manifest_sha256',pg_temp.e2_manifest_digest(p_manifest),
      'assets',(
        select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'path',item.value->>'package_path',
          'sha256',item.value->>'sha256_checksum',
          'storage_object_id',item.value->>'storage_object_id',
          'storage_object_version',item.value->>'storage_object_version'
        ) order by item.ordinality)
        from pg_catalog.jsonb_array_elements(p_preflight)
          with ordinality item(value,ordinality)
      )
    )),'UTF8'
  ),'sha256'),'hex')
$$;

select pg_temp.e2_prepare_payload(label) from e2_campaigns
where label in ('owner','admin','designer','retry','other','mimes');
grant select on e2_campaigns, e2_payloads to service_role;

-- Browser roles cannot cross either boundary.
set local role authenticated;
select throws_ok(
  $$select * from public.resolve_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',gen_random_uuid(),gen_random_uuid(),
    'e2000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'authenticated browser cannot execute resolver'
);
select throws_ok(
  $$select * from public.finalize_campaign_production_package(
    'e2100000-0000-0000-0000-000000000001',gen_random_uuid(),gen_random_uuid(),
    'e2000000-0000-0000-0000-000000000001','{}','a','b','[]')$$,
  '42501', null, 'authenticated browser cannot execute finalizer'
);
reset role;

-- Resolver authorization and read-only behavior.
select lives_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id
)) from e2_campaigns where label in ('owner','admin','designer');
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='other'),gen_random_uuid(),user_id
), '42501','CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED',
  'denied role cannot resolve source')
from (values
  ('e2000000-0000-0000-0000-000000000004'::uuid),
  ('e2000000-0000-0000-0000-000000000005'::uuid),
  ('e2000000-0000-0000-0000-000000000006'::uuid),
  ('e2000000-0000-0000-0000-000000000007'::uuid)
) as denied(user_id);
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='other'),gen_random_uuid(),
  'e2000000-0000-0000-0000-000000000008'
), '42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID',
  'inactive membership is rejected');
savepoint inactive_profile_context;
update public.profiles set status='archived'
where id='e2000000-0000-0000-0000-000000000001';
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='other'),gen_random_uuid(),
  'e2000000-0000-0000-0000-000000000001'
), '42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID',
  'inactive profile is rejected');
rollback to inactive_profile_context;
savepoint wrong_selected_context;
update public.profiles set active_organization_id='e2100000-0000-0000-0000-000000000002'
where id='e2000000-0000-0000-0000-000000000001';
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='other'),gen_random_uuid(),
  'e2000000-0000-0000-0000-000000000001'
), '42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID',
  'wrong selected organization is rejected');
rollback to wrong_selected_context;
savepoint inactive_organization_context;
update public.organizations set status='archived'
where id='e2100000-0000-0000-0000-000000000001';
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='other'),gen_random_uuid(),
  'e2000000-0000-0000-0000-000000000001'
), '42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID',
  'inactive organization is rejected');
rollback to inactive_organization_context;
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='other'),gen_random_uuid(),
  'e2000000-0000-0000-0000-000000000009'
), '42501','CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID',
  'foreign selected organization is rejected');
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='wrong_status'),gen_random_uuid(),
  'e2000000-0000-0000-0000-000000000001'
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_SOURCE_STATUS_INVALID',
  'first creation requires exactly ready_for_print');
select throws_ok(
  format(
    'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
    'e2100000-0000-0000-0000-000000000001',campaign_id,
    gen_random_uuid(),'e2000000-0000-0000-0000-000000000001'
  ),
  '55000','CAMPAIGN_PRODUCTION_PACKAGE_SOURCE_STATUS_INVALID',
  'first creation rejects source status '||source_status
) from (values
  ('draft'),('selling'),('artwork_collection'),('proofing'),
  ('sent_to_printer'),('mailed_or_published'),('completed'),('canceled')
) status_matrix(source_status)
join e2_campaigns on label='status_'||source_status;
savepoint missing_release_source;
set local session_replication_role=replica;
delete from public.campaign_production_releases where campaign_id=(
  select campaign_id from e2_campaigns where label='wrong_status');
set local session_replication_role=origin;
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='wrong_status'),gen_random_uuid(),
  'e2000000-0000-0000-0000-000000000001'
), '55000','CAMPAIGN_PRODUCTION_RELEASE_REQUIRED',
  'missing immutable production release is rejected');
rollback to missing_release_source;
select is((select count(*)::integer from public.campaign_production_packages),0,
  'source resolution creates no parent');
select is((select count(*)::integer from public.campaign_production_package_assets),0,
  'source resolution creates no child');
select is((select count(*)::integer from public.audit_events
  where event_type='campaign.production_package_created'),0,
  'source resolution creates no audit event');
select is(
  (select source_json from public.resolve_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',campaign_id,gen_random_uuid(),actor_user_id))::text,
  (select source_json from public.resolve_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',campaign_id,gen_random_uuid(),actor_user_id))::text,
  'repeated unchanged source reads are equivalent'
) from e2_campaigns where label='owner';
select is(
  (select source_json->'slots'->0->>'identifier'
   from public.resolve_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',campaign_id,gen_random_uuid(),actor_user_id)),
  'A-Slot', 'slot sequence uses identifier COLLATE C'
) from e2_campaigns where label='owner';
select is(
  (select source_json->'slots'->0->'assets'->0->>'asset_role'
   from public.resolve_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',campaign_id,gen_random_uuid(),actor_user_id)),
  'front', 'asset sequence uses role COLLATE C then asset identity'
) from e2_campaigns where label='owner';
select is(
  (select pg_catalog.jsonb_agg(asset.value->>'mime_type' order by asset.value->>'mime_type')
   from public.resolve_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',campaign_id,gen_random_uuid(),actor_user_id),
    lateral pg_catalog.jsonb_array_elements(
      source_json->'slots'->0->'assets'
    ) asset(value)),
  '["application/pdf","image/jpeg","image/png","image/svg+xml","image/webp"]'::jsonb,
  'source resolution preserves all five supported MIME types'
) from e2_campaigns where label='mimes';

-- Owner, Administrator, and Designer can each finalize one atomic package.
set local role service_role;
select lives_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,
  actor_user_id,manifest::text,manifest_digest,fingerprint,preflight::text
), 'trusted role finalizes successfully')
from e2_payloads where label in ('owner','admin','designer','mimes');
reset role;

select is((select count(*)::integer from public.campaign_production_packages),4,
  'trusted successes insert exactly four parents including MIME coverage');
select is((select asset_count from public.campaign_production_packages p
  join e2_campaigns c on c.campaign_id=p.campaign_id where c.label='owner'),4,
  'multi-slot multiple-asset parent count is exact');
select is((select total_asset_bytes from public.campaign_production_packages p
  join e2_campaigns c on c.campaign_id=p.campaign_id where c.label='owner'),
  466::bigint, 'parent total bytes are recomputed exactly');
select is((select count(*)::integer from public.campaign_production_package_assets a
  join public.campaign_production_packages p on p.id=a.campaign_production_package_id
  join e2_campaigns c on c.campaign_id=p.campaign_id where c.label='owner'),4,
  'exact child count persists');
select is((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'sha256',a.sha256_checksum,'storage_id',a.storage_object_id,
    'storage_version',a.storage_object_version,'slot',a.slot_sequence,
    'asset',a.asset_sequence,'path',a.package_path
  ) order by a.slot_sequence,a.asset_sequence)
  from public.campaign_production_package_assets a
  join public.campaign_production_packages p on p.id=a.campaign_production_package_id
  join e2_campaigns c on c.campaign_id=p.campaign_id where c.label='owner'),
  (select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'sha256',item.value->>'sha256_checksum',
    'storage_id',(item.value->>'storage_object_id')::uuid,
    'storage_version',item.value->>'storage_object_version',
    'slot',(item.value->>'slot_sequence')::integer,
    'asset',(item.value->>'asset_sequence')::integer,
    'path',item.value->>'package_path'
  ) order by ordinality)
  from e2_payloads x,
    lateral pg_catalog.jsonb_array_elements(x.preflight)
      with ordinality item(value, ordinality)
  where x.label='owner'), 'child hashes, Storage identity, order, and paths are exact');
select is((select count(*)::integer from public.audit_events a
  join e2_campaigns c on c.campaign_id=a.entity_id
  where c.label in ('owner','admin','designer','mimes')
    and a.event_type='campaign.production_package_created'),4,
  'one first-success audit event exists per package');
select is((select count(*)::integer from public.campaign_production_packages p
  join e2_campaigns c on c.campaign_id=p.campaign_id
  join public.organization_memberships m on m.id=p.creating_membership_id
  where c.actor_user_id=m.user_id),4,
  'creating membership is resolved from the trusted user');
select is((select manifest_json from public.campaign_production_packages p
  join e2_payloads x on x.campaign_id=p.campaign_id where x.label='owner'),
  (select manifest from e2_payloads where label='owner'),
  'exact canonical manifest content persists');
select is((select manifest_json->'production'
  from public.campaign_production_packages p
  join e2_payloads x on x.campaign_id=p.campaign_id where x.label='owner'),
  pg_catalog.jsonb_build_object(
    'finished_width','9','finished_height','12','dimension_unit','in',
    'bleed','0.125','safe_margin','0.25','printed_sides',2,
    'color_mode','CMYK','minimum_resolution_dpi',300,
    'stock_substrate','100# Gloss Cover','finish_coating','Aqueous',
    'output_profile','GRACoL 2013','preferred_print_method','Offset',
    'proof_type','Contract proof','quantity_tolerance_percent','5',
    'notes','Keep grain direction consistent.'
  ), 'all normalized production specifications persist one-to-one');
select is((select manifest_sha256_checksum from public.campaign_production_packages p
  join e2_payloads x on x.campaign_id=p.campaign_id where x.label='owner'),
  (select manifest_digest from e2_payloads where label='owner'),
  'exact manifest digest persists');
select is((select package_fingerprint_sha256_checksum from public.campaign_production_packages p
  join e2_payloads x on x.campaign_id=p.campaign_id where x.label='owner'),
  (select fingerprint from e2_payloads where label='owner'),
  'exact content fingerprint persists');
select is((select pg_catalog.jsonb_agg(details_key.key order by details_key.key)
  from public.audit_events a
  join e2_campaigns c on c.campaign_id=a.entity_id,
  lateral pg_catalog.jsonb_object_keys(a.details) details_key(key)
  where c.label='owner' and a.event_type='campaign.production_package_created'),
  pg_catalog.jsonb_build_array(
    'asset_count','manifest_sha256_checksum','manifest_version',
    'package_fingerprint_sha256_checksum','production_package_id',
    'total_asset_bytes'
  ),
  'audit details contain only the exact safe evidence allowlist');
select ok((select a.details::text not like '%Keep grain direction consistent.%'
  from public.audit_events a
  join e2_campaigns c on c.campaign_id=a.entity_id
  where c.label='owner' and a.event_type='campaign.production_package_created'),
  'audit details exclude printer-facing production notes');

-- Exact replay is historical and never duplicates evidence.
set local role service_role;
select is((select replayed from public.finalize_campaign_production_package(
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,
  actor_user_id,manifest,manifest_digest,fingerprint,preflight)),true,
  'exact finalizer replay returns replayed=true')
from e2_payloads where label='owner';
reset role;
select is((select count(*)::integer from public.campaign_production_packages),4,
  'exact replay inserts no parent');
select is((select count(*)::integer from public.audit_events
  where event_type='campaign.production_package_created'),4,
  'exact replay writes no duplicate audit');
select is((select source_json is not null
  from public.resolve_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id
  )), true, 'same-state replay carries current source evidence to the finalizer')
from e2_campaigns where label='owner';

set local role service_role;
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,
  actor_user_id,manifest::text,manifest_digest,fingerprint,
  pg_catalog.jsonb_set(preflight,'{0,advertiser_name}','"Changed advertiser"')::text
), '55000', 'CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT',
  'changed preflight evidence conflicts with an existing operation')
from e2_payloads where label='owner';
reset role;
select is((select count(*)::integer from public.campaign_production_packages),4,
  'changed preflight replay inserts no parent');
select is((select count(*)::integer from public.audit_events
  where event_type='campaign.production_package_created'),4,
  'changed preflight replay writes no audit');

set local role service_role;
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,
  actor_user_id,manifest::text,manifest_digest,fingerprint,
  pg_catalog.jsonb_set(preflight,'{0,byte_size}','111'::jsonb)::text
), '55000', 'CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT',
  'changed preflight JSON types conflict with an existing operation')
from e2_payloads where label='owner';
reset role;

set local session_replication_role=replica;
update public.campaigns set status='completed' where id=(
  select campaign_id from e2_campaigns where label='owner');
set local session_replication_role=origin;
select is((select replayed from public.resolve_campaign_production_package_source(
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id)),
  true, 'replay remains valid after completed progression')
from e2_campaigns where label='owner';
select is((select source_json from public.resolve_campaign_production_package_source(
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id)),
  null::jsonb, 'historical replay after progression requires no source download')
from e2_campaigns where label='owner';
set local session_replication_role=replica;
update public.campaigns set status='sent_to_printer' where id=(
  select campaign_id from e2_campaigns where label='admin');
update public.campaigns set status='canceled' where id=(
  select campaign_id from e2_campaigns where label='designer');
set local session_replication_role=origin;
select is((select replayed from public.resolve_campaign_production_package_source(
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id)),
  true, 'replay remains valid after sent_to_printer progression')
from e2_campaigns where label='admin';
select is((select replayed from public.resolve_campaign_production_package_source(
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id)),
  true, 'replay remains valid after canceled progression')
from e2_campaigns where label='designer';

set local role service_role;
select is((select replayed from public.finalize_campaign_production_package(
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,
  actor_user_id,manifest,manifest_digest,fingerprint,preflight)),true,
  'exact finalizer replay remains historical after sent_to_printer')
from e2_payloads where label='admin';
select is((select replayed from public.finalize_campaign_production_package(
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,
  actor_user_id,manifest,manifest_digest,fingerprint,preflight)),true,
  'exact finalizer replay remains historical after completed')
from e2_payloads where label='owner';
select is((select replayed from public.finalize_campaign_production_package(
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,
  actor_user_id,manifest,manifest_digest,fingerprint,preflight)),true,
  'exact finalizer replay remains historical after cancellation')
from e2_payloads where label='designer';
reset role;
select is((select count(*)::integer from public.campaign_production_packages),4,
  'later-state finalizer replays create no parent evidence');
select is((select count(*)::integer from public.audit_events
  where event_type='campaign.production_package_created'),4,
  'later-state finalizer replays create no audit evidence');

create temporary table e2_snapshot_name as
select manifest_json->'slots'->0->>'advertiser_name' as advertiser_name
from public.campaign_production_packages package
join e2_campaigns fixture using(campaign_id)
where fixture.label='owner';
update public.advertisers advertiser set name='E2 Post-Package Display Name'
where advertiser.id=(
  select placement.advertiser_id from public.placements placement
  join public.campaign_slots slot on slot.id=placement.campaign_slot_id
  join e2_campaigns fixture on fixture.campaign_id=placement.campaign_id
  where fixture.label='owner'
  order by slot.identifier collate "C",slot.id limit 1
);
select is((select manifest_json->'slots'->0->>'advertiser_name'
  from public.campaign_production_packages package
  join e2_campaigns fixture using(campaign_id) where fixture.label='owner'),
  (select advertiser_name from e2_snapshot_name),
  'package retains immutable advertiser snapshot after display-name change');

select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='other'),
  (select operation_id from e2_campaigns where label='owner'),
  'e2000000-0000-0000-0000-000000000001'
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT',
  'same organization operation on another campaign conflicts');
select throws_ok(format(
  'select * from public.resolve_campaign_production_package_source(%L,%L,%L,%L)',
  'e2100000-0000-0000-0000-000000000001',
  (select campaign_id from e2_campaigns where label='owner'),gen_random_uuid(),
  'e2000000-0000-0000-0000-000000000001'
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_ALREADY_EXISTS',
  'same release with a different operation is already created');
-- Every accepted production field changes the canonical manifest digest, the
-- package fingerprint through that digest, and successful-operation identity.
with changed_specifications as (
  select x.*,
    change.label as specification_label,
    pg_catalog.jsonb_set(x.manifest,change.path,change.value) as changed_manifest
  from e2_payloads x
  cross join (values
    ('finished width',array['production','finished_width']::text[],'"10"'::jsonb),
    ('finished height',array['production','finished_height']::text[],'"13"'::jsonb),
    ('dimension unit',array['production','dimension_unit']::text[],'"mm"'::jsonb),
    ('bleed',array['production','bleed']::text[],'"0.25"'::jsonb),
    ('safe margin',array['production','safe_margin']::text[],'"0.5"'::jsonb),
    ('printed sides',array['production','printed_sides']::text[],'1'::jsonb),
    ('color mode',array['production','color_mode']::text[],'"RGB"'::jsonb),
    ('minimum DPI',array['production','minimum_resolution_dpi']::text[],'600'::jsonb),
    ('substrate',array['production','stock_substrate']::text[],'"80# Uncoated Cover"'::jsonb),
    ('finish/coating',array['production','finish_coating']::text[],'"Matte varnish"'::jsonb),
    ('output profile',array['production','output_profile']::text[],'"FOGRA39"'::jsonb),
    ('preferred print method',array['production','preferred_print_method']::text[],'"Digital"'::jsonb),
    ('proof type',array['production','proof_type']::text[],'"Wet proof"'::jsonb),
    ('quantity tolerance',array['production','quantity_tolerance_percent']::text[],'"7.5"'::jsonb),
    ('production notes',array['production','notes']::text[],'"Rotate stock grain 90 degrees."'::jsonb)
  ) change(label,path,value)
  where x.label='owner'
)
select isnt(pg_temp.e2_manifest_digest(changed_manifest),manifest_digest,
  'changed '||specification_label||' changes canonical manifest digest')
from changed_specifications;

with changed_specifications as (
  select x.*,
    change.label as specification_label,
    pg_catalog.jsonb_set(x.manifest,change.path,change.value) as changed_manifest
  from e2_payloads x
  cross join (values
    ('finished width',array['production','finished_width']::text[],'"10"'::jsonb),
    ('finished height',array['production','finished_height']::text[],'"13"'::jsonb),
    ('dimension unit',array['production','dimension_unit']::text[],'"mm"'::jsonb),
    ('bleed',array['production','bleed']::text[],'"0.25"'::jsonb),
    ('safe margin',array['production','safe_margin']::text[],'"0.5"'::jsonb),
    ('printed sides',array['production','printed_sides']::text[],'1'::jsonb),
    ('color mode',array['production','color_mode']::text[],'"RGB"'::jsonb),
    ('minimum DPI',array['production','minimum_resolution_dpi']::text[],'600'::jsonb),
    ('substrate',array['production','stock_substrate']::text[],'"80# Uncoated Cover"'::jsonb),
    ('finish/coating',array['production','finish_coating']::text[],'"Matte varnish"'::jsonb),
    ('output profile',array['production','output_profile']::text[],'"FOGRA39"'::jsonb),
    ('preferred print method',array['production','preferred_print_method']::text[],'"Digital"'::jsonb),
    ('proof type',array['production','proof_type']::text[],'"Wet proof"'::jsonb),
    ('quantity tolerance',array['production','quantity_tolerance_percent']::text[],'"7.5"'::jsonb),
    ('production notes',array['production','notes']::text[],'"Rotate stock grain 90 degrees."'::jsonb)
  ) change(label,path,value)
  where x.label='owner'
)
select isnt(pg_temp.e2_package_fingerprint(changed_manifest,preflight),fingerprint,
  'changed '||specification_label||' changes package fingerprint through manifest digest')
from changed_specifications;

with changed_specifications as (
  select x.*,
    change.label as specification_label,
    pg_catalog.jsonb_set(x.manifest,change.path,change.value) as changed_manifest
  from e2_payloads x
  cross join (values
    ('finished width',array['production','finished_width']::text[],'"10"'::jsonb),
    ('finished height',array['production','finished_height']::text[],'"13"'::jsonb),
    ('dimension unit',array['production','dimension_unit']::text[],'"mm"'::jsonb),
    ('bleed',array['production','bleed']::text[],'"0.25"'::jsonb),
    ('safe margin',array['production','safe_margin']::text[],'"0.5"'::jsonb),
    ('printed sides',array['production','printed_sides']::text[],'1'::jsonb),
    ('color mode',array['production','color_mode']::text[],'"RGB"'::jsonb),
    ('minimum DPI',array['production','minimum_resolution_dpi']::text[],'600'::jsonb),
    ('substrate',array['production','stock_substrate']::text[],'"80# Uncoated Cover"'::jsonb),
    ('finish/coating',array['production','finish_coating']::text[],'"Matte varnish"'::jsonb),
    ('output profile',array['production','output_profile']::text[],'"FOGRA39"'::jsonb),
    ('preferred print method',array['production','preferred_print_method']::text[],'"Digital"'::jsonb),
    ('proof type',array['production','proof_type']::text[],'"Wet proof"'::jsonb),
    ('quantity tolerance',array['production','quantity_tolerance_percent']::text[],'"7.5"'::jsonb),
    ('production notes',array['production','notes']::text[],'"Rotate stock grain 90 degrees."'::jsonb)
  ) change(label,path,value)
  where x.label='owner'
)
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  changed_manifest::text,pg_temp.e2_manifest_digest(changed_manifest),
  pg_temp.e2_package_fingerprint(changed_manifest,preflight),preflight::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT',
  'changed '||specification_label||' under successful operation conflicts')
from changed_specifications;

select is((select count(*)::integer
  from public.campaign_production_packages p
  join e2_campaigns c on c.campaign_id=p.campaign_id
  where c.label='owner'),1,
  'changed production specifications add no package parent');
select is((select count(*)::integer
  from public.campaign_production_package_assets a
  join public.campaign_production_packages p
    on p.id=a.campaign_production_package_id
  join e2_campaigns c on c.campaign_id=p.campaign_id
  where c.label='owner'),4,
  'changed production specifications add no package children');
select is((select count(*)::integer
  from public.audit_events a
  join e2_campaigns c on c.campaign_id=a.entity_id
  where c.label='owner'
    and a.event_type='campaign.production_package_created'),1,
  'changed production specifications add no audit event');

-- Race and structural blockers fail atomically; the operation remains retryable.
savepoint actual_storage_id_race;
update storage.objects set id=gen_random_uuid() where id=(
  select (preflight->0->>'storage_object_id')::uuid
  from e2_payloads where label='retry');
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,preflight::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH',
  'actual Storage object ID race is rejected') from e2_payloads where label='retry';
rollback to actual_storage_id_race;

savepoint actual_storage_version_race;
update storage.objects set version=version||'-changed' where id=(
  select (preflight->0->>'storage_object_id')::uuid
  from e2_payloads where label='retry');
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,preflight::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH',
  'actual Storage object version race is rejected') from e2_payloads where label='retry';
rollback to actual_storage_version_race;

savepoint actual_storage_size_race;
update storage.objects set metadata=pg_catalog.jsonb_set(metadata,'{size}','"999"')
where id=(select (preflight->0->>'storage_object_id')::uuid
  from e2_payloads where label='retry');
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,preflight::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH',
  'actual Storage size race is rejected') from e2_payloads where label='retry';
rollback to actual_storage_size_race;

savepoint actual_storage_mime_race;
update storage.objects set metadata=pg_catalog.jsonb_set(
  metadata,'{mimetype}','"image/png"')
where id=(select (preflight->0->>'storage_object_id')::uuid
  from e2_payloads where label='retry');
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,preflight::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH',
  'actual Storage MIME race is rejected') from e2_payloads where label='retry';
rollback to actual_storage_mime_race;

savepoint storage_version_race;
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,
  pg_catalog.jsonb_set(preflight,'{0,storage_object_version}','"changed"')::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH',
  'Storage version race is rejected') from e2_payloads where label='retry';
select is((select count(*)::integer from public.campaign_production_packages p
  join e2_campaigns c on c.campaign_id=p.campaign_id where c.label='retry'),0,
  'failed Storage race leaves no parent');
rollback to storage_version_race;

select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,
  pg_catalog.jsonb_set(preflight,'{0,source_artwork_asset_id}',
    pg_catalog.to_jsonb(gen_random_uuid()::text))::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH',
  'source artwork identity mismatch is rejected') from e2_payloads where label='retry';

savepoint advertiser_race;
update public.advertisers set name=name||' Changed' where id=(
  select (source_json->'slots'->0->>'advertiser_id')::uuid
  from public.resolve_campaign_production_package_source(
    'e2100000-0000-0000-0000-000000000001',
    (select campaign_id from e2_campaigns where label='retry'),gen_random_uuid(),
    'e2000000-0000-0000-0000-000000000001'));
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,preflight::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_CONCURRENT_STATE_CHANGE',
  'advertiser rename race is rejected') from e2_payloads where label='retry';
rollback to advertiser_race;

select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  pg_catalog.jsonb_set(manifest,'{campaign,name}','"Mismatch"')::text,
  manifest_digest,fingerprint,preflight::text
), '22023','CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE',
  'manifest Campaign mismatch is rejected') from e2_payloads where label='retry';
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,pg_catalog.repeat('a',64),fingerprint,preflight::text
), '22023','CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE',
  'wrong manifest digest is rejected') from e2_payloads where label='retry';
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  pg_catalog.jsonb_set(manifest,'{release,released_at}','"2029-01-01T00:00:00Z"')::text,
  manifest_digest,fingerprint,preflight::text
), '22023','CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE',
  'release timestamp mismatch is rejected') from e2_payloads where label='retry';
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,
  pg_catalog.jsonb_set(preflight,'{0,slot_sequence}','2')::text
), '55000','CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH',
  'sequence mismatch is rejected') from e2_payloads where label='retry';
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,'[]'
), '22023','CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE',
  'submitted total asset count mismatch is rejected') from e2_payloads where label='retry';
select throws_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,actor_user_id,
  manifest::text,manifest_digest,fingerprint,
  pg_catalog.jsonb_set(preflight,'{0,package_path}','"../escape.pdf"')::text
), '22023','CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE',
  'wrong package path is rejected') from e2_payloads where label='retry';

set local role service_role;
select lives_ok(format(
  'select * from public.finalize_campaign_production_package(%L,%L,%L,%L,%L::jsonb,%L,%L,%L::jsonb)',
  'e2100000-0000-0000-0000-000000000001',campaign_id,operation_id,
  actor_user_id,manifest::text,manifest_digest,fingerprint,preflight::text
), 'corrected failed operation succeeds with the same operation ID')
from e2_payloads where label='retry';
reset role;
select is((select count(*)::integer from public.campaign_production_packages p
  join e2_campaigns c on c.campaign_id=p.campaign_id where c.label='retry'),1,
  'corrected retry inserts exactly one parent');
select is((select count(*)::integer from public.audit_events a
  join e2_campaigns c on c.campaign_id=a.entity_id
  where c.label='retry' and a.event_type='campaign.production_package_created'),1,
  'corrected retry inserts exactly one audit event');

select * from finish();
rollback;

begin;
create extension if not exists pgtap;

select plan(59);

-- Catalog, ownership, grants, and unchanged Storage policy surface.
select has_function(
  'public',
  'resolve_artwork_asset_access',
  array['uuid', 'uuid', 'uuid', 'uuid', 'text'],
  'asset access resolver has the exact overload'
);
select function_returns(
  'public',
  'resolve_artwork_asset_access',
  array['uuid', 'uuid', 'uuid', 'uuid', 'text'],
  'setof record',
  'asset access resolver returns a trusted record'
);
select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[6:12]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[6:12])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'artwork_asset_id',
      'storage_bucket',
      'storage_object_path',
      'original_filename',
      'mime_type',
      'byte_size',
      'effective_access_mode'
    ]::text[]),
    'types',
    to_jsonb(array[
      'uuid',
      'text',
      'text',
      'text',
      'text',
      'bigint',
      'text'
    ]::text[])
  ),
  'asset access return names and types are exact'
);
select is_definer(
  'public',
  'resolve_artwork_asset_access',
  array['uuid', 'uuid', 'uuid', 'uuid', 'text'],
  'asset access resolver is security definer'
);
select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)'::regprocedure
  ),
  array['search_path=""']::text[],
  'asset access resolver has an empty search path'
);
select ok(
  (
    select role_row.rolname = 'postgres' and role_row.rolbypassrls
    from pg_catalog.pg_proc as routine
    join pg_catalog.pg_roles as role_row
      on role_row.oid = routine.proowner
    where routine.oid =
      'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)'::regprocedure
  ),
  'asset access resolver deliberately uses the BYPASSRLS database owner'
);
select ok(
  not has_function_privilege(
    'public',
    'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute asset access resolver'
);
select function_privs_are(
  'public',
  'resolve_artwork_asset_access',
  array['uuid', 'uuid', 'uuid', 'uuid', 'text'],
  'anon',
  array[]::text[],
  'anon cannot execute asset access resolver'
);
select function_privs_are(
  'public',
  'resolve_artwork_asset_access',
  array['uuid', 'uuid', 'uuid', 'uuid', 'text'],
  'authenticated',
  array[]::text[],
  'authenticated cannot execute asset access resolver'
);
select function_privs_are(
  'public',
  'resolve_artwork_asset_access',
  array['uuid', 'uuid', 'uuid', 'uuid', 'text'],
  'service_role',
  array['EXECUTE'],
  'service_role alone can execute asset access resolver'
);
select ok(
  has_function_privilege(
    'postgres',
    'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)',
    'EXECUTE'
  ),
  'postgres owner can execute asset access resolver'
);
select is(
  (
    select count(*)::bigint
    from pg_catalog.pg_proc as routine
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = routine.pronamespace
    where namespace.nspname = 'public'
      and routine.proname = 'resolve_artwork_asset_access'
  ),
  1::bigint,
  'no alternative resolver overload remains'
);
set local role anon;
select throws_ok(
  $$select * from public.resolve_artwork_asset_access(null,null,null,null,null)$$,
  '42501',
  'permission denied for schema public',
  'anon cannot reach the resolver through the revoked public schema'
);
reset role;
set local role authenticated;
select throws_ok(
  $$select * from public.resolve_artwork_asset_access(null,null,null,null,null)$$,
  '42501',
  'permission denied for function resolve_artwork_asset_access',
  'authenticated receives an EXECUTE privilege denial'
);
reset role;
select is(
  (
    select count(*)::bigint
    from information_schema.role_table_grants as grant_row
    where grant_row.table_schema = 'public'
      and grant_row.table_name in (
        'placements',
        'artwork_packages',
        'artwork_versions',
        'artwork_assets',
        'artwork_asset_intakes',
        'audit_events'
      )
      and grant_row.grantee = 'authenticated'
      and grant_row.privilege_type in (
        'INSERT',
        'UPDATE',
        'DELETE',
        'TRUNCATE'
      )
  ),
  0::bigint,
  'asset access adds no authenticated table writes'
);
select is(
  (
    select coalesce(
      jsonb_agg(
        jsonb_build_object(
          'name', policy_row.policyname,
          'command', policy_row.cmd
        )
        order by policy_row.policyname
      ),
      '[]'::jsonb
    )
    from pg_catalog.pg_policies as policy_row
    where policy_row.schemaname = 'storage'
      and policy_row.tablename = 'objects'
  ),
  '[{"name":"artwork_asset_intakes_exact_insert","command":"INSERT"}]'::jsonb,
  'Storage objects retain only the exact intake INSERT policy'
);
select ok(
  pg_catalog.pg_get_functiondef(
    'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)'::regprocedure
  ) !~ '\mEXECUTE\M',
  'asset access resolver uses no dynamic SQL'
);
select ok(
  position(
    'p_actor_user_id'
    in pg_catalog.pg_get_functiondef(
      'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)'::regprocedure
    )
  ) > 0
  and position(
    'auth.uid()'
    in pg_catalog.pg_get_functiondef(
      'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)'::regprocedure
    )
  ) = 0
  and pg_catalog.pg_get_functiondef(
    'public.resolve_artwork_asset_access(uuid,uuid,uuid,uuid,text)'::regprocedure
  ) !~ 'raw_(app_)?meta_data',
  'asset access resolver trusts only its service-supplied actor parameter'
);

-- Isolated tenant, actor, placement, immutable history, and Storage fixtures.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
)
select
  ('1c000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'c1a-user-' || user_no || '@example.test',
  'x',
  '{}',
  now(),
  now()
from generate_series(1, 13) as user_no;

insert into public.organizations(id, name, status) values
  ('2c000000-0000-0000-0000-000000000001', 'Atlas C1A', 'active'),
  ('2c000000-0000-0000-0000-000000000002', 'Atlas C1A Other', 'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('3c000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('3c000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000002', 'administrator', 'active'),
  ('3c000000-0000-0000-0000-000000000003', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000003', 'sales_manager', 'active'),
  ('3c000000-0000-0000-0000-000000000004', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000004', 'designer', 'active'),
  ('3c000000-0000-0000-0000-000000000005', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000005', 'salesperson', 'active'),
  ('3c000000-0000-0000-0000-000000000006', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000006', 'salesperson', 'active'),
  ('3c000000-0000-0000-0000-000000000007', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000007', 'salesperson', 'active'),
  ('3c000000-0000-0000-0000-000000000008', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000008', 'finance', 'active'),
  ('3c000000-0000-0000-0000-000000000009', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000009', 'advertiser', 'active'),
  ('3c000000-0000-0000-0000-000000000010', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000010', 'owner', 'active'),
  ('3c000000-0000-0000-0000-000000000011', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000011', 'owner', 'archived'),
  ('3c000000-0000-0000-0000-000000000012', '2c000000-0000-0000-0000-000000000002', '1c000000-0000-0000-0000-000000000012', 'owner', 'active'),
  ('3c000000-0000-0000-0000-000000000013', '2c000000-0000-0000-0000-000000000001', '1c000000-0000-0000-0000-000000000013', 'owner', 'active');

insert into public.profiles(
  id, normalized_email, active_organization_id, status
)
select
  ('1c000000-0000-0000-0000-' || lpad(user_no::text, 12, '0'))::uuid,
  'c1a-user-' || user_no || '@example.test',
  case
    when user_no in (12, 13)
      then '2c000000-0000-0000-0000-000000000002'::uuid
    else '2c000000-0000-0000-0000-000000000001'::uuid
  end,
  (
    case when user_no = 10 then 'archived' else 'active' end
  )::public.record_status
from generate_series(1, 13) as user_no;

insert into public.advertisers(
  id, organization_id, name, normalized_name, category
) values
  ('4c000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', 'C1A Advertiser', 'c1a advertiser', 'Dental'),
  ('4c000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000002', 'C1A Other Advertiser', 'c1a other advertiser', 'Retail');

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, category_exclusivity_enabled, status
) values
  ('5c000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', 'C1A Campaign', 'A', 'Postcard', 'USD', '2028-03-05', '2028-03-01', '2028-03-02', '2028-03-03', '2028-03-04', 100, 0, 0, 3, 10000, false, 'selling'),
  ('5c000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000002', 'C1A Other Campaign', 'B', 'Postcard', 'USD', '2028-03-05', '2028-03-01', '2028-03-02', '2028-03-03', '2028-03-04', 100, 0, 0, 1, 10000, false, 'selling');

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values
  ('6c000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', '5c000000-0000-0000-0000-000000000001', 'C1A-1', 'Front', 'reserved', 10000, 'USD'),
  ('6c000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000001', '5c000000-0000-0000-0000-000000000001', 'C1A-2', 'Back', 'reserved', 10000, 'USD'),
  ('6c000000-0000-0000-0000-000000000003', '2c000000-0000-0000-0000-000000000001', '5c000000-0000-0000-0000-000000000001', 'C1A-3', 'Canceled', 'available', 10000, 'USD'),
  ('6c000000-0000-0000-0000-000000000004', '2c000000-0000-0000-0000-000000000002', '5c000000-0000-0000-0000-000000000002', 'C1A-4', 'Front', 'reserved', 10000, 'USD');

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage
) values
  ('7c000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', '4c000000-0000-0000-0000-000000000001', '5c000000-0000-0000-0000-000000000001', '3c000000-0000-0000-0000-000000000006', 'reserved'),
  ('7c000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000001', '4c000000-0000-0000-0000-000000000001', '5c000000-0000-0000-0000-000000000001', '3c000000-0000-0000-0000-000000000001', 'reserved'),
  ('7c000000-0000-0000-0000-000000000003', '2c000000-0000-0000-0000-000000000002', '4c000000-0000-0000-0000-000000000002', '5c000000-0000-0000-0000-000000000002', '3c000000-0000-0000-0000-000000000012', 'reserved');

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, canceled_at, cancellation_reason, artwork_status
) values
  ('8c000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', '5c000000-0000-0000-0000-000000000001', '6c000000-0000-0000-0000-000000000001', '4c000000-0000-0000-0000-000000000001', '7c000000-0000-0000-0000-000000000001', '3c000000-0000-0000-0000-000000000005', 'reserved', 10000, 'USD', 'Dental', null, null, 'received'),
  ('8c000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000001', '5c000000-0000-0000-0000-000000000001', '6c000000-0000-0000-0000-000000000002', '4c000000-0000-0000-0000-000000000001', '7c000000-0000-0000-0000-000000000002', '3c000000-0000-0000-0000-000000000001', 'reserved', 10000, 'USD', 'Dental', null, null, 'received'),
  ('8c000000-0000-0000-0000-000000000003', '2c000000-0000-0000-0000-000000000001', '5c000000-0000-0000-0000-000000000001', '6c000000-0000-0000-0000-000000000003', '4c000000-0000-0000-0000-000000000001', '7c000000-0000-0000-0000-000000000002', '3c000000-0000-0000-0000-000000000001', 'canceled', 10000, 'USD', 'Dental', now(), 'Canceled fixture', 'received'),
  ('8c000000-0000-0000-0000-000000000004', '2c000000-0000-0000-0000-000000000002', '5c000000-0000-0000-0000-000000000002', '6c000000-0000-0000-0000-000000000004', '4c000000-0000-0000-0000-000000000002', '7c000000-0000-0000-0000-000000000003', '3c000000-0000-0000-0000-000000000012', 'reserved', 10000, 'USD', 'Retail', null, null, 'received');

insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
) values
  ('9c000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', '8c000000-0000-0000-0000-000000000001', 'Primary package', 1, now(), '3c000000-0000-0000-0000-000000000001'),
  ('9c000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000001', '8c000000-0000-0000-0000-000000000002', 'Unrelated package', 1, now(), '3c000000-0000-0000-0000-000000000001'),
  ('9c000000-0000-0000-0000-000000000003', '2c000000-0000-0000-0000-000000000001', '8c000000-0000-0000-0000-000000000003', 'Canceled history package', 1, now(), '3c000000-0000-0000-0000-000000000001'),
  ('9c000000-0000-0000-0000-000000000004', '2c000000-0000-0000-0000-000000000002', '8c000000-0000-0000-0000-000000000004', 'Other tenant package', 1, now(), '3c000000-0000-0000-0000-000000000012');

insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id, notes
) values
  ('ac000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', '9c000000-0000-0000-0000-000000000001', 1, 'staff_entered', '3c000000-0000-0000-0000-000000000001', 'Historical'),
  ('ac000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000001', '9c000000-0000-0000-0000-000000000001', 2, 'designer_created', '3c000000-0000-0000-0000-000000000004', 'Current'),
  ('ac000000-0000-0000-0000-000000000003', '2c000000-0000-0000-0000-000000000001', '9c000000-0000-0000-0000-000000000002', 1, 'staff_entered', '3c000000-0000-0000-0000-000000000001', null),
  ('ac000000-0000-0000-0000-000000000004', '2c000000-0000-0000-0000-000000000001', '9c000000-0000-0000-0000-000000000003', 1, 'staff_entered', '3c000000-0000-0000-0000-000000000001', null),
  ('ac000000-0000-0000-0000-000000000005', '2c000000-0000-0000-0000-000000000002', '9c000000-0000-0000-0000-000000000004', 1, 'staff_entered', '3c000000-0000-0000-0000-000000000012', null);

insert into public.artwork_assets(
  id, organization_id, artwork_version_id, asset_role, storage_bucket,
  storage_object_path, original_filename, mime_type, byte_size
) values
  ('bc000000-0000-0000-0000-000000000001', '2c000000-0000-0000-0000-000000000001', 'ac000000-0000-0000-0000-000000000001', 'history', 'artwork-assets', 'c1a/history.pdf', 'history.pdf', 'application/pdf', 101),
  ('bc000000-0000-0000-0000-000000000002', '2c000000-0000-0000-0000-000000000001', 'ac000000-0000-0000-0000-000000000002', 'png', 'artwork-assets', 'c1a/current.png', 'current.png', 'image/png', 102),
  ('bc000000-0000-0000-0000-000000000003', '2c000000-0000-0000-0000-000000000001', 'ac000000-0000-0000-0000-000000000002', 'jpeg', 'artwork-assets', 'c1a/current.jpg', 'current.jpg', 'image/jpeg', 103),
  ('bc000000-0000-0000-0000-000000000004', '2c000000-0000-0000-0000-000000000001', 'ac000000-0000-0000-0000-000000000002', 'webp', 'artwork-assets', 'c1a/current.webp', 'current.webp', 'image/webp', 104),
  ('bc000000-0000-0000-0000-000000000005', '2c000000-0000-0000-0000-000000000001', 'ac000000-0000-0000-0000-000000000002', 'svg', 'artwork-assets', 'c1a/current.svg', 'current.svg', 'image/svg+xml', 105),
  ('bc000000-0000-0000-0000-000000000006', '2c000000-0000-0000-0000-000000000001', 'ac000000-0000-0000-0000-000000000003', 'other', 'artwork-assets', 'c1a/unrelated.pdf', 'unrelated.pdf', 'application/pdf', 106),
  ('bc000000-0000-0000-0000-000000000007', '2c000000-0000-0000-0000-000000000001', 'ac000000-0000-0000-0000-000000000004', 'canceled', 'artwork-assets', 'c1a/canceled.pdf', 'canceled.pdf', 'application/pdf', 107),
  ('bc000000-0000-0000-0000-000000000008', '2c000000-0000-0000-0000-000000000002', 'ac000000-0000-0000-0000-000000000005', 'foreign', 'artwork-assets', 'c1a/foreign.pdf', 'foreign.pdf', 'application/pdf', 108),
  ('bc000000-0000-0000-0000-000000000009', '2c000000-0000-0000-0000-000000000001', 'ac000000-0000-0000-0000-000000000002', 'missing', 'artwork-assets', 'c1a/missing.pdf', 'missing.pdf', 'application/pdf', 109);

update public.artwork_packages
set current_version_id = case id
  when '9c000000-0000-0000-0000-000000000001' then 'ac000000-0000-0000-0000-000000000002'::uuid
  when '9c000000-0000-0000-0000-000000000002' then 'ac000000-0000-0000-0000-000000000003'::uuid
  when '9c000000-0000-0000-0000-000000000003' then 'ac000000-0000-0000-0000-000000000004'::uuid
  when '9c000000-0000-0000-0000-000000000004' then 'ac000000-0000-0000-0000-000000000005'::uuid
end;

insert into storage.objects(bucket_id, name, metadata) values
  ('artwork-assets', 'c1a/history.pdf', '{"size":101,"mimetype":"application/pdf"}'),
  ('artwork-assets', 'c1a/current.png', '{"size":"102","mimetype":"IMAGE/PNG"}'),
  ('artwork-assets', 'c1a/current.jpg', '{"size":103,"mimetype":"image/jpeg"}'),
  ('artwork-assets', 'c1a/current.webp', '{"size":104,"mimetype":"image/webp"}'),
  ('artwork-assets', 'c1a/current.svg', '{"size":105,"mimetype":"image/svg+xml"}'),
  ('artwork-assets', 'c1a/unrelated.pdf', '{"size":106,"mimetype":"application/pdf"}'),
  ('artwork-assets', 'c1a/canceled.pdf', '{"size":107,"mimetype":"application/pdf"}'),
  ('artwork-assets', 'c1a/foreign.pdf', '{"size":108,"mimetype":"application/pdf"}');

-- Exact accepted Phase B read matrix.
set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select lives_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  'Owner can resolve placement artwork'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000002';
select lives_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000002','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  'Administrator can resolve placement artwork'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000003';
select lives_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000003','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  'Sales Manager can resolve placement artwork'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000004';
select lives_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000004','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  'Designer can resolve placement artwork'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000005';
select lives_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000005','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  'placement-assigned Salesperson can resolve placement artwork'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000006';
select lives_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000006','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  'opportunity-assigned Salesperson can resolve placement artwork'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select lives_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000003','bc000000-0000-0000-0000-000000000007','inline')$$,
  'canceled placement remains accessible as accepted read-only history'
);
select results_eq(
  $$select artwork_asset_id,effective_access_mode from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000001','inline')$$,
  $$values ('bc000000-0000-0000-0000-000000000001'::uuid,'inline'::text)$$,
  'historical immutable version assets resolve without current pointer ownership'
);

set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000007';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000007','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '42501', 'NOT_AUTHORIZED', 'unassigned Salesperson is denied'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000008';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000008','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '42501', 'NOT_AUTHORIZED', 'Finance is denied artwork asset access'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000009';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000009','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '42501', 'NOT_AUTHORIZED', 'Advertiser is denied artwork asset access'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000010';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000010','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '42501', 'NOT_AUTHORIZED', 'inactive profile is denied'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000011';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000011','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '42501', 'NOT_AUTHORIZED', 'inactive membership is denied'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000013';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000013','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '42501', 'NOT_AUTHORIZED', 'wrong active organization is denied'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000002','8c000000-0000-0000-0000-000000000004','bc000000-0000-0000-0000-000000000008','download')$$,
  '42501', 'NOT_AUTHORIZED', 'foreign organization context is denied'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000005';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000005','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000002','bc000000-0000-0000-0000-000000000006','download')$$,
  '42501', 'NOT_AUTHORIZED', 'Salesperson assigned elsewhere cannot access an unrelated placement'
);
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000008','download')$$,
  '22023', 'ARTWORK_ASSET_NOT_FOUND', 'foreign asset is indistinguishable from missing'
);
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000099','download')$$,
  '22023', 'ARTWORK_ASSET_NOT_FOUND', 'nonexistent asset uses the same safe error'
);
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000006','download')$$,
  '22023', 'ARTWORK_ASSET_NOT_FOUND', 'asset in another package is rejected'
);
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','preview')$$,
  '22023', 'ARTWORK_ASSET_ACCESS_INVALID', 'unsupported access mode is rejected'
);
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000099','bc000000-0000-0000-0000-000000000002','download')$$,
  '22023', 'PLACEMENT_NOT_FOUND', 'missing placement is rejected safely'
);
reset role;
set local "request.jwt.claim.sub" = '';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access(null,'2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '28000', 'AUTH_REQUIRED', 'unauthenticated caller is rejected'
);

-- Exact Storage existence and normalized metadata verification.
set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000009','download')$$,
  '55000', 'ARTWORK_UPLOAD_NOT_FOUND', 'missing exact Storage object is rejected'
);
reset role;

savepoint size_mismatch;
update storage.objects set metadata = '{"size":999,"mimetype":"image/png"}'
where name = 'c1a/current.png';
set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH', 'Storage size mismatch is rejected'
);
reset role;
rollback to savepoint size_mismatch;

savepoint mime_mismatch;
update storage.objects set metadata = '{"size":102,"mimetype":"image/jpeg"}'
where name = 'c1a/current.png';
set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH', 'Storage MIME mismatch is rejected'
);
reset role;
rollback to savepoint mime_mismatch;

savepoint malformed_metadata;
update storage.objects set metadata = '{"size":"1e2","mimetype":7}'
where name = 'c1a/current.png';
set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH', 'malformed Storage metadata is rejected'
);
reset role;
rollback to savepoint malformed_metadata;

-- Effective access disposition comes only from trusted immutable MIME.
set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select results_eq(
  $$select mime_type,effective_access_mode from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','inline')$$,
  $$values ('image/png'::text,'inline'::text)$$,
  'PNG may be inline'
);
select results_eq(
  $$select mime_type,effective_access_mode from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000003','inline')$$,
  $$values ('image/jpeg'::text,'inline'::text)$$,
  'JPEG may be inline'
);
select results_eq(
  $$select mime_type,effective_access_mode from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000004','inline')$$,
  $$values ('image/webp'::text,'inline'::text)$$,
  'WebP may be inline'
);
select results_eq(
  $$select mime_type,effective_access_mode from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000001','inline')$$,
  $$values ('application/pdf'::text,'inline'::text)$$,
  'PDF may be inline'
);
select results_eq(
  $$select mime_type,effective_access_mode from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000005','inline')$$,
  $$values ('image/svg+xml'::text,'download'::text)$$,
  'SVG requested inline is safely downgraded to download'
);
select results_eq(
  $$select effective_access_mode from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000005','download')$$,
  $$values ('download'::text)$$,
  'SVG remains eligible for forced download'
);
select results_eq(
  $$select effective_access_mode from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  $$values ('download'::text)$$,
  'download request is never promoted to inline'
);
reset role;

savepoint unknown_mime;
alter table public.artwork_assets
  disable trigger artwork_assets_reject_mutation;
alter table public.artwork_assets
  drop constraint artwork_assets_mime_type_check;
update public.artwork_assets
set mime_type = 'text/plain'
where id = 'bc000000-0000-0000-0000-000000000002';
set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000002','download')$$,
  '55000', 'ARTWORK_ASSET_STATE_CONFLICT', 'unknown immutable asset MIME is rejected'
);
reset role;
rollback to savepoint unknown_mime;

savepoint malformed_asset;
alter table public.artwork_assets
  disable trigger artwork_assets_reject_mutation;
update public.artwork_assets
set original_filename = E'bad\r\nname.pdf'
where id = 'bc000000-0000-0000-0000-000000000001';
set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.resolve_artwork_asset_access('1c000000-0000-0000-0000-000000000001','2c000000-0000-0000-0000-000000000001','8c000000-0000-0000-0000-000000000001','bc000000-0000-0000-0000-000000000001','download')$$,
  '55000', 'ARTWORK_ASSET_STATE_CONFLICT', 'malformed immutable asset record is rejected defensively'
);
reset role;
rollback to savepoint malformed_asset;

-- Resolution performs no persistent writes.
create temporary table c1a_access_snapshot(value jsonb);
insert into c1a_access_snapshot(value)
select jsonb_build_object(
  'placements', (
    select jsonb_agg(to_jsonb(row_value) order by row_value.id)
    from public.placements as row_value
    where row_value.organization_id in (
      '2c000000-0000-0000-0000-000000000001',
      '2c000000-0000-0000-0000-000000000002'
    )
  ),
  'packages', (
    select jsonb_agg(to_jsonb(row_value) order by row_value.id)
    from public.artwork_packages as row_value
    where row_value.organization_id in (
      '2c000000-0000-0000-0000-000000000001',
      '2c000000-0000-0000-0000-000000000002'
    )
  ),
  'versions', (
    select jsonb_agg(to_jsonb(row_value) order by row_value.id)
    from public.artwork_versions as row_value
    where row_value.organization_id in (
      '2c000000-0000-0000-0000-000000000001',
      '2c000000-0000-0000-0000-000000000002'
    )
  ),
  'assets', (
    select jsonb_agg(to_jsonb(row_value) order by row_value.id)
    from public.artwork_assets as row_value
    where row_value.organization_id in (
      '2c000000-0000-0000-0000-000000000001',
      '2c000000-0000-0000-0000-000000000002'
    )
  ),
  'intakes', (
    select jsonb_agg(to_jsonb(row_value) order by row_value.id)
    from public.artwork_asset_intakes as row_value
    where row_value.organization_id in (
      '2c000000-0000-0000-0000-000000000001',
      '2c000000-0000-0000-0000-000000000002'
    )
  ),
  'audit', (
    select jsonb_agg(to_jsonb(row_value) order by row_value.id)
    from public.audit_events as row_value
    where row_value.organization_id in (
      '2c000000-0000-0000-0000-000000000001',
      '2c000000-0000-0000-0000-000000000002'
    )
  ),
  'storage', (
    select jsonb_agg(
      jsonb_build_object(
        'id', row_value.id,
        'bucket_id', row_value.bucket_id,
        'name', row_value.name,
        'metadata', row_value.metadata,
        'updated_at', row_value.updated_at
      )
      order by row_value.id
    )
    from storage.objects as row_value
    where row_value.name like 'c1a/%'
  )
);

set local role service_role;
set local "request.jwt.claim.sub" = '1c000000-0000-0000-0000-000000000001';
do $$
begin
  perform *
  from public.resolve_artwork_asset_access(
    '1c000000-0000-0000-0000-000000000001',
    '2c000000-0000-0000-0000-000000000001',
    '8c000000-0000-0000-0000-000000000001',
    'bc000000-0000-0000-0000-000000000002',
    'inline'
  );
end
$$;
reset role;

select is(
  (select value from c1a_access_snapshot),
  jsonb_build_object(
    'placements', (
      select jsonb_agg(to_jsonb(row_value) order by row_value.id)
      from public.placements as row_value
      where row_value.organization_id in (
        '2c000000-0000-0000-0000-000000000001',
        '2c000000-0000-0000-0000-000000000002'
      )
    ),
    'packages', (
      select jsonb_agg(to_jsonb(row_value) order by row_value.id)
      from public.artwork_packages as row_value
      where row_value.organization_id in (
        '2c000000-0000-0000-0000-000000000001',
        '2c000000-0000-0000-0000-000000000002'
      )
    ),
    'versions', (
      select jsonb_agg(to_jsonb(row_value) order by row_value.id)
      from public.artwork_versions as row_value
      where row_value.organization_id in (
        '2c000000-0000-0000-0000-000000000001',
        '2c000000-0000-0000-0000-000000000002'
      )
    ),
    'assets', (
      select jsonb_agg(to_jsonb(row_value) order by row_value.id)
      from public.artwork_assets as row_value
      where row_value.organization_id in (
        '2c000000-0000-0000-0000-000000000001',
        '2c000000-0000-0000-0000-000000000002'
      )
    ),
    'intakes', (
      select jsonb_agg(to_jsonb(row_value) order by row_value.id)
      from public.artwork_asset_intakes as row_value
      where row_value.organization_id in (
        '2c000000-0000-0000-0000-000000000001',
        '2c000000-0000-0000-0000-000000000002'
      )
    ),
    'audit', (
      select jsonb_agg(to_jsonb(row_value) order by row_value.id)
      from public.audit_events as row_value
      where row_value.organization_id in (
        '2c000000-0000-0000-0000-000000000001',
        '2c000000-0000-0000-0000-000000000002'
      )
    ),
    'storage', (
      select jsonb_agg(
        jsonb_build_object(
          'id', row_value.id,
          'bucket_id', row_value.bucket_id,
          'name', row_value.name,
          'metadata', row_value.metadata,
          'updated_at', row_value.updated_at
        )
        order by row_value.id
      )
      from storage.objects as row_value
      where row_value.name like 'c1a/%'
    )
  ),
  'resolving access changes no placement, package, version, asset, intake, audit, or Storage object'
);

set local role authenticated;
select throws_ok(
  $$insert into public.artwork_assets(organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size) values('2c000000-0000-0000-0000-000000000001','ac000000-0000-0000-0000-000000000002','direct','artwork-assets','c1a/direct.pdf','direct.pdf','application/pdf',1)$$,
  '42501', null, 'authenticated cannot directly insert artwork assets'
);
select throws_ok(
  $$update public.artwork_assets set original_filename='direct.pdf' where id='bc000000-0000-0000-0000-000000000002'$$,
  '42501', null, 'authenticated cannot directly update artwork assets'
);
select throws_ok(
  $$delete from public.artwork_assets where id='bc000000-0000-0000-0000-000000000002'$$,
  '42501', null, 'authenticated cannot directly delete artwork assets'
);
reset role;

select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid = 'public.artwork_packages'::regclass
      and constraint_row.conname =
        'artwork_packages_organization_placement_key'
      and constraint_row.contype = 'u'
  ),
  'database enforces exactly one package per organization placement'
);
select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid = 'public.artwork_assets'::regclass
      and constraint_row.conname = 'artwork_assets_byte_size_check'
      and pg_catalog.pg_get_constraintdef(constraint_row.oid)
        like '%byte_size >= 1%'
      and pg_catalog.pg_get_constraintdef(constraint_row.oid)
        like '%byte_size <= 104857600%'
  ),
  'database constrains immutable asset byte size before defensive resolution'
);

select * from finish();
rollback;
